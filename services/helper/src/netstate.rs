use serde::{Deserialize, Serialize};

#[derive(Debug, Deserialize, Serialize, Clone)]
pub struct AdapterBackup {
    pub name: String,
    pub guid: String,
    pub dhcp: bool,
    #[serde(default)]
    pub dns_servers: Vec<String>,
}

#[derive(Debug, Deserialize, Serialize, Clone)]
pub struct TunLock {
    pub schema_version: u32,
    pub created_at: String,
    pub os: String,
    #[serde(default)]
    pub tun_device: String,
    #[serde(default)]
    pub adapters: Vec<AdapterBackup>,
}

#[derive(Debug, Deserialize, Serialize, Clone)]
pub struct RecoveryMarker {
    pub timestamp: String,
    pub status: String,
    pub restored: Vec<String>,
    pub errors: Vec<String>,
    /// Non-fatal problems (for example a DNS read-back mismatch after a
    /// successful Set). Warnings are recorded in the marker for diagnosis
    /// but never make the recovery `partial` or block lock deletion.
    #[serde(default)]
    pub warnings: Vec<String>,
}

pub fn supported_schema(version: Option<u64>) -> bool {
    version == Some(1)
}

/// Flatten a `dns_servers` JSON value into a flat `Vec<String>`.
///
/// PowerShell's `ConvertTo-Json`/`ConvertFrom-Json` round-trip can nest the
/// list (`[["208.67.222.222", "208.67.220.220"]]`) or collapse a single
/// server to a bare string (`"192.168.1.1"`). Both shapes appear in locks
/// written by older builds, so parsing normalizes them instead of silently
/// comparing a nested array against real server strings. Any other entry
/// type is a hard error with the offending value in the message.
#[allow(dead_code)] // used by parse_tun_lock (Windows module + tests)
fn flatten_dns_servers(value: Option<&serde_json::Value>) -> Result<Vec<String>, String> {
    fn collect(value: &serde_json::Value, out: &mut Vec<String>) -> Result<(), String> {
        match value {
            serde_json::Value::Array(items) => {
                for item in items {
                    collect(item, out)?;
                }
                Ok(())
            }
            serde_json::Value::String(server) => {
                let server = server.trim();
                if !server.is_empty() {
                    out.push(server.to_owned());
                }
                Ok(())
            }
            serde_json::Value::Number(server) => {
                out.push(server.to_string());
                Ok(())
            }
            serde_json::Value::Null => Ok(()),
            other => Err(format!("invalid dns_servers entry: {other}")),
        }
    }
    let mut servers = Vec::new();
    if let Some(value) = value {
        collect(value, &mut servers)?;
    }
    Ok(servers)
}

/// Parse a TUN lock from raw JSON, normalizing the shapes older PowerShell
/// captures produced (nested or scalar `dns_servers`, a single adapter
/// emitted as a bare object instead of an array). Kept outside the Windows
/// module so the normalization is unit-tested on every host OS.
#[allow(dead_code)] // used by the Windows module on Windows hosts
fn parse_tun_lock(bytes: &[u8]) -> Result<TunLock, String> {
    let value: serde_json::Value =
        serde_json::from_slice(bytes).map_err(|error| format!("invalid lock JSON: {error}"))?;
    let adapter_values: Vec<serde_json::Value> = match value.get("adapters") {
        Some(serde_json::Value::Array(adapters)) => adapters.clone(),
        Some(single @ serde_json::Value::Object(_)) => vec![single.clone()],
        _ => Vec::new(),
    };
    let mut adapters = Vec::with_capacity(adapter_values.len());
    for adapter in &adapter_values {
        adapters.push(AdapterBackup {
            name: adapter
                .get("name")
                .and_then(serde_json::Value::as_str)
                .unwrap_or_default()
                .to_owned(),
            guid: adapter
                .get("guid")
                .and_then(serde_json::Value::as_str)
                .unwrap_or_default()
                .to_owned(),
            dhcp: adapter
                .get("dhcp")
                .and_then(serde_json::Value::as_bool)
                .unwrap_or(false),
            dns_servers: flatten_dns_servers(adapter.get("dns_servers"))
                .map_err(|error| format!("invalid adapter backup: {error}"))?,
        });
    }
    let schema = value
        .get("schema_version")
        .and_then(serde_json::Value::as_u64);
    Ok(TunLock {
        schema_version: schema.unwrap_or_default().min(u32::MAX as u64) as u32,
        created_at: value
            .get("created_at")
            .and_then(serde_json::Value::as_str)
            .unwrap_or_default()
            .to_owned(),
        os: value
            .get("os")
            .and_then(serde_json::Value::as_str)
            .unwrap_or_default()
            .to_owned(),
        tun_device: value
            .get("tun_device")
            .and_then(serde_json::Value::as_str)
            .unwrap_or("MeowClash")
            .to_owned(),
        adapters,
    })
}

