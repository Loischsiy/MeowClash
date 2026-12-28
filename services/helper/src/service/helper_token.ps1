# Windows PowerShell 5.1. No secret is passed through arguments, stdout or the environment.
$ErrorActionPreference = 'Stop'
$path = $env:MEOWCLASH_TOKEN_FILE
$dir = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))

function Assert-Trusted($item) {
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected reparse point' }
    $owner = $item.GetAccessControl().GetOwner([Security.Principal.SecurityIdentifier]).Value
    if ($owner -notin @('S-1-5-18', 'S-1-5-32-544', [Security.Principal.WindowsIdentity]::GetCurrent().User.Value)) {
        throw 'Untrusted owner'
    }
}

Assert-Trusted $dir
# The desktop UI runs without elevation, even under a split administrator token.
$acl = [Security.AccessControl.FileSecurity]::new()
$acl.SetSecurityDescriptorSddlForm('D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;FR;;;BU)', [Security.AccessControl.AccessControlSections]::Access)
$file = [IO.FileInfo]::new($path)
if ($file.Exists) {
    Assert-Trusted $file
    $file.SetAccessControl($acl)
    if ($file.Length -eq 64 -and [IO.File]::ReadAllText($path) -cmatch '\A[0-9A-Fa-f]{64}\z') { return }
    # A truncated file must not keep the service offline across restarts.
    $file.Delete()
}

$bytes = [byte[]]::new(32)
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
$hex = [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
$temp = [IO.Path]::Combine($dir.FullName, [IO.Path]::GetRandomFileName())
$rights = [Security.AccessControl.FileSystemRights]::Write -bor [Security.AccessControl.FileSystemRights]::Synchronize
$stream = [IO.FileStream]::new($temp, [IO.FileMode]::CreateNew, $rights,
    [IO.FileShare]::None, 4096, [IO.FileOptions]::None, $acl)
try {
    try { $stream.Write([Text.Encoding]::ASCII.GetBytes($hex), 0, $hex.Length) } finally { $stream.Dispose() }
    [IO.File]::Move($temp, $path)
} finally {
    [IO.File]::Delete($temp)
}
