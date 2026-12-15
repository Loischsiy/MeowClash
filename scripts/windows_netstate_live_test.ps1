#Requires -Version 5.1
<#
.SYNOPSIS
  Live Windows test for the netstate DNS restore logic in
  services/helper/src/netstate.rs (task 5 of the Windows recovery fix),
  plus diagnostics for the stale system-proxy / 407 question (task 6).

  The restore script under test is extracted verbatim from netstate.rs
  (RESTORE_ADAPTER_SCRIPT), so this exercises the exact PowerShell the
  helper service runs in production. Run it from a repo checkout:

    # Diagnostics only (touches nothing): registry proxy settings, the
    # adapter that would be picked, its current DNS, who listens on the
    # mixed port, and what that listener answers to a proxied request.
    powershell -ExecutionPolicy Bypass -File scripts\windows_netstate_live_test.ps1

    # Live test (requires Administrator): temporarily changes the picked
    # adapter's DNS, then restores it via the real restore script and
    # verifies the result. The original DNS is always put back in a
    # finally block. Cases: flat JSON, nested JSON (the iteration-2
    # regression), simulated stale read-backs, and the DHCP branch.
    powershell -ExecutionPolicy Bypass -File scripts\windows_netstate_live_test.ps1 -Live

  Exit codes: 0 = all passed / diagnostics only, 1 = a live case failed,
  2 = refused to run (not admin / no adapter / script extraction failed).
#>
param(
    [switch]$Live,
    [int]$MixedPort = 7890,
    [int]$StaleReads = 2
)

$ErrorActionPreference = 'Continue'
$script:Failures = @()

function Log([string]$Message) { Write-Host "[netstate-live] $Message" }
function Pass([string]$Case, [string]$Message) { Log "PASS $Case - $Message" }
function Fail([string]$Case, [string]$Message) {
    Log "FAIL $Case - $Message"
    $script:Failures += "${Case}: $Message"
}
function Warn([string]$Message) { Log "WARN $Message" }

function Flatten-Dns($Items) {
    $out = @()
    foreach ($item in @($Items)) {
        if ($item -is [System.Array]) { $out += @($item | ForEach-Object { [string]$_ }) }
        elseif ($null -ne $item) { $out += [string]$item }
    }
    , @($out | Where-Object { $_ -ne '' })
}

function Get-DnsList([int]$InterfaceIndex) {
    $list = @()
    $objs = Get-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
    foreach ($obj in @($objs)) { $list += Flatten-Dns $obj.ServerAddresses }
    , @($list)
}

function Get-RegistryDns([string]$Guid) {
    $path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\' + $Guid
    $props = Get-ItemProperty -LiteralPath $path -ErrorAction SilentlyContinue
    if ($null -eq $props) { return $null }
    return [string]$props.NameServer
}

function Test-SameDns([string[]]$A, [string[]]$B) {
    return (($A | Sort-Object) -join ',') -eq (($B | Sort-Object) -join ',')
}

function Show-InternetSettingsDiagnostics {
    Log '--- WinINet proxy registry (HKCU) ---'
    $inet = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
    if ($null -eq $inet) { Warn 'no HKCU Internet Settings key readable'; return }
    Log "ProxyEnable   = $($inet.ProxyEnable)"
    Log "ProxyServer   = $($inet.ProxyServer)"
    Log "ProxyOverride = $($inet.ProxyOverride)"
    Log "AutoConfigURL = $($inet.AutoConfigURL)"

    Log "--- mixed-port listener on 127.0.0.1:$MixedPort ---"
    $conn = Get-NetTCPConnection -LocalPort $MixedPort -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $conn) {
        Log "nothing listens on $MixedPort (core not running, or different mixed-port)"
        return
    }
    $proc = Get-Process -Id $conn.OwningProcess -ErrorAction SilentlyContinue
    Log "listener pid=$($conn.OwningProcess) process=$($proc.ProcessName)"
    Log '--- proxied request through 127.0.0.1:mixed-port ---'
    $code = & curl.exe -s -o NUL -w '%{http_code}' -m 8 -x "http://127.0.0.1:$MixedPort" 'https://ipinfo.io/json' 2>$null
    Log "curl -x http://127.0.0.1:$MixedPort https://ipinfo.io/json -> HTTP $code"
    if ($code -eq '407') {
        Log '407 = the listener demands proxy authentication. If the core runs there,'
        Log 'the profile mixed-port has authentication/users configured and unauthenticated'
        Log 'clients (app IP checkers and WinINet apps via the system proxy) are rejected.'
    } elseif ($code -eq '200') {
        Log 'proxied request works; a 407 in app logs must come from a different port/path.'
    } else {
        Log "unexpected code; 000 usually means connection failed before HTTP."
    }
}