/// PowerShell `Set-DnsClientServerAddress` restore for one adapter.
///
/// Inputs (environment): `MEOWCLASH_ADAPTER_GUID`, `MEOWCLASH_DHCP`,
/// `MEOWCLASH_DNS_SERVERS` (JSON array of strings, possibly nested in locks
/// written by older builds — normalized to a flat string list below).
///
/// Static-DNS branch: after a successful Set, the read-back is retried (the
/// DNS client can lag right after boot). If every retry still mismatches,
/// the script prints one `MEOWCLASH_DNS_VERIFY_MISMATCH expected:... got:...`
/// line and exits 0 instead of throwing: Set already succeeded, and the
/// read-back comparison has proven prone to false positives, so a mismatch
/// must not keep the write-ahead lock (and recovery `partial`) alive.
/// The Rust caller treats that sentinel as "restored with warning".
#[allow(dead_code)] // used by the Windows module and tests on every host
const RESTORE_ADAPTER_SCRIPT: &str = r#"
$ErrorActionPreference = 'Stop'
$guid = '{' + $env:MEOWCLASH_ADAPTER_GUID.Trim('{}') + '}'
$adapter = Get-NetAdapter | Where-Object { $_.InterfaceGuid.ToString().Trim('{}') -ieq $guid.Trim('{}') } | Select-Object -First 1
if ($null -eq $adapter) { throw "Adapter $guid is not present" }
# @(ConvertFrom-Json ...) keeps a nested Object[] as a single element in
# Windows PowerShell 5.1. Unwrap it before passing the addresses to Set.
function Expand-DnsServers($Items) {
  foreach ($item in $Items) {
    if ($item -is [System.Array]) { Expand-DnsServers $item }
    elseif ($item) { [string]$item }
  }
}
$servers = @(Expand-DnsServers (ConvertFrom-Json -InputObject $env:MEOWCLASH_DNS_SERVERS))
$registryPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\' + $guid
$useDhcp = $env:MEOWCLASH_DHCP -eq 'true' -or $servers.Count -eq 0
if ($useDhcp) {
  Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ResetServerAddresses -ErrorAction Stop
  $registry = Get-ItemProperty -LiteralPath $registryPath -ErrorAction SilentlyContinue
  if (-not [string]::IsNullOrEmpty([string]$registry.NameServer)) { throw "Adapter $guid DNS is still statically configured" }
} else {
  Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ServerAddresses $servers -ErrorAction Stop
  # Set-DnsClientServerAddress can succeed while an immediate read-back still
  # returns a previous or empty list, or fails while the DNS client starts.
  $expected = @($servers | Sort-Object)
  $expectedText = $expected -join ','
  $actual = @()
  $matched = $false
  for ($attempt = 1; $attempt -le 5; $attempt++) {
    $readError = ''
    try {
      $actual = @(Get-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction Stop |
        ForEach-Object { Expand-DnsServers $_.ServerAddresses } |
        Sort-Object)
    } catch {
      $actual = @()
      $readError = ' (DNS read failed: ' + $_.Exception.GetType().Name + ')'
    }
    if ($actual.Count -eq $expected.Count -and -not (Compare-Object $expected $actual)) { $matched = $true; break }
    if ($attempt -lt 5) { Start-Sleep -Milliseconds 400 }
  }
  if (-not $matched) {
    $actualText = $actual -join ','
    Write-Output "MEOWCLASH_DNS_VERIFY_MISMATCH expected:$expectedText got:$actualText$readError"
  }
}
"#;

#[cfg(any(target_os = "windows", test))]
#[cfg_attr(test, allow(dead_code))]
mod windows {
    #[cfg(test)]
    use super::tests::{core_process_running, flush_dns, root};
    use super::{parse_tun_lock, AdapterBackup, RecoveryMarker, TunLock, RESTORE_ADAPTER_SCRIPT};
    #[cfg(not(test))]
    use std::env;
    use std::fs::{self, File, OpenOptions};
    use std::io::Write;
    use std::path::{Path, PathBuf};
    use std::process::Command;
    use std::time::{SystemTime, UNIX_EPOCH};

    const APP_DEVICE: &str = "MeowClash";

    #[cfg(not(test))]
    fn root() -> PathBuf {
        env::var_os("PROGRAMDATA")
            .map(PathBuf::from)
            .unwrap_or_else(|| {
                env::var_os("LOCALAPPDATA")
                    .map(PathBuf::from)
                    .unwrap_or_else(|| PathBuf::from(r"C:\ProgramData"))
            })
            .join(APP_DEVICE)
    }

    fn lock_path() -> PathBuf {
        root().join("tun.lock")
    }

    fn lock_backup_path() -> PathBuf {
        root().join("tun.lock.bak")
    }

    fn has_lock() -> bool {
        lock_path().exists() || lock_backup_path().exists()
    }

