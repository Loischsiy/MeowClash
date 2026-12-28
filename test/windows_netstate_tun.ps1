#Requires -Version 5.1
# Called inside windows_netstate_live_test.ps1's DNS restoration try/finally.
param([string]$BinDir, $Adapter, [string[]]$Dns, [string[]]$TemporaryDns)

$ErrorActionPreference = 'Stop'
$device = "MeowTest$PID"
$index = $Adapter.ifIndex
$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$state = Join-Path $work 'MeowClash'
$lock = Join-Path $state 'tun.lock'
$backup = "$lock.bak"
$marker = Join-Path $state 'recovery.json'
$api = 'http://127.0.0.1:47890'
$helper = $core = $client = $null

function Start-TestHelper {
    $info = [Diagnostics.ProcessStartInfo]::new((Join-Path $BinDir 'helper.exe'))
    $info.UseShellExecute = $false
    $info.EnvironmentVariables['PROGRAMDATA'] = $work
    $script:helper = [Diagnostics.Process]::Start($info)
    $until = [DateTime]::UtcNow.AddSeconds(45)
    do {
        if ($helper.HasExited) { throw 'helper exited before listening' }
        if (Get-NetTCPConnection -LocalPort 47890 -State Listen -OwningProcess $helper.Id -ErrorAction SilentlyContinue) {
            $script:headers = @{ 'X-MeowClash-Token' = [IO.File]::ReadAllText((Join-Path $state 'helper.token')) }
            return
        }
        Start-Sleep -Milliseconds 250
    } while ([DateTime]::UtcNow -lt $until)
    throw 'helper did not finish boot recovery in time'
}

function Invoke-Core([string]$Method, $Data) {
    $action = @{ id = $Method; method = $Method; data = $Data }
    $writer.WriteLine(($action | ConvertTo-Json -Compress))
    do {
        $line = $reader.ReadLine()
        if (!$line) { throw "Core disconnected during $Method" }
        $reply = $line | ConvertFrom-Json
    } while ($reply.method -eq 'message')
    if ($reply.id -ne $Method -or $reply.code -ne 0 -or ($reply.data -is [string] -and $reply.data) -or
        ($reply.data -is [bool] -and !$reply.data)) {
        throw "Core rejected ${Method}: $line"
    }
}

function Assert-TunActive([bool]$Expected) {
    $until = [DateTime]::UtcNow.AddSeconds(15)
    do {
        $tunAdapter = Get-NetAdapter -Name $device -ErrorAction SilentlyContinue
        if (($tunAdapter.Status -eq 'Up') -eq $Expected) { return }
        Start-Sleep -Milliseconds 250
    } while ([DateTime]::UtcNow -lt $until)
    throw "Expected $device active=$Expected, got status '$($tunAdapter.Status)'"
}

function Save-TestBackup {
    $physical = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)
    if ($physical.Count -eq 1 -and $physical[0].ifIndex -eq $index) {
        $result = Invoke-RestMethod "$api/tun/prepare" -Headers $headers -Method Post -ContentType 'application/json' -Body (@{device=$device} | ConvertTo-Json) -TimeoutSec 30
        if ($result) { throw "prepare failed: $result" }
    } else {
        # A hosted VM's Ethernet adapter can be virtual. Scope the v1 fixture to it.
        Log 'Using a single-adapter lock fixture for this VM'
        $data = @{
            schema_version = 1; os = 'windows'; tun_device = $device; created_at = [DateTime]::UtcNow.ToString('o')
            adapters = @(@{ name = $Adapter.Name; guid = $Adapter.InterfaceGuid.ToString(); dhcp = $false; dns_servers = Get-DnsList $index })
        } | ConvertTo-Json -Depth 5
        [IO.File]::WriteAllText($lock, $data)
        Copy-Item $lock $backup
    }
    foreach ($path in @($lock, $backup)) {
        $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($saved.adapters.Count -ne 1 -or $saved.adapters[0].dhcp -or !(Test-SameDns $saved.adapters[0].dns_servers $Dns)) {
            throw "Wrong static DNS in $path"
        }
    }
}

