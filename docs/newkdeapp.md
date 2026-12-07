# newkdeapp.md — Implementation brief: "Tamagi Status" (Rust + Qt + Kirigami)

> **Status (1.7.6):** implemented in [`tamagi-status/`](../tamagi-status/) with
> Cargo only (the CMake/corrosion path of this brief was not needed: the image
> builds it next to tamagi-welcome), shipped in the image as
> `tamagi-status-window` and as a Flatpak manifest (`tamagi-status/flatpak/`).


**Executor:** another agent/session (not the author of this brief).
**Owner:** Wes — final word on scope, packaging and any commit.
**Before starting:** read `AGENTS.md` and `docs/validation.md` in this repository.
Do not commit, push or publish anything without the owner's explicit approval.

---

## 1. Goal

Build **Tamagi Status** (`org.tamagi.Status`): a small, **read-only** KDE
application that shows the state of the atomic system in one Kirigami window:

- who the system is (name, version, edition — from `/etc/os-release`);
- the `bootc` deployments: booted image/version, staged update (if any),
  rollback availability;
- a **Refresh** action and a friendly placeholder when data is unavailable.

Why this app: Tamagi's differentiator is the atomic bootc base + local AI.
No KDE distro ships a native Kirigami window into the bootc deployment state;
Discover cannot show it (its rpm-ostree/PackageKit backends are intentionally
absent from Tamagi). This is a small, honest showcase of the atomic model.

**v1 is read-only.** The app must never run `bootc upgrade`, `bootc rollback`,
`tamagi update` or any mutating command. Only `bootc status` (JSON) and file reads.

## 2. Verified facts (checked on 2026-12-07, image `localhost/tamagi:latest`)

- The image ships the QML runtime: `kf6-kirigami 6.32`,
  `kf6-qqc2-desktop-style 6.32`, `qt6-qtdeclarative 6.11.2`. A binary built
  against Qt 6.11 / KF 6.32 can run inside the image without extra packages.
- `bootc status --format json` is the JSON output (confirm with
  `bootc status --help`; older bootc also accepts `--json`). Inspect the real
  JSON before writing the parser; do not guess field names.
- `rust/Cargo.toml` is a workspace with **explicit members**
  (`agent-jail`, `tamagi`, `tamagi-launcher`, `tamagi-layer`). The image build
  stages compile that workspace **without Qt6 development packages**.
- `welcome/` is the precedent for a standalone top-level Rust crate.

## 3. Location and hard boundaries

- Create the crate at **`tamagi-status/`** (repository root, sibling of
  `welcome/`), with its own `Cargo.toml`. **Do not** add it to the `rust/`
  workspace: the image build would fail (no Qt6-devel there).
- **Do not modify** `Containerfile`, `build_files/`, `system_files/`,
  `dev/Containerfile`, `Justfile` or `tests/` in this task. Image integration
  and packaging are a later owner decision (§8).
- **Never install packages on the host** (atomic system; AGENTS.md invariant).
  Build inside a throwaway Fedora 45 container or distrobox, e.g.:
  `podman run --rm -it -v .:/src:Z -w /src quay.io/fedora/fedora:45 bash`
  then `dnf5 install` the tutorial's Fedora list:
  `rust cargo cmake extra-cmake-modules kf6-kirigami-devel kf6-qqc2-desktop-style qt6-qtdeclarative-devel qt6-qtwayland-devel flatpak-builder appstream-compose`.
- All code, comments and docs in **English** (owner decision 2026-12-03).
- Follow the official KDE route: **Rust + QML via cxx-qt**. Do not invent APIs
  or build systems; where this brief and the upstream docs disagree, the docs
  win — and report the discrepancy.

## 4. References (read before writing code)

1. KDE — Rust with Kirigami (index):
   https://develop.kde.org/docs/getting-started/rust/
2. KDE — A full Rust + Kirigami application (follow this project structure):
   https://develop.kde.org/docs/getting-started/rust/rust-app/
3. Working skeleton from that tutorial (copy and adapt, do not reinvent):
   https://invent.kde.org/documentation/develop-kde-org/-/raw/master/content/docs/getting-started/rust/rust-app/simplemdviewer/Cargo.toml
   (same directory: `build.rs`, `CMakeLists.txt`, `src/main.rs`, `src/qml/Main.qml`)
4. KDE — Publishing your Rust app as a Flatpak (later packaging, §8):
   https://develop.kde.org/docs/getting-started/rust/rust-flatpak/
5. cxx-qt book (getting started, QObject/QML bridge):
   https://kdab.github.io/cxx-qt/book/getting-started/index.html
6. Qt — Rust GUI bridges overview:
   https://www.qt.io/development/qt-framework/qt-bridges/rust-gui
7. KDE Human Interface Guidelines + Kirigami tutorial:
   https://develop.kde.org/hig/ and https://develop.kde.org/docs/getting-started/kirigami/

## 5. MVP scope