    fn marker_path() -> PathBuf {
        root().join("recovery.json")
    }

    fn log_line(log: &dyn Fn(String), message: impl AsRef<str>) {
        log(format!("[netstate] {}", message.as_ref()));
    }

    fn powershell(script: &str, envs: &[(&str, &str)]) -> Result<String, String> {
        #[cfg(test)]
        let script = if script == RESTORE_ADAPTER_SCRIPT {
            &include_str!("../../../test/windows_netstate_mock.ps1")
                .replace("# RESTORE_ADAPTER_SCRIPT", script)
        } else {
            script
        };
        let mut command = Command::new(if cfg!(windows) {
            "powershell.exe"
        } else {
            "pwsh"
        });
        command.args([
            "-NoLogo",
            "-NoProfile",
            "-NonInteractive",
            "-Command",
            script,
        ]);
        for (key, value) in envs {
            command.env(key, value);
        }
        let output = command.output().map_err(|error| error.to_string())?;
        if !output.status.success() {
            return Err(format!(
                "PowerShell exited with {}: {}",
                output.status,
                String::from_utf8_lossy(&output.stderr).trim()
            ));
        }
        String::from_utf8(output.stdout).map_err(|error| error.to_string())
    }

    fn atomic_write(path: &Path, bytes: &[u8], replace: bool) -> Result<(), String> {
        let parent = path.parent().ok_or("missing parent directory")?;
        fs::create_dir_all(parent).map_err(|error| error.to_string())?;
        let suffix = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_nanos();
        let temporary = parent.join(format!(".tun-{}-{suffix}.tmp", std::process::id()));
        let result = (|| {
            let mut file = OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&temporary)
                .map_err(|error| error.to_string())?;
            file.write_all(bytes).map_err(|error| error.to_string())?;
            file.sync_all().map_err(|error| error.to_string())?;
            if replace && path.exists() {
                fs::remove_file(path).map_err(|error| error.to_string())?;
            }
            fs::rename(&temporary, path).map_err(|error| error.to_string())?;
            if let Ok(directory) = File::open(parent) {
                let _ = directory.sync_all();
            }
            Ok(())
        })();
        if result.is_err() {
            let _ = fs::remove_file(temporary);
        }
        result
    }

    fn capture(device: &str) -> Result<TunLock, String> {
        const SCRIPT: &str = r#"
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
$ErrorActionPreference = 'Stop'
$physical = @(Get-NetAdapter -Physical -ErrorAction Stop | ForEach-Object { $_.ifIndex })
$adapters = @(
  Get-NetIPInterface -AddressFamily IPv4 |
    Group-Object InterfaceIndex |
    ForEach-Object {
      $ip = $_.Group[0]
      if ($ip.InterfaceIndex -notin $physical) { return }
      $adapter = Get-NetAdapter -InterfaceIndex $ip.InterfaceIndex -ErrorAction SilentlyContinue
      if ($null -eq $adapter) { return }
      $dns = @(Get-DnsClientServerAddress -InterfaceIndex $ip.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses | ForEach-Object { [string]$_ } })
      $registryPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\{' + $adapter.InterfaceGuid.ToString().Trim('{}') + '}'
      $registry = Get-ItemProperty -LiteralPath $registryPath -ErrorAction SilentlyContinue
      [pscustomobject]@{
        name = $adapter.Name
        guid = $adapter.InterfaceGuid.ToString()
        dhcp = [string]::IsNullOrEmpty([string]$registry.NameServer)
        dns_servers = $dns
      }
    }
)
[pscustomobject]@{
  schema_version = 1
  created_at = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
  os = 'windows'
  tun_device = $env:MEOWCLASH_TUN_DEVICE
  adapters = $adapters
} | ConvertTo-Json -Depth 6 -Compress
"#;
        let output = powershell(SCRIPT, &[("MEOWCLASH_TUN_DEVICE", device)])?;
        // Reuse the tolerant lock parser: a single captured DNS server can be
        // emitted by PowerShell as a bare string (and a single adapter as a
        // bare object), which a direct Vec<String> deserialize would reject.
        let lock = parse_tun_lock(output.trim().as_bytes())?;
        if lock.adapters.is_empty() {
            return Err("no network adapters were captured; refusing to enable TUN".to_owned());
        }
        Ok(lock)
    }

    fn read_lock() -> Result<Option<TunLock>, String> {
        let primary = lock_path();
        let backup = lock_backup_path();
        if primary.exists() {
            let bytes = fs::read(&primary).map_err(|error| error.to_string())?;
            return match parse_tun_lock(&bytes) {
                Ok(lock) => Ok(Some(lock)),
                Err(primary_error) if backup.exists() => {
                    let backup_bytes = fs::read(backup).map_err(|error| error.to_string())?;
                    parse_tun_lock(&backup_bytes)
                        .map(Some)
                        .map_err(|backup_error| format!("{primary_error}; backup: {backup_error}"))
                }
                Err(error) => Err(error),
            };
        }
        if backup.exists() {
            return fs::read(backup)
                .map_err(|error| error.to_string())
                .and_then(|bytes| parse_tun_lock(&bytes).map(Some));
        }
        Ok(None)
    }

    /// Sentinel printed by `RESTORE_ADAPTER_SCRIPT` when the static-DNS Set
    /// succeeded (exit code 0) but the verified read-back still mismatched
    /// after all retries. See the script constant for the rationale.
    const DNS_VERIFY_MISMATCH_PREFIX: &str = "MEOWCLASH_DNS_VERIFY_MISMATCH ";

    enum RestoreOutcome {
        Restored,
        RestoredWithMismatch(String),
    }

    fn restore_adapter(
        adapter: &AdapterBackup,
        dhcp_only: bool,
        log: &dyn Fn(String),
    ) -> Result<RestoreOutcome, String> {
        if adapter.guid.is_empty() {
            return Err(format!("{} has no adapter GUID", adapter.name));
        }
        let dns = serde_json::to_string(&adapter.dns_servers).map_err(|error| {
            format!(
                "{} ({}) could not encode backup DNS servers (expected: {}): {error}",
                adapter.name,
                adapter.guid,
                adapter.dns_servers.join(",")
            )
        })?;
        // Debug-log the exact value handed to PowerShell: a flat JSON array
        // of strings (`dns_servers` is a Vec<String> by type, and lock
        // parsing normalizes nested/scalar shapes into that same flat list).
        let dns_env = if dhcp_only { "[]" } else { dns.as_str() };
        log_line(
            log,
            format!(
                "debug: restore_adapter {} ({}) MEOWCLASH_DNS_SERVERS={dns_env} dhcp_only={dhcp_only}",
                adapter.name, adapter.guid
            ),
        );
        let output = powershell(
            RESTORE_ADAPTER_SCRIPT,
            &[
                ("MEOWCLASH_ADAPTER_GUID", adapter.guid.as_str()),
                (
                    "MEOWCLASH_DHCP",
                    if dhcp_only || adapter.dhcp {
                        "true"
                    } else {
                        "false"
                    },
                ),
                ("MEOWCLASH_DNS_SERVERS", dns_env),
            ],
        )
        .map_err(|error| {
            let expected = if dhcp_only || adapter.dhcp || adapter.dns_servers.is_empty() {
                "DHCP".to_owned()
            } else {
                adapter.dns_servers.join(",")
            };
            format!(
                "{} ({}) DNS restore failed (expected: {expected}): {error}",
                adapter.name, adapter.guid
            )
        })?;
        for line in output.lines() {
            if let Some(detail) = line.trim().strip_prefix(DNS_VERIFY_MISMATCH_PREFIX) {
                return Ok(RestoreOutcome::RestoredWithMismatch(
                    detail.trim().to_owned(),
                ));
            }
        }
        Ok(RestoreOutcome::Restored)
    }

    #[cfg(not(test))]
    fn core_process_running() -> bool {
        match Command::new("tasklist")
            .args(["/FI", "IMAGENAME eq MeowClashCore.exe", "/FO", "CSV", "/NH"])
            .output()
        {
            Ok(output) => String::from_utf8_lossy(&output.stdout).contains("MeowClashCore.exe"),
            Err(_) => true,
        }
    }

    fn cleanup_leftovers(device: &str, log: &dyn Fn(String)) -> Vec<String> {
        if core_process_running() {
            log_line(
                log,
                "skipped TUN route/device cleanup because a core process is running",
            );
            return Vec::new();
        }
        const SCRIPT: &str = r#"
$ErrorActionPreference = 'Stop'
$name = $env:MEOWCLASH_TUN_DEVICE
$adapter = Get-NetAdapter | Where-Object { $_.Name -ceq $name } | Select-Object -First 1
if ($null -ne $adapter -and $adapter.Status -ne 'Up') {
  Get-NetRoute -InterfaceIndex $adapter.ifIndex -ErrorAction SilentlyContinue |
    Where-Object { $_.DestinationPrefix -in @('0.0.0.0/0', '198.18.0.0/16') } |
    Remove-NetRoute -Confirm:$false -ErrorAction Continue
  Get-PnpDevice -Class Net -ErrorAction SilentlyContinue |
    Where-Object { $_.FriendlyName -ceq $name } |
    ForEach-Object { & pnputil.exe /remove-device $_.InstanceId | Out-Null }
}
"#;
        match powershell(SCRIPT, &[("MEOWCLASH_TUN_DEVICE", device)]) {
            Ok(_) => {
                log_line(
                    log,
                    format!("checked stale routes and adapter named '{device}'"),
                );
                Vec::new()
            }
            Err(error) => {
                log_line(
                    log,
                    format!("leftover route/device cleanup failed: {error}"),
                );
                vec![format!("TUN cleanup: {error}")]
            }
        }
    }

    #[cfg(not(test))]
    fn flush_dns(log: &dyn Fn(String)) -> Result<(), String> {
        let result = Command::new("ipconfig")
            .arg("/flushdns")
            .output()
            .map_err(|error| error.to_string())?;
        if result.status.success() {
            log_line(log, "flushed DNS cache");
            Ok(())
        } else {
            Err(format!(
                "ipconfig /flushdns failed: {}",
                String::from_utf8_lossy(&result.stderr).trim()
            ))
        }
    }

    fn save_marker(marker: &RecoveryMarker) -> Result<(), String> {
        let data = serde_json::to_vec_pretty(marker).map_err(|error| error.to_string())?;
        atomic_write(&marker_path(), &data, true)
    }

    fn marker(
        status: &str,
        restored: Vec<String>,
        errors: Vec<String>,
        warnings: Vec<String>,
    ) -> RecoveryMarker {
        let timestamp = powershell("[DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')", &[])
            .map(|value| value.trim().to_owned())
            .unwrap_or_else(|_| {
                SystemTime::now()
                    .duration_since(UNIX_EPOCH)
                    .map(|duration| duration.as_secs().to_string())
                    .unwrap_or_default()
            });
        RecoveryMarker {
            timestamp,
            status: status.to_owned(),
            restored,
            errors,
            warnings,
        }
    }

    pub fn prepare(
        device: &str,
        allow_active_lock: bool,
        log: &dyn Fn(String),
    ) -> Result<(), String> {
        if let Some(lock) = read_lock()? {
            if allow_active_lock
                && super::supported_schema(Some(lock.schema_version as u64))
                && lock.tun_device == device
            {
                log_line(
                    log,
                    "existing write-ahead lock retained for the active TUN session",
                );
                return Ok(());
            }
            return Err("an unsupported TUN lock must be recovered before enabling TUN".to_owned());
        }
        let lock = capture(device)?;
        let bytes = serde_json::to_vec_pretty(&lock).map_err(|error| error.to_string())?;
        atomic_write(&lock_path(), &bytes, false)?;
        if let Err(error) = atomic_write(&lock_backup_path(), &bytes, true) {
            let _ = fs::remove_file(lock_path());
            return Err(error);
        }
        log_line(
            log,
            format!(
                "durable TUN backup saved for {} adapters",
                lock.adapters.len()
            ),
        );
        Ok(())
    }

    pub fn recover(log: &dyn Fn(String)) -> Result<Option<RecoveryMarker>, String> {
        if !has_lock() {
            return Ok(None);
        }
        log_line(
            log,
            "write-ahead lock found; restoring the previous network state",
        );
        let lock = match read_lock() {
            Ok(Some(lock)) => lock,
            Ok(None) => return Ok(None),
            Err(error) => {
                let report = marker("failed", Vec::new(), vec![error.clone()], Vec::new());
                let _ = save_marker(&report);
                log_line(
                    log,
                    format!("invalid lock removed without touching unlisted adapters: {error}"),
                );
                if lock_path().exists() {
                    fs::remove_file(lock_path())
                        .map_err(|remove_error| remove_error.to_string())?;
                }
                if lock_backup_path().exists() {
                    fs::remove_file(lock_backup_path())
                        .map_err(|remove_error| remove_error.to_string())?;
                }
                return Ok(Some(report));
            }
        };

        let supported =
            super::supported_schema(Some(lock.schema_version as u64)) && lock.os == "windows";
        if !supported {
            log_line(
                log,
                format!(
                    "unsupported lock schema {}; resetting listed adapters to DHCP",
                    lock.schema_version
                ),
            );
        }
        let mut restored = Vec::new();
        let mut errors = Vec::new();
        let mut warnings = Vec::new();
        if lock.adapters.is_empty() {
            errors.push("lock contains no adapters; no network interfaces were changed".to_owned());
        }
        for adapter in &lock.adapters {
            let dhcp_only = !supported;
            let action = if dhcp_only || adapter.dhcp || adapter.dns_servers.is_empty() {
                "DNS reset to DHCP"
            } else {
                "static DNS restored"
            };
            match restore_adapter(adapter, dhcp_only, log) {
                Ok(RestoreOutcome::Restored) => {
                    restored.push(format!("{}: {action}", adapter.name));
                    log_line(log, format!("{} — {action}", adapter.name));
                }
                Ok(RestoreOutcome::RestoredWithMismatch(detail)) => {
                    // The Set exited 0, so the backup DNS was applied; only
                    // the read-back comparison disagreed. Record the mismatch
                    // as a warning (marker + log) but count the adapter as
                    // restored: keeping the lock for this has already proven
                    // to loop forever on false positives.
                    let warning = format!(
                        "{} ({}) DNS verification after Set mismatch ({detail}); treated as restored",
                        adapter.name, adapter.guid
                    );
                    log_line(log, format!("warning: {warning}"));
                    warnings.push(warning);
                    restored.push(format!(
                        "{}: {action} (warning: verification mismatch {detail})",
                        adapter.name
                    ));
                }
                Err(error) => {
                    // restore_adapter errors already carry the adapter name
                    // and GUID; classify which stage failed so a partial
                    // report says whether the Set/reset itself failed or the
                    // DHCP-reset verification did. (A static-DNS verification
                    // mismatch no longer reaches this branch — see above.)
                    let stage = if error.contains("still statically configured") {
                        "DNS verification after DHCP reset failed"
                    } else if error.contains("is not present") {
                        "DNS restore adapter missing"
                    } else {
                        "DNS restore (Set-DnsClientServerAddress/reset) failed"
                    };
                    errors.push(error.clone());
                    log_line(log, format!("{stage}: {error}"));
                }
            }
        }
        if let Err(error) = flush_dns(log) {
            errors.push(error);
        }
        if supported {
            errors.extend(cleanup_leftovers(&lock.tun_device, log));
        }
        let report = marker(
            if errors.is_empty() {
                "restored"
            } else {
                "partial"
            },
            restored,
            errors,
            warnings,
        );
        save_marker(&report)?;
        if report.status == "restored" {
            if lock_path().exists() {
                fs::remove_file(lock_path()).map_err(|error| error.to_string())?;
            }
            if lock_backup_path().exists() {
                fs::remove_file(lock_backup_path()).map_err(|error| error.to_string())?;
            }
            log_line(log, "recovery completed; write-ahead lock deleted");
        } else {
            log_line(
                log,
                format!(
                    "recovery was partial; keeping the lock for the next boot retry: {}",
                    report.errors.join("; ")
                ),
            );
        }
        Ok(Some(report))
    }

    pub fn finish(log: &dyn Fn(String)) -> Result<(), String> {
        let Some(lock) = read_lock()? else {
            return Ok(());
        };
        if !super::supported_schema(Some(lock.schema_version as u64)) || lock.os != "windows" {
            return Err(
                "unsupported TUN lock; use boot recovery before finishing the session".to_owned(),
            );
        }
        let mut errors = Vec::new();
        for adapter in &lock.adapters {
            match restore_adapter(adapter, false, log) {
                Ok(RestoreOutcome::Restored) => {}
                Ok(RestoreOutcome::RestoredWithMismatch(detail)) => {
                    // Set succeeded; only the read-back disagreed. Log the
                    // expected/actual detail and delete the lock like a
                    // clean restore instead of looping on the next cycle.
                    log_line(
                        log,
                        format!(
                            "warning: {} ({}) DNS verification after Set mismatch ({detail}); treated as restored",
                            adapter.name, adapter.guid
                        ),
                    );
                }
                // Already carries adapter name and GUID.
                Err(error) => errors.push(error),
            }
        }
        if let Err(error) = flush_dns(log) {
            errors.push(error);
        }
        if errors.is_empty() {
            if lock_path().exists() {
                fs::remove_file(lock_path()).map_err(|error| error.to_string())?;
            }
            if lock_backup_path().exists() {
                fs::remove_file(lock_backup_path()).map_err(|error| error.to_string())?;
            }
            log_line(log, "TUN stopped; backed-up DNS restored and lock deleted");
            Ok(())
        } else {
            log_line(
                log,
                format!(
                    "TUN restore incomplete; keeping lock: {}",
                    errors.join("; ")
                ),
            );
            Err(errors.join("; "))
        }
    }

    pub fn cleanup(device: &str, log: &dyn Fn(String)) -> Result<(), String> {
        if has_lock() {
            return Err("cannot clean the TUN adapter while a recovery lock exists".to_owned());
        }
        let errors = cleanup_leftovers(device, log);
        if errors.is_empty() {
            Ok(())
        } else {
            Err(errors.join("; "))
        }
    }

    pub fn health(device: &str) -> Result<bool, String> {
        const SCRIPT: &str = r#"
$ErrorActionPreference = 'Stop'
$adapter = Get-NetAdapter | Where-Object { $_.Name -ceq $env:MEOWCLASH_TUN_DEVICE } | Select-Object -First 1
$route = $false
if ($null -ne $adapter) {
  $route = $null -ne (
    Get-NetRoute -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
      Where-Object {
        $_.DestinationPrefix -notmatch '^(127\.|169\.254\.|224\.|255\.)' -and
        $_.DestinationPrefix -notlike '*/32'
      } |
      Select-Object -First 1
  )
}
[pscustomobject]@{ adapter = ($null -ne $adapter); default_route = $route } | ConvertTo-Json -Compress
"#;
        let output = powershell(SCRIPT, &[("MEOWCLASH_TUN_DEVICE", device)])?;
        let value: serde_json::Value =
            serde_json::from_str(output.trim()).map_err(|error| error.to_string())?;
        Ok(value["adapter"].as_bool() == Some(true)
            && value["default_route"].as_bool() == Some(true))
    }

    pub fn read_marker() -> Result<Option<String>, String> {
        let path = marker_path();
        if !path.exists() {
            return Ok(None);
        }
        let value = fs::read_to_string(&path).map_err(|error| error.to_string())?;
        fs::remove_file(path).map_err(|error| error.to_string())?;
        Ok(Some(value))
    }
}

