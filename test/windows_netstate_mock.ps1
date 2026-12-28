# Cargo inserts the helper's restore script below. Only Windows cmdlets are faked.
$ErrorActionPreference = 'Stop'
$case = $env:MEOWCLASH_ADAPTER_GUID
$script:reads = 0
$script:waits = 0
$script:sets = 0

function Get-NetAdapter {
    if ($case -ne 'missing') { [pscustomobject]@{ InterfaceGuid = $case; ifIndex = -1 } }
}

function Set-DnsClientServerAddress {
    [CmdletBinding()]
    param($InterfaceIndex, $ServerAddresses, [switch]$ResetServerAddresses)
    $script:sets++
    if ($InterfaceIndex -ne -1 -or $ResetServerAddresses.IsPresent -ne ($case -eq 'dhcp-error')) {
        throw 'Wrong adapter or reset flag'
    }
    if (!$ResetServerAddresses -and ($ServerAddresses -join ',') -ne '208.67.222.222,208.67.220.220') {
        throw 'Set must receive a flat array in backup order'
    }
    if ($case -eq 'set-error') { throw 'Set rejected' }
}

function Get-ItemProperty {
    [CmdletBinding()]
    param($LiteralPath)
    [pscustomobject]@{ NameServer = '203.0.113.99' }
}

function Get-DnsClientServerAddress {
    [CmdletBinding()]
    param($InterfaceIndex, $AddressFamily)
    $script:reads++
    if ($case -eq 'stale') {
        if ($script:reads -eq 2) { return [pscustomobject]@{ ServerAddresses = @() } }
        if ($script:reads -eq 3) { throw 'DNS client is starting' }
        if ($script:reads -ge 4) {
            return [pscustomobject]@{ ServerAddresses = ,@('208.67.220.220', '208.67.222.222') }
        }
    }
    if ($case -eq 'read-error') { throw 'DNS client unavailable' }
    if ($case -eq 'empty') { return }
    [pscustomobject]@{ ServerAddresses = @('203.0.113.99', '203.0.113.11') }
}

function Start-Sleep($Milliseconds) {
    $script:waits++
    if ($Milliseconds -ne 400 -or $script:reads -ne $script:waits) { throw 'Invalid retry interval' }
}

# RESTORE_ADAPTER_SCRIPT

$expectedReads = if ($case -eq 'stale') { 4 } else { 5 }
if ($script:sets -ne 1 -or $script:reads -ne $expectedReads -or $script:waits -ne ($expectedReads - 1)) {
    throw "Unexpected calls: Set=$script:sets Get=$script:reads waits=$script:waits"
}
