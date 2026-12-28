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

    # CI also passes -TunBinDir with MeowClashCore.exe and the console
    # helper.exe to check normal TUN stop and recovery on helper restart.

  Exit codes: 0 = all passed / diagnostics only, 1 = a live case failed,
  2 = refused to run (not admin / no adapter / script extraction failed).
#>
param(
    [switch]$Live,
    [int]$MixedPort = 7890,
    [ValidateRange(0, 5)][int]$StaleReads = 2,
    [string]$TunBinDir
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
    $objs = DnsClient\Get-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
    foreach ($obj in @($objs)) { $list += Flatten-Dns $obj.ServerAddresses }
    , @($list)
}

function Get-RegistryDns([string]$Guid) {
    $path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\{' + $Guid.Trim('{}') + '}'
    $props = Get-ItemProperty -LiteralPath $path -ErrorAction SilentlyContinue
    if ($null -eq $props) { return $null }
    return [string]$props.NameServer
}

function Test-SameDns([string[]]$A, [string[]]$B) {
    return (($A | Sort-Object) -join ',') -eq (($B | Sort-Object) -join ',')
}

function Assert-DnsList([int]$InterfaceIndex, [string[]]$Expected) {
    for ($attempt = 1; $attempt -le 5; $attempt++) {
        $actual = Get-DnsList $InterfaceIndex
        if (Test-SameDns $actual $Expected) { return }
        if ($attempt -lt 5) { Start-Sleep -Milliseconds 400 }
    }
    throw "DNS on ifIndex=${InterfaceIndex}: expected $($Expected -join ','), got $($actual -join ',')"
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
    # A rejected HTTPS tunnel has http_connect=407 and often http_code=000.
    $code = & curl.exe -q -s -o NUL -w 'CONNECT=%{http_connect} HTTP=%{http_code}' -m 8 -x "http://127.0.0.1:$MixedPort" 'https://ipinfo.io/json' 2>$null
    Log "curl -x http://127.0.0.1:$MixedPort https://ipinfo.io/json -> $code"
    if ($code -match 'CONNECT=407') {
        Log 'The explicit proxy rejected CONNECT. Check mixed-port authentication independently of ProxyEnable.'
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
    if ($Live) { exit 2 }
    exit 0
}
$script:Guid = $adapter.InterfaceGuid.ToString()
$script:IfIndex = [int]$adapter.ifIndex
Log "--- adapter: $($adapter.Name) ifIndex=$($adapter.ifIndex) guid=$($script:Guid) ---"
$currentDns = Get-DnsList $script:IfIndex
$origRegistry = Get-RegistryDns $script:Guid
Log "current DNS: $($currentDns -join ',')"
Log "registry NameServer: '$origRegistry'"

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
$wasDhcp = [string]::IsNullOrEmpty([string]$origRegistry)
if ($null -eq $origRegistry -or (!$wasDhcp -and !$origDns.Count)) {
    Log 'ERROR: cannot back up the original DNS settings; refusing to change DNS'
    exit 2
}
# Static-restore target: the OpenDNS pair from the bug report. Harmless as a
# temporary server and distinct from whatever the adapter had before.
$targetDns = @('208.67.222.222', '208.67.220.220')
$bogusDns = @('203.0.113.99') # TEST-NET-3, intentionally not a real resolver

# Only the restore script sees stale reads. Get-DnsList calls DnsClient directly.
$script:StaleLeft = 0
function Get-DnsClientServerAddress {
    [CmdletBinding()]
    param([int]$InterfaceIndex, [string]$AddressFamily)
    if ($script:StaleLeft -gt 0) {
        $script:StaleLeft--
        return [pscustomobject]@{ ServerAddresses = @('203.0.113.99') }
    }
    DnsClient\Get-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -AddressFamily IPv4 -ErrorAction $ErrorActionPreference
}

try {
    # Case A: flat JSON (the shape Rust sends today)
    Set-AdAllDns $script:IfIndex $bogusDns
    $r = Invoke-RestoreScript $script:Guid '["208.67.222.222","208.67.220.220"]' $false
    $actual = Get-DnsList $script:IfIndex
    if ($r.Ok -and !$r.Output -and (Test-SameDns $actual $targetDns)) { Pass 'A-flat-json' "DNS=$($actual -join ',')" }
    else { Fail 'A-flat-json' "ok=$($r.Ok) dns=$($actual -join ',') output='$($r.Output)'" }

    # Case B: nested JSON (iteration-2 regression: expected printed as
    # System.Object[] and comparison could never match)
    Set-AdAllDns $script:IfIndex $bogusDns
    $r = Invoke-RestoreScript $script:Guid '[["208.67.222.222","208.67.220.220"]]' $false
    $actual = Get-DnsList $script:IfIndex
    if ($r.Ok -and !$r.Output -and (Test-SameDns $actual $targetDns)) { Pass 'B-nested-json' "DNS=$($actual -join ',')" }
    else { Fail 'B-nested-json' "ok=$($r.Ok) dns=$($actual -join ',') output='$($r.Output)'" }

    # Case C: simulated stale read-backs. The shadow function above returns
    # a stale value for the first $StaleReads reads; the script's retries
    # must either match on a later attempt or warn after five stale reads.
    Set-AdAllDns $script:IfIndex $bogusDns
    $script:StaleLeft = $StaleReads
    try {
        $r = Invoke-RestoreScript $script:Guid '["208.67.222.222","208.67.220.220"]' $false
    } finally {
        $script:StaleLeft = 0
    }
    $actual = Get-DnsList $script:IfIndex
    $expectedOutput = if ($StaleReads -eq 5) { 'MEOWCLASH_DNS_VERIFY_MISMATCH expected:208.67.220.220,208.67.222.222 got:203.0.113.99' } else { '' }
    if ($r.Ok -and $r.Output -eq $expectedOutput -and (Test-SameDns $actual $targetDns)) { Pass 'C-stale-reads' "$StaleReads stale reads; DNS=$($actual -join ',')" }
    else { Fail 'C-stale-reads' "ok=$($r.Ok) dns=$($actual -join ',') output='$($r.Output)'" }

    # Case D: DHCP branch (unchanged semantics) - registry NameServer empty afterwards
    Set-AdAllDns $script:IfIndex $bogusDns
    $r = Invoke-RestoreScript $script:Guid '[]' $true
    $regAfter = Get-RegistryDns $script:Guid
    if ($r.Ok -and $regAfter -eq '') { Pass 'D-dhcp-reset' "registry NameServer is empty" }
    else { Fail 'D-dhcp-reset' "ok=$($r.Ok) registry='$regAfter' output='$($r.Output)'" }

    if ($TunBinDir) {
        & "$PSScriptRoot\..\test\windows_netstate_tun.ps1" -BinDir $TunBinDir -Adapter $adapter -Dns $targetDns -TemporaryDns $bogusDns
    }
} catch {
    Fail 'live-test' "unexpected error: $($_.Exception.Message)"
} finally {
    Remove-Item Function:\Get-DnsClientServerAddress -ErrorAction SilentlyContinue
    # Always put the adapter back the way we found it.
    try {
        if ($wasDhcp) {
            Set-DnsClientServerAddress -InterfaceIndex $script:IfIndex -ResetServerAddresses -ErrorAction Stop
            if ((Get-RegistryDns $script:Guid) -ne '') { throw 'Could not confirm DHCP DNS reset' }
        } elseif ($origDns.Count -gt 0) {
            Set-DnsClientServerAddress -InterfaceIndex $script:IfIndex -ServerAddresses $origDns -ErrorAction Stop
            Assert-DnsList $script:IfIndex $origDns
        }
        & ipconfig.exe /flushdns | Out-Null
        $restored = Get-DnsList $script:IfIndex
        Log "finally: adapter DNS restored to '$($restored -join ',')' (original: '$($origDns -join ',')', dhcp=$wasDhcp)"
    } catch {
        Fail 'finally-restore' "$($_.Exception.Message) - check adapter DNS manually"
    }
}

if ($script:Failures.Count -gt 0) {
    Log "RESULT: FAIL ($($script:Failures.Count) case(s))"
    $script:Failures | ForEach-Object { Log "  $_" }
    exit 1
}
Log 'RESULT: PASS'
exit 0