if (Get-NetTCPConnection -LocalPort 47890 -State Listen -ErrorAction SilentlyContinue) { throw 'Helper port already in use' }
if (Get-NetAdapter -Name $device -ErrorAction SilentlyContinue) { throw "Adapter $device already exists" }
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
try {
    [IO.Directory]::CreateDirectory($state) | Out-Null
    Start-TestHelper
    if ((Invoke-RestMethod "$api/ping" -TimeoutSec 5) -cne 'ok') { throw 'Unexpected ping response' }
    try {
        Invoke-RestMethod "$api/stop" -Method Post -TimeoutSec 5
        throw 'Unauthenticated stop succeeded'
    } catch {
        if ($_.Exception.Response.StatusCode -ne 403) { throw }
    }
    if (Invoke-RestMethod "$api/stop" -Headers $headers -Method Post -TimeoutSec 5) { throw 'Authenticated stop failed' }
    $listener.Start()
    $core = Start-Process (Join-Path $BinDir 'MeowClashCore.exe') -ArgumentList $listener.LocalEndpoint.Port -NoNewWindow -PassThru
    $pending = $listener.AcceptTcpClientAsync()
    if (!$pending.Wait(15000)) { throw 'Core failed to connect' }
    $client = $pending.Result
    $client.ReceiveTimeout = 30000
    $reader = [IO.StreamReader]::new($client.GetStream())
    $writer = [IO.StreamWriter]::new($client.GetStream(), [Text.UTF8Encoding]::new($false))
    $writer.NewLine = "`n"
    $writer.AutoFlush = $true
    Invoke-Core 'initClash' (@{'home-dir'=$work} | ConvertTo-Json -Compress)
    # Keep the runner's default route and resolution independent of the test tunnel.
    $tun = @{ enable=$true; device=$device; stack='system'; 'auto-route'=$false; 'auto-detect-interface'=$false; 'dns-mode'='disabled' }
    Invoke-Core 'setupConfig' (@{config=@{tun=$tun; ipv6=$false}} | ConvertTo-Json -Depth 4 -Compress)

    foreach ($case in 'stop', 'crash') {
        Set-AdAllDns $index $Dns
        Assert-DnsList $index $Dns
        Save-TestBackup
        Invoke-Core 'startListener'
        Assert-TunActive $true
        Set-AdAllDns $index $TemporaryDns
        Assert-DnsList $index $TemporaryDns
        if ($case -eq 'stop') {
            Invoke-Core 'stopListener'
            Assert-TunActive $false
            $result = Invoke-RestMethod "$api/tun/finish" -Headers $headers -Method Post -TimeoutSec 30
            if ($result) { throw "finish failed: $result" }
        } else {
            $core.Kill()
            $core.WaitForExit()
            $helper.Kill()
            $helper.WaitForExit()
            Start-TestHelper
            if (!(Test-Path $marker)) { throw 'Missing boot recovery marker' }
            $report = Invoke-RestMethod "$api/recovery" -TimeoutSec 5
            $logs = Invoke-RestMethod "$api/logs" -Headers $headers -TimeoutSec 5
            if ($logs.Contains($headers['X-MeowClash-Token'])) { throw 'Token leaked to logs' }
            if ($report.status -ne 'restored' -or $report.errors.Count -or $report.restored.Count -ne 1 -or
                ([regex]::Matches($logs, 'write-ahead lock found')).Count -ne 1) {
                throw "Expected a single successful boot recovery: $logs"
            }
        }
        if ((Test-Path $lock) -or (Test-Path $backup)) { throw "TUN $case left a recovery lock" }
        Assert-DnsList $index $Dns
        Pass "TUN-$case" 'static DNS restored and both locks removed'
        Show-InternetSettingsDiagnostics
    }
} finally {
    $listener.Stop()
    foreach ($process in $core, $helper) {
        if ($process -and !$process.HasExited) { $process.Kill(); $process.WaitForExit() }
    }
    if ($client) { $client.Dispose() }
    if (Test-Path $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
