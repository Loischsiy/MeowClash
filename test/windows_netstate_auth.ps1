#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$env:MEOWCLASH_TOKEN_FILE = Join-Path $work 'helper.token'
$script = Join-Path $PSScriptRoot '../services/helper/src/service/helper_token.ps1'
try {
    $first = $null
    foreach ($case in 'create', 'reuse', 'replace-missing', 'repair') {
        if ($case -eq 'replace-missing') { Remove-Item -LiteralPath $env:MEOWCLASH_TOKEN_FILE }
        if ($case -eq 'repair') { [IO.File]::WriteAllText($env:MEOWCLASH_TOKEN_FILE, 'invalid') }
        if ($null -ne (& $script)) { throw 'Provisioning wrote to stdout' }
        $value = [IO.File]::ReadAllText($env:MEOWCLASH_TOKEN_FILE)
        if ($value -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Invalid token format' }
        if ($case -eq 'create') { $first = $value }
        if ($case -eq 'reuse' -and $value -cne $first) { throw 'Token was not reused' }
        if ($case -eq 'replace-missing' -and $value -ceq $first) { throw 'Token was not regenerated' }

        $acl = Get-Acl -LiteralPath $env:MEOWCLASH_TOKEN_FILE
        $rules = $acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])
        if (!$acl.AreAccessRulesProtected -or $rules.Count -ne 3) { throw 'Unexpected inherited or extra permissions' }
        $expected = @{'S-1-5-18' = 'FullControl'; 'S-1-5-32-544' = 'FullControl'; 'S-1-5-32-545' = 'Read, Synchronize'}
        foreach ($rule in $rules) {
            $id = $rule.IdentityReference.Value
            if ($rule.AccessControlType -ne 'Allow' -or $rule.FileSystemRights -ne $expected[$id]) { throw "Unexpected access for $id" }
            $expected.Remove($id)
        }
    }
} finally {
    if (Test-Path $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