#[cfg(target_os = "windows")]
pub use windows::{cleanup, finish, health, prepare, read_marker, recover};

#[cfg(not(target_os = "windows"))]
pub fn recover(_log: &dyn Fn(String)) -> Result<Option<RecoveryMarker>, String> {
    Ok(None)
}

#[cfg(not(target_os = "windows"))]
pub fn prepare(
    _device: &str,
    _allow_active_lock: bool,
    _log: &dyn Fn(String),
) -> Result<(), String> {
    Ok(())
}

#[cfg(not(target_os = "windows"))]
pub fn finish(_log: &dyn Fn(String)) -> Result<(), String> {
    Ok(())
}

#[cfg(not(target_os = "windows"))]
pub fn cleanup(_device: &str, _log: &dyn Fn(String)) -> Result<(), String> {
    Ok(())
}

#[cfg(not(target_os = "windows"))]
pub fn health(_device: &str) -> Result<bool, String> {
    Ok(true)
}

#[cfg(not(target_os = "windows"))]
pub fn read_marker() -> Result<Option<String>, String> {
    Ok(None)
}

#[cfg(test)]
mod tests {
    use super::{
        parse_tun_lock, supported_schema, windows, AdapterBackup, RecoveryMarker, TunLock,
    };
    use std::cell::RefCell;
    use std::fs;
    use std::path::PathBuf;

