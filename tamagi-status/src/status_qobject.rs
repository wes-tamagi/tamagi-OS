//! `SystemStatus`, the QML side of `status`: `state` (JSON) with what the
//! window shows, `refresh()` to read it again, `t()` for the translations.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(QString, state)]
        /// TAMAGI_STATUS_SHOT: save the window there once shown, then quit
        /// (tests, no display needed).
        #[qproperty(QString, shot_path)]
        type SystemStatus = super::StatusRust;

        /// Reads os-release and the bootc deployments again.
        #[qinvokable]
        fn refresh(self: Pin<&mut SystemStatus>);

        /// The translation of an English text.
        #[qinvokable]
        fn t(self: &SystemStatus, text: &QString) -> QString;
    }

    impl cxx_qt::Initialize for SystemStatus {}
}

use crate::i18n::tr;
use crate::jsonw::Json;
use crate::status::{parse_bootc, parse_os_release, short_digest, short_time, Deployment};
use core::pin::Pin;
use cxx_qt_lib::QString;
use std::time::SystemTime;

#[derive(Default)]
pub struct StatusRust {
    state: QString,
    shot_path: QString,
}

impl cxx_qt::Initialize for qobject::SystemStatus {
    fn initialize(mut self: Pin<&mut Self>) {
        if let Ok(path) = std::env::var("TAMAGI_STATUS_SHOT") {
            self.as_mut().set_shot_path(QString::from(&path));
        }
        self.refresh();
    }
}

impl qobject::SystemStatus {
    pub fn refresh(self: Pin<&mut Self>) {
        self.set_state(QString::from(&collect()));
    }

    pub fn t(&self, text: &QString) -> QString {
        QString::from(&tr(&text.to_string()))
    }
}

/// Inside a Flatpak the host's files are under /run/host (host-os:ro).
fn in_flatpak() -> bool {
    std::env::var_os("FLATPAK_ID").is_some()
}

fn os_release_text() -> String {
    if let Some(path) = std::env::var_os("TAMAGI_STATUS_OS_RELEASE") {
        return std::fs::read_to_string(path).unwrap_or_default();
    }
    let paths: &[&str] = if in_flatpak() { &["/run/host/os-release", "/run/host/etc/os-release"] } else { &["/etc/os-release", "/usr/lib/os-release"] };
    paths.iter().find_map(|p| std::fs::read_to_string(p).ok()).unwrap_or_default()
}

/// The status copy tamagi-update publishes (readable without root), and
/// when it was written. Inside a Flatpak it is read through flatpak-spawn.
fn bootc_text() -> Option<(String, Option<SystemTime>)> {
    let path = std::env::var("TAMAGI_BOOTC_STATUS").unwrap_or_else(|_| "/run/tamagi/bootc-status.json".into());
    if let Ok(text) = std::fs::read_to_string(&path) {
        let modified = std::fs::metadata(&path).and_then(|m| m.modified()).ok();
        return Some((text, modified));
    }
    if in_flatpak() {
        let out = std::process::Command::new("flatpak-spawn").args(["--host", "cat", &path]).output().ok()?;
        if out.status.success() {
            return Some((String::from_utf8_lossy(&out.stdout).into_owned(), None));
        }
    }
    None
}

fn age(modified: Option<SystemTime>) -> String {
    let Some(secs) = modified.and_then(|m| SystemTime::now().duration_since(m).ok()).map(|d| d.as_secs()) else { return String::new() };
    match secs {
        0..=89 => tr("just now"),
        90..=5399 => format!("{} {}", secs.div_ceil(60), tr("minutes ago")),
        5400..=172_799 => format!("{} {}", secs / 3600, tr("hours ago")),
        _ => format!("{} {}", secs / 86_400, tr("days ago")),
    }
}

fn deployment_json(d: &Deployment) -> Json {
    Json::obj()
        .with("version", if d.version.is_empty() { tr("unknown version") } else { d.version.clone() })
        .with("image", d.image.as_str())
        .with("time", short_time(&d.timestamp))
        .with("digest", short_digest(&d.digest))
        .with("downloadOnly", d.download_only)
}

/// Everything the window shows, as JSON.
pub fn collect() -> String {
    let os = parse_os_release(&os_release_text());
    let mut state = Json::obj().with("osName", os.name).with("osVersion", os.version).with("osVariant", os.variant).with("osBuild", os.build);
    match bootc_text() {
        None => {
            state = state.with("error", tr("The system has not published its update status yet: it is written at every boot and after every update."));
        }
        Some((text, modified)) => match parse_bootc(&text) {
            Err(e) => state = state.with("error", format!("{}: {e}", tr("Could not read the update status"))),
            Ok(d) => {
                let opt = |dep: &Option<Deployment>| dep.as_ref().map(deployment_json).unwrap_or(Json::Null);
                state = state
                    .with("tracking", d.tracking)
                    .with("booted", opt(&d.booted))
                    .with("staged", opt(&d.staged))
                    .with("rollback", opt(&d.rollback))
                    .with("checked", age(modified))
                    .with("error", Json::Null);
            }
        },
    }
    state.to_text()
}

#[cfg(test)]
mod tests {
    #[test]
    fn missing_status_is_explained_not_fatal() {
        std::env::set_var("TAMAGI_BOOTC_STATUS", "/nonexistent/bootc-status.json");
        std::env::set_var("TAMAGI_STATUS_OS_RELEASE", "/nonexistent/os-release");
        let state = super::collect();
        assert!(state.contains("\"error\":\"The system has not published"));
        assert!(state.contains("\"osName\":\"\""));
    }
}