function Pick-TestAdapter {
    try {
        $candidates = Get-NetAdapter -ErrorAction Stop |
            Where-Object { $_.Status -eq 'Up' -and $_.Name -notmatch 'MeowClash|Loopback|Teredo' }
        $adapter = $candidates | Select-Object -First 1
        if ($null -eq $adapter) { $adapter = Get-NetAdapter -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' } | Select-Object -First 1 }
        return $adapter
    } catch {
        Warn "Get-NetAdapter failed: $($_.Exception.Message)"
        return $null
    }
}

function Get-RestoreScriptText {
    $rsPath = Join-Path $PSScriptRoot '..\services\helper\src\netstate.rs'
    $fullPath = [System.IO.Path]::GetFullPath($rsPath)
    if (-not (Test-Path $fullPath)) { throw "netstate.rs not found at $fullPath (run from a repo checkout)" }
    $rs = Get-Content -Raw -LiteralPath $fullPath
    $match = [regex]::Match($rs, 'const RESTORE_ADAPTER_SCRIPT: &str = r#"(.*?)"#;', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if (-not $match.Success) { throw 'could not extract RESTORE_ADAPTER_SCRIPT from netstate.rs' }
    return $match.Groups[1].Value
}

function Invoke-RestoreScript([string]$Guid, [string]$DnsJson, [bool]$Dhcp) {
    $env:MEOWCLASH_ADAPTER_GUID = $Guid
    if ($Dhcp) { $env:MEOWCLASH_DHCP = 'true' } else { $env:MEOWCLASH_DHCP = 'false' }
    $env:MEOWCLASH_DNS_SERVERS = $DnsJson
    $sb = [scriptblock]::Create($script:RestoreScript)
    try {
        $output = & $sb 2>&1 | Out-String
        return @{ Ok = $true; Output = $output.Trim() }
    } catch {
        return @{ Ok = $false; Output = $_.Exception.Message }
    } finally {
        Remove-Item Env:MEOWCLASH_ADAPTER_GUID -ErrorAction SilentlyContinue
        Remove-Item Env:MEOWCLASH_DHCP -ErrorAction SilentlyContinue
        Remove-Item Env:MEOWCLASH_DNS_SERVERS -ErrorAction SilentlyContinue
    }
}

function Set-AdAllDns([int]$InterfaceIndex, [string[]]$Servers) {
    Set-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -ServerAddresses $Servers -ErrorAction Stop
}

Show-InternetSettingsDiagnostics

$adapter = Pick-TestAdapter
if ($null -eq $adapter) {
    Log 'no Up adapter found; skipping adapter section'
    exit 0
}
$script:Guid = $adapter.InterfaceGuid.ToString()
$script:IfIndex = [int]$adapter.ifIndex
Log "--- adapter: $($adapter.Name) ifIndex=$($adapter.ifIndex) guid=$($script:Guid) ---"
$currentDns = Get-DnsList $script:IfIndex
Log "current DNS: $($currentDns -join ',')"
Log "registry NameServer: '$(Get-RegistryDns $script:Guid)'"

if (-not $Live) {
    Log 'diagnostics only; re-run with -Live (Administrator) to exercise the restore script'
    exit 0
}

# ---- live section ----
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Log 'ERROR: -Live requires an Administrator PowerShell'
    exit 2
}
if ($adapter.Name -match 'MeowClash') {
    Log "ERROR: picked adapter '$($adapter.Name)' looks like the TUN device itself; refusing"
    exit 2
}
try {
    $script:RestoreScript = Get-RestoreScriptText
} catch {
    Log "ERROR: $($_.Exception.Message)"
    exit 2
}

$origDns = @($currentDns)
$origRegistry = Get-RegistryDns $script:Guid
$wasDhcp = [string]::IsNullOrEmpty([string]$origRegistry)
# Static-restore target: the OpenDNS pair from the bug report. Harmless as a
# temporary server and distinct from whatever the adapter had before.
$targetDns = @('208.67.222.222', '208.67.220.220')
$bogusDns = @('203.0.113.99') # TEST-NET-3, intentionally not a real resolver

# Shadow Get-DnsClientServerAddress for the stale-read case (C). Defined at
# script scope (a definition inside try{} would be block-scoped); while
# $script:StaleLeft is 0 it is a transparent passthrough to the real cmdlet,
# and the outer finally removes it before the ground-truth checks.
$script:StaleLeft = 0
function Get-DnsClientServerAddress {
    [CmdletBinding()]
    param([int]$InterfaceIndex, [string]$AddressFamily)
    if ($script:StaleLeft -gt 0) {
        $script:StaleLeft--
        return [pscustomobject]@{ ServerAddresses = @('203.0.113.99') }
    }
    NetTCPIP\Get-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -AddressFamily IPv4 -ErrorAction $ErrorActionPreference
}

try {
    # Case A: flat JSON (the shape Rust sends today)
    Set-AdAllDns $script:IfIndex $bogusDns
    $r = Invoke-RestoreScript $script:Guid '["208.67.222.222","208.67.220.220"]' $false
    $actual = Get-DnsList $script:IfIndex
    if ($r.Ok -and (Test-SameDns $actual $targetDns)) { Pass 'A-flat-json' "DNS=$($actual -join ',') output='$($r.Output)'" }
    else { Fail 'A-flat-json' "ok=$($r.Ok) dns=$($actual -join ',') output='$($r.Output)'" }

    # Case B: nested JSON (iteration-2 regression: expected printed as
    # System.Object[] and comparison could never match)
    Set-AdAllDns $script:IfIndex $bogusDns
    $r = Invoke-RestoreScript $script:Guid '[["208.67.222.222","208.67.220.220"]]' $false
    $actual = Get-DnsList $script:IfIndex
    if ($r.Ok -and (Test-SameDns $actual $targetDns)) { Pass 'B-nested-json' "DNS=$($actual -join ',') output='$($r.Output)'" }
    else { Fail 'B-nested-json' "ok=$($r.Ok) dns=$($actual -join ',') output='$($r.Output)'" }

    # Case C: simulated stale read-backs. The shadow function above returns
    # a stale value for the first $StaleReads reads; the script's retries
    # must ride through and match on a later attempt (no mismatch sentinel).
    Set-AdAllDns $script:IfIndex $bogusDns
    $script:StaleLeft = $StaleReads
    try {
        $r = Invoke-RestoreScript $script:Guid '["208.67.222.222","208.67.220.220"]' $false
    } finally {
        $script:StaleLeft = 0
    }
    $actual = Get-DnsList $script:IfIndex
    $sawSentinel = $r.Output -match 'MEOWCLASH_DNS_VERIFY_MISMATCH'
    if ($r.Ok -and -not $sawSentinel -and (Test-SameDns $actual $targetDns)) { Pass 'C-stale-reads' "retries absorbed $StaleReads stale reads; DNS=$($actual -join ',')" }
    else { Fail 'C-stale-reads' "ok=$($r.Ok) sentinel=$sawSentinel dns=$($actual -join ',') output='$($r.Output)'" }

    # Case D: DHCP branch (unchanged semantics) - registry NameServer empty afterwards
    Set-AdAllDns $script:IfIndex $bogusDns
    $r = Invoke-RestoreScript $script:Guid '[]' $true
    $regAfter = Get-RegistryDns $script:Guid
    if ($r.Ok -and [string]::IsNullOrEmpty([string]$regAfter)) { Pass 'D-dhcp-reset' "registry NameServer is empty" }
    else { Fail 'D-dhcp-reset' "ok=$($r.Ok) registry='$regAfter' output='$($r.Output)'" }
} catch {
    Fail 'live-test' "unexpected error: $($_.Exception.Message)"
} finally {
    Remove-Item Function:\Get-DnsClientServerAddress -ErrorAction SilentlyContinue
    # Always put the adapter back the way we found it.
    try {
        if ($wasDhcp) {
            Set-DnsClientServerAddress -InterfaceIndex $script:IfIndex -ResetServerAddresses -ErrorAction SilentlyContinue
        } elseif ($origDns.Count -gt 0) {
            Set-DnsClientServerAddress -InterfaceIndex $script:IfIndex -ServerAddresses $origDns -ErrorAction SilentlyContinue
        }
        & ipconfig.exe /flushdns | Out-Null
        $restored = Get-DnsList $script:IfIndex
        Log "finally: adapter DNS restored to '$($restored -join ',')' (original: '$($origDns -join ',')', dhcp=$wasDhcp)"
    } catch {
        Warn "finally-restore failed: $($_.Exception.Message) - check adapter DNS manually"
    }
}

if ($script:Failures.Count -gt 0) {
    Log "RESULT: FAIL ($($script:Failures.Count) case(s))"
    $script:Failures | ForEach-Object { Log "  $_" }
    exit 1
}
Log 'RESULT: PASS'
exit 0
