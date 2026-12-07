//! What Tamagi Status shows, with no toolkit in it: who the system is
//! (`os-release`) and its bootc deployments (booted, staged, rollback).
//!
//! The deployments come from the copy of `bootc status --format json` the
//! system publishes for the desktop (`/run/tamagi/bootc-status.json`,
//! refreshed by tamagi-update): reading it needs no root. Only reads, never
//! a command that changes anything.

use crate::json::{self, Value};

/// `/etc/os-release` (or `/run/host/os-release` inside a Flatpak).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct OsRelease {
    pub name: String,
    pub version: String,
    pub variant: String,
    pub codename: String,
    /// IMAGE_VERSION: the version with the build date.
    pub build: String,
}

/// Parses os-release: KEY=value lines, values optionally quoted.
pub fn parse_os_release(text: &str) -> OsRelease {
    let mut os = OsRelease::default();
    for line in text.lines() {
        let Some((key, raw)) = line.split_once('=') else { continue };
        let value = unquote(raw.trim());
        match key.trim() {
            "NAME" => os.name = value,
            "VERSION" => os.version = value,
            "VERSION_ID" if os.version.is_empty() => os.version = value,
            "IMAGE_VERSION" => os.build = value,
            "VARIANT" => os.variant = value,
            "VERSION_CODENAME" => os.codename = value,
            _ => {}
        }
    }
    os
}

fn unquote(raw: &str) -> String {
    let inner = raw.strip_prefix('"').and_then(|r| r.strip_suffix('"')).or_else(|| raw.strip_prefix('\'').and_then(|r| r.strip_suffix('\''))).unwrap_or(raw);
    inner.replace("\\\"", "\"").replace("\\\\", "\\")
}

/// One bootc deployment.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Deployment {
    pub image: String,
    pub version: String,
    pub timestamp: String,
    pub digest: String,
    /// Downloaded but held back (the Secure Boot guard): not applied at reboot.
    pub download_only: bool,
}

/// The deployments bootc reports.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Deployments {
    /// The image the system follows for updates.
    pub tracking: String,
    pub booted: Option<Deployment>,
    pub staged: Option<Deployment>,
    pub rollback: Option<Deployment>,
}

fn deployment(v: &Value) -> Option<Deployment> {
    if v.is_null() {
        return None;
    }
    let image = v.get("image");
    Some(Deployment {
        image: image.get("image").get("image").as_str().to_string(),
        version: image.get("version").as_str().to_string(),
        timestamp: image.get("timestamp").as_str().to_string(),
        digest: image.get("imageDigest").as_str().to_string(),
        download_only: v.get("downloadOnly").as_bool(),
    })
}

/// Parses `bootc status --format json`. Missing parts (no staged update, no
/// rollback) are None; text that is not a BootcHost is an error.
pub fn parse_bootc(text: &str) -> Result<Deployments, String> {
    let root = json::parse(text).map_err(|e| format!("bootc status: {e}"))?;
    if root.get("kind").as_str() != "BootcHost" {
        return Err("bootc status: not a BootcHost document".into());
    }
    let status = root.get("status");
    Ok(Deployments {
        tracking: root.get("spec").get("image").get("image").as_str().to_string(),
        booted: deployment(status.get("booted")),
        staged: deployment(status.get("staged")),
        rollback: deployment(status.get("rollback")),
    })
}

/// "sha256:b9eb34c8…" -> "b9eb34c8150a" (enough to tell two images apart).
pub fn short_digest(digest: &str) -> String {
    digest.rsplit(':').next().unwrap_or("").chars().take(12).collect()
}

/// "2026-12-07T04:48:00Z" -> "2026-12-07 04:48 UTC".
pub fn short_time(timestamp: &str) -> String {
    match timestamp.split_once('T') {
        Some((date, time)) => format!("{date} {} UTC", time.get(..5).unwrap_or(time)),
        None => timestamp.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const HOST: &str = r#"{"apiVersion":"org.containers.bootc/v1","kind":"BootcHost",
      "spec":{"bootOrder":"default","image":{"image":"ghcr.io/wes-tamagi/tamagi:latest","transport":"registry"}},
      "status":{
        "staged":{"image":{"image":{"image":"ghcr.io/wes-tamagi/tamagi:latest","transport":"registry"},"version":"1.7.6","timestamp":"2026-12-08T05:00:00Z","imageDigest":"sha256:aaaabbbbccccdddd"},"downloadOnly":false,"pinned":false},
        "booted":{"image":{"image":{"image":"ghcr.io/wes-tamagi/tamagi:latest","transport":"registry"},"version":"1.7.5","timestamp":"2026-12-07T04:48:00Z","imageDigest":"sha256:b9eb34c8150a50e9"},"pinned":false},
        "rollback":null,"rollbackQueued":false,"type":"bootcHost"}}"#;

    #[test]
    fn reads_the_deployments() {
        let d = parse_bootc(HOST).unwrap();
        assert_eq!(d.tracking, "ghcr.io/wes-tamagi/tamagi:latest");
        let booted = d.booted.unwrap();
        assert_eq!(booted.version, "1.7.5");
        assert_eq!(short_digest(&booted.digest), "b9eb34c8150a");
        assert_eq!(short_time(&booted.timestamp), "2026-12-07 04:48 UTC");
        assert_eq!(d.staged.unwrap().version, "1.7.6");
        assert!(d.rollback.is_none());
    }

    #[test]
    fn no_booted_deployment_is_not_an_error() {
        // Inside a container bootc reports no deployment at all.
        let d = parse_bootc(r#"{"kind":"BootcHost","spec":{"image":null},"status":{"booted":null,"staged":null,"rollback":null}}"#).unwrap();
        assert_eq!(d, Deployments::default());
    }

    #[test]
    fn rejects_what_is_not_bootc() {
        assert!(parse_bootc("{\"kind\":\"Pod\"}").is_err());
        assert!(parse_bootc("not json").is_err());
        assert!(parse_bootc("").is_err());
    }

    #[test]
    fn reads_os_release() {
        let os = parse_os_release("NAME=\"Tamagi-DxAI\"\nVERSION=\"1.7.5 (Kazunobu M)\"\nVERSION_ID=45\nIMAGE_VERSION='1.7.5.20261207'\nVARIANT=\"Tamagi-DxAI\"\nVERSION_CODENAME=\"Kazunobu M\"\n# comment\nBROKEN\n");
        assert_eq!(os, OsRelease { name: "Tamagi-DxAI".into(), version: "1.7.5 (Kazunobu M)".into(), variant: "Tamagi-DxAI".into(), codename: "Kazunobu M".into(), build: "1.7.5.20261207".into() });
        let plain = parse_os_release("NAME=Fedora\nVERSION_ID=45\n");
        assert_eq!(plain.version, "45");
        assert_eq!(plain.variant, "");
    }
}