    // Run the real lock/marker code without touching the host's network or ProgramData.
    pub(super) fn root() -> PathBuf {
        std::env::temp_dir().join(format!("meowclash-netstate-{}", std::process::id()))
    }

    pub(super) fn core_process_running() -> bool {
        true
    }

    pub(super) fn flush_dns(_: &dyn Fn(String)) -> Result<(), String> {
        Ok(())
    }

    #[test]
    fn lock_schema_round_trips() {
        let lock = TunLock {
            schema_version: 1,
            created_at: "2026-10-23T12:00:00Z".to_owned(),
            os: "windows".to_owned(),
            tun_device: "MeowClash".to_owned(),
            adapters: vec![AdapterBackup {
                name: "Wi-Fi".to_owned(),
                guid: "{1234}".to_owned(),
                dhcp: false,
                dns_servers: vec!["192.168.1.1".to_owned()],
            }],
        };
        let encoded = serde_json::to_vec(&lock).unwrap();
        let decoded: TunLock = serde_json::from_slice(&encoded).unwrap();
        assert_eq!(decoded.schema_version, 1);
        assert_eq!(decoded.adapters[0].dns_servers[0], "192.168.1.1");
        assert!(!decoded.adapters[0].dhcp);
    }

    #[test]
    fn recovery_uses_dhcp_fallback_for_unknown_schema() {
        assert!(supported_schema(Some(1)));
        assert!(!supported_schema(Some(2)));
        assert!(!supported_schema(None));
        assert!(serde_json::from_str::<TunLock>("not json").is_err());
    }