Project layout (as in the tutorial): `CMakeLists.txt`, `Cargo.toml`,
`build.rs`, `org.tamagi.Status.desktop`, `org.tamagi.Status.metainfo.xml`,
`org.tamagi.Status.svg`, `src/main.rs`, `src/status.rs`, `src/qml/Main.qml`.

1. **Bridge** — `build.rs` with `cxx-qt-build`, QML module URI
   `org.tamagi.Status`; `main.rs` with `QGuiApplication` +
   `QQmlApplicationEngine` loading
   `qrc:/qt/qml/org/tamagi/Status/src/qml/Main.qml` (resource prefix +
   import URI + QML dir + file, exactly as the tutorial explains).
2. **Rust logic** — a `#[derive(QObject)]` `SystemStatus` exposed to QML:
   - properties: `osName`, `osVersion`, `osVariant`, `bootedImage`,
     `bootedVersion`, `stagedVersion` (empty when none), `rollbackAvailable`
     (bool), `error` (empty when healthy); a `Q_INVOKABLE refresh()`.
   - `/etc/os-release`: parse the file directly in Rust (no shell).
   - bootc: run `bootc status --format json` with `std::process::Command`,
     parse with `serde_json`; tolerate missing/null fields (no staged update,
     no rollback). If `bootc` is absent or fails, set `error` to a short
     English message — the window must still open and show os-release data.
   - No threads, no timers, no D-Bus in v1; refresh is manual.
3. **QML UI** — `Kirigami.ApplicationWindow` with one
   `Kirigami.ScrollablePage`:
   - a toolbar `Kirigami.Action` for Refresh (icon `view-refresh`);
   - two labelled sections ("System", "Deployments") built from plain
     `Kirigami.Heading`/`QQC2.Label` in a `ColumnLayout` (Kirigami Addons
     FormCard is optional, not required);
   - `Kirigami.PlaceholderMessage` when `error` is set;
   - use `Kirigami.Theme` colors only — no hardcoded palette, so the Tamagi
     colour schemes (including the new yellow/black/salmon one) apply for free;
   - `QT_QUICK_CONTROLS_STYLE=org.kde.desktop` (qqc2-desktop-style) as in the
     tutorial.
4. **Metadata** — desktop file (freedesktop spec, `Categories=System;`),
   AppStream metainfo, and an **original** simple SVG icon: the Tamagi crest is
   a ring with three drop-shaped jewels (see `build_files/make-wallpapers.py`,
   `crest()`, for the geometry idea). Draw your own SVG; no third-party assets.
5. **Tests** — `cargo test` unit tests for both parsers using fixture strings:
   valid bootc JSON (with and without staged/rollback), malformed JSON, missing
   bootc, os-release with/without `VARIANT_ID`. Follow the repo's Rust testing
   style (see `rust/tamagi-launcher/` for a small example).
6. **CMake install** — ECM (`ecm_find_qml_module`, `ECMUninstallTarget`) +
   corrosion-rs wrapping Cargo, installing binary + desktop + metainfo + icon,
   exactly as the tutorial's `CMakeLists.txt`.

## 6. Build and verification (run inside the container, report exact output)

```bash
cargo test                                  # parser unit tests
cargo build --target-dir build/             # pure Cargo path
cmake -B build --install-prefix ~/.local    # CMake path (ECM + corrosion)
cmake --build build/
QT_QPA_PLATFORM=offscreen ./build/tamagi-status   # smoke: must not crash
```

Best-effort real-data check (no display needed): run the built binary inside
`localhost/tamagi:latest` with `QT_QPA_PLATFORM=offscreen` and confirm it reads
the real `bootc status` (bootc exists in the image; systemd does not run under
podman, so `bootc status` may report no booted deployment — that is a valid
parser test case, not a bug). A real GUI session check (`just vm` or hardware)
is optional; if not run, say so.

## 7. Definition of done

- `cargo test` green; both build paths (Cargo and CMake) produce a binary;
  the offscreen smoke run exits cleanly; metadata files validate
  (`desktop-file-validate`, `appstreamcli validate` if available).
- No host packages installed; no image/build files touched; no commits made.
- A short report: files created, checks run with exact pass/fail/not-run
  (format per `docs/validation.md`), blockers found, and the open questions
  below answered or deferred.
- If something blocks you (e.g. cxx-qt vs Qt 6.11 incompatibility), **write the
  blocker down and move to the next item** — do not hack around it or invent
  undocumented workarounds (owner rule).

## 8. Explicitly out of scope (owner decisions for later)

- Packaging: Flatpak (`org.tamagi.Status`, KDE runtime 6.x, per the rust-flatpak
  tutorial) vs RPM vs systemd-sysext layer; Flathub submission.
- Image integration, `just` recipes, `tests/image.sh` checks, launcher/KRunner
  entry, autostart.
- Localization: v1 strings are English; shipping in the image requires the
  repo's i18n process (`system_files/usr/share/tamagi/i18n/{pt,es,fr}.tsv`).
- Any write operation (update/rollback buttons), notifications, tray icon.
