use std::path::Path;
use subtle::ConstantTimeEq;
use warp::{http::HeaderMap, Filter, Rejection};

const HEADER: &str = "x-meowclash-token";

/// Only the Windows service provisions credentials. Console tests can use an
/// isolated PROGRAMDATA with a pre-provisioned token on other platforms.
pub fn load() -> anyhow::Result<String> {
    let data =
        std::env::var_os("PROGRAMDATA").ok_or_else(|| anyhow::anyhow!("Missing PROGRAMDATA"))?;
    let path = Path::new(&data).join("MeowClash").join("helper.token");
    #[cfg(windows)]
    provision(&path)?;
    let token = std::fs::read_to_string(path)?;
    anyhow::ensure!(
        token.len() == 64 && token.bytes().all(|b| b.is_ascii_hexdigit()),
        "Invalid helper token file"
    );
    Ok(token)
}

#[cfg(windows)]
fn provision(path: &Path) -> anyhow::Result<()> {
    let root =
        std::env::var_os("SystemRoot").ok_or_else(|| anyhow::anyhow!("Missing SystemRoot"))?;
    let output = std::process::Command::new(
        Path::new(&root).join(r"System32\WindowsPowerShell\v1.0\powershell.exe"),
    )
    .args([
        "-NoProfile",
        "-NonInteractive",
        "-Command",
        include_str!("helper_token.ps1"),
    ])
    .env("MEOWCLASH_TOKEN_FILE", path)
    .output()?;
    anyhow::ensure!(output.status.success(), "Cannot secure helper token file");
    Ok(())
}

#[derive(Debug)]
pub struct Forbidden;
impl warp::reject::Reject for Forbidden {}

pub fn require(token: String) -> impl Filter<Extract = (), Error = Rejection> + Clone {
    warp::header::headers_cloned()
        .and_then(move |headers: HeaderMap| {
            let mut values = headers.get_all(HEADER).iter();
            let valid = values.next().is_some_and(|value| {
                bool::from(token.as_bytes().ct_eq(value.as_bytes())) && values.next().is_none()
            });
            async move {
                if valid {
                    Ok(())
                } else {
                    Err(warp::reject::custom(Forbidden))
                }
            }
        })
        .untuple_one()
}