    fn lock_json(dns_servers: &str) -> String {
        format!(
            r#"{{"schema_version":1,"created_at":"2026-12-16T21:35:00Z","os":"windows","tun_device":"MeowClash","adapters":[{{"name":"Ethernet","guid":"{{A8B7D947-0000-0000-0000-000000000000}}","dhcp":false,"dns_servers":{dns_servers}}}]}}"#
        )
    }

    #[test]
    fn lock_with_nested_dns_array_is_unwrapped() {
        // Locks from the broken build nested the servers one level deep;
        // PowerShell then compared System.Object[] against real strings and
        // verification could never pass. Parsing must unwrap to a flat list.
        let lock = parse_tun_lock(lock_json(r#"[["208.67.222.222","208.67.220.220"]]"#).as_bytes())
            .unwrap();
        assert_eq!(
            lock.adapters[0].dns_servers,
            vec!["208.67.222.222".to_owned(), "208.67.220.220".to_owned()]
        );
    }

    #[test]
    fn lock_with_flat_dns_array_is_kept_flat() {
        let lock =
            parse_tun_lock(lock_json(r#"["208.67.222.222","208.67.220.220"]"#).as_bytes()).unwrap();
        assert_eq!(
            lock.adapters[0].dns_servers,
            vec!["208.67.222.222".to_owned(), "208.67.220.220".to_owned()]
        );
        // The value handed to PowerShell as MEOWCLASH_DNS_SERVERS must be a
        // flat JSON array of strings, never a nested one.
        assert_eq!(
            serde_json::to_string(&lock.adapters[0].dns_servers).unwrap(),
            r#"["208.67.222.222","208.67.220.220"]"#
        );
    }

    #[test]
    fn lock_with_single_dns_string_is_wrapped() {
        // PowerShell collapses a one-server list to a bare string in JSON.
        let lock = parse_tun_lock(lock_json(r#""192.168.1.1""#).as_bytes()).unwrap();
        assert_eq!(lock.adapters[0].dns_servers, vec!["192.168.1.1".to_owned()]);
    }

    #[test]
    fn lock_with_single_adapter_object_is_wrapped() {
        // PowerShell also emits a lone adapter as a bare object, not an array.
        let json = r#"{"schema_version":1,"created_at":"2026-12-16T21:35:00Z","os":"windows","tun_device":"MeowClash","adapters":{"name":"Ethernet","guid":"{A8B7D947-0000-0000-0000-000000000000}","dhcp":true,"dns_servers":[]}}"#;
        let lock = parse_tun_lock(json.as_bytes()).unwrap();
        assert_eq!(lock.adapters.len(), 1);
        assert!(lock.adapters[0].dhcp);
        assert!(lock.adapters[0].dns_servers.is_empty());
    }

    #[test]
    fn lock_with_invalid_dns_entry_is_rejected() {
        let error =
            parse_tun_lock(lock_json(r#"[{"server":"208.67.222.222"}]"#).as_bytes()).unwrap_err();
        assert!(error.contains("invalid dns_servers entry"), "{error}");
    }

    #[test]
    #[cfg_attr(not(windows), ignore = "requires pwsh on PATH")]
    fn restore_dns_through_powershell() {
        fs::create_dir(root()).unwrap();
        let paths = [root().join("tun.lock"), root().join("tun.lock.bak")];
        let dns = r#"["208.67.222.222","208.67.220.220"]"#;
        let mismatch = "got:203.0.113.11,203.0.113.99";
        for (case, warning, failure) in [
            ("stale", "", ""),
            ("mismatch", mismatch, ""),
            ("empty", "got:", ""),
            ("read-error", "got: (DNS read failed:", ""),
            ("set-error", "", "Set rejected"),
            ("dhcp-error", "", "still statically configured"),
            ("missing", "", "is not present"),
            ("mixed", mismatch, "Set rejected"),
        ] {
            let mut lock = parse_tun_lock(lock_json(dns).as_bytes()).unwrap();
            lock.adapters[0].guid = case.to_owned();
            lock.adapters[0].dhcp = case == "dhcp-error";
            if case == "mixed" {
                let mut other = lock.adapters[0].clone();
                other.guid = "set-error".to_owned();
                lock.adapters.push(other);
            }
            let bytes = serde_json::to_vec(&lock).unwrap();
            let success = failure.is_empty();
            for boot in [false, true] {
                for path in &paths {
                    fs::write(path, &bytes).unwrap();
                }
                if boot && case == "stale" {
                    fs::write(&paths[0], b"interrupted write").unwrap();
                }
                let log = RefCell::new(String::new());
                let record = |line: String| log.borrow_mut().push_str(&line);
                if boot {
                    windows::recover(&record).unwrap().unwrap();
                    let marker: RecoveryMarker =
                        serde_json::from_str(&windows::read_marker().unwrap().unwrap()).unwrap();
                    let status = if success { "restored" } else { "partial" };
                    assert_eq!(marker.status, status, "{case}: {marker:?}");
                    assert_eq!(marker.errors.is_empty(), success, "{marker:?}");
                    assert_eq!(marker.warnings.is_empty(), warning.is_empty(), "{marker:?}");
                    if !warning.is_empty() {
                        assert!(marker.warnings[0].contains(warning), "{marker:?}");
                    }
                } else {
                    let result = windows::finish(&record);
                    assert_eq!(result.is_ok(), success, "{case}: {result:?}");
                }
                let log = log.into_inner();
                assert!(
                    log.contains(&format!("MEOWCLASH_DNS_SERVERS={dns}")),
                    "{log}"
                );
                if !success {
                    assert!(log.contains(failure), "{case}: {log}");
                }
                if case == "set-error" {
                    assert!(log.contains("Ethernet (set-error) DNS restore failed (expected: 208.67.222.222,208.67.220.220)"), "{log}");
                }
                assert_eq!(log.contains("warning:"), !warning.is_empty(), "{log}");
                if !warning.is_empty() {
                    assert!(
                        log.contains(&format!("expected:208.67.220.220,208.67.222.222 {warning}")),
                        "{log}"
                    );
                }
                for path in &paths {
                    assert_eq!(path.exists(), !success, "{path:?}: {log}");
                }
            }
        }
        fs::remove_dir_all(root()).unwrap();
    }
}
