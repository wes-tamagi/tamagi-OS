# newpropos.md — Tamagi OS: Plasma improvements & positioning proposals

> **Status (1.7.6):** owner decisions and what shipped are in
> [`tamagi-radical-architecture-rfc.md` §5c](./tamagi-radical-architecture-rfc.md).
> Approved and built: the Tamagi theme, gocryptfs, Konsole (foot kept for the
> popups), Plasma System Monitor, Tamagi Status and the Local AI panel widget.
> KDE Partition Manager was evaluated and not adopted. Ipê stays the default theme.


Architecture review of 2026-12-07 (branch `feat/o7-apu-moe`, base: 1.7.5 merged,
Plasma desktop). Author: Qwen Code. Every "Proposed" item is an **owner gate**
(AGENTS.md): nothing user-visible ships without Wes's approval.
Companion brief: [`newkdeapp.md`](./newkdeapp.md) (executor-ready app prompt).

---

## 1. Implemented this session (uncommitted; validation in progress)

### 1.1 "Tamagi" theme — yellow / black / salmon (brand identity)
- New `system_files/usr/share/tamagi/themes/tamagi.conf`, following the existing
  pipeline exactly: `make-plasma-themes.py` generates `TamagiTamagi.colors`
  from the Breeze template at build time; `tamagi-theme` picks it up with zero
  script changes (dynamic `*.conf` discovery).
- Palette: warm black `#141210` background, brand yellow `#F2C14E` accent
  (the seed already documented in `docs/estilo-m3.md`), salmon details
  `#FA8F7D` / `#E06C5F`, warm off-white text `#F0E9D8`. Selection = yellow
  with **dark** text (WCAG contrast computed by the generator, as the M3 guide
  requires: never white on yellow).
- Wallpaper: `tamagi-mon` (crest ring + three jewels, TAMAGI wordmark) added to
  the lean render list — 10 PNGs at 2560px total (was 9). Registered in
  `40-desktop.sh`, `make-wallpapers.py`, `tests/image.sh` (6 themes / 10
  wallpapers), `actions.toml` keywords, `README.md`.
- **Default stays Ipê.** Making Tamagi the default is a separate owner decision.
- Apply with `tamagi theme set tamagi` (or System Settings › Colours).

### 1.2 KVault actually works now (bug fix)
- `plasma-vault` was in the image **without any backend binary**
  (gocryptfs/cryfs/encfs absent from the whole repo) — it could not create
  vaults. Added `gocryptfs` (2.6.1, official Fedora 45, verified via
  `dnf5 repoquery`) to `build_files/packages.txt` + a new `tests/image.sh`
  check ("gocryptfs wherever plasma-vault is"). DxAI only; SKL unchanged.

### 1.3 Validation status (honest, per docs/validation.md)
- `just lint`: **Passed** — 1004 strings + actions.toml, 0 problem(s).
- Local generation check: **Passed** — real Breeze templates extracted from
  `localhost/tamagi:latest`; 6 schemes generated; `TamagiTamagi.colors`
  asserts (Window bg 20,18,16; Selection 242,193,78 with dark text) and
  `tamagi-mon.png` 2560×1440 with wordmark all OK.
- Full chain re-run on the release branch (including the Konsole swap below)
  before the 4th PR merges; exact results recorded in RETURN.md /
  AGENT-HANDOFF.md. Image-level validation pending at the time of writing.

## 2. Discover verdict: KEEP (already correctly slimmed)

- Current state: `plasma-discover` + `plasma-discover-flatpak` only;
  rpm-ostree/PackageKit backends and the notifier are removed and asserted
  absent (`10-packages.sh`, owner decision 2026-12-06). SKL ships no store.
- Measured cost in the image: 2.4 MB + 0.8 MB ≈ **3.2 MB** (Qt/KF libraries are
  already present for Plasma itself).
- It is the only GUI to browse/install/update Flathub apps, and it **cannot
  touch the atomic base** (no rpm-ostree backend). System updates belong to
  `tamagi-update` / `tamagi-system-update.timer`, which already stages
  updates and notifies ("System update ready").
- Removing it would save ~3 MB and lose the familiar app-store face.
  **Verdict: keep as is.** Do not re-add a notifier — the update notification
  already exists; a second one would be redundant.

## 3. Plasma optimization verdict: consolidate, don't cut further

The shell is already minimal (RFC §3.5): no PackageKit/rpm-ostree backends, no
Discover notifier, no KSplash, minimal Plymouth (bgrt), no compilers /
guestfs / btop, lean wallpapers; SKL leaner still. Further removals risk
function more than they save RAM. The real optimization is **toolkit
consolidation** (one tool per job, KDE-native), which also serves the 1.7.5
RAM goal:

| Job | Today (non-KDE) | KDE-native proposal |
|---|---|---|
| Terminal | Ptyxis (GTK4/libadwaita) + foot | Konsole (§4.1) |
| System monitor | Mission Center (GTK4/Rust Flatpak, 35 MB, optional) | plasma-systemmonitor (§4.2) |
| Disk manager | gnome-disk-utility (GTK) | partitionmanager — evaluate only (§4.3) |

Note: `gtk4`/`libadwaita` cannot leave the base yet
(`xdg-desktop-portal-gtk`, `gnome-disk-utility` still need them); the 1.7.5
plan gates that removal. KVault (`plasma-vault`) is already in the image and
now functional (§1.2).

## 4. KDE-first proposals (owner gates — user-visible changes)

### 4.1 Konsole as the system terminal (replaces Ptyxis; foot stays) — APPROVED 2026-12-07
Owner direction 2026-12-07: non-KDE apps in the ISO should give way to KDE
equivalents. Today Ptyxis is the default (`Super+Enter`) and foot runs the
floating popups; Konsole is explicitly removed and asserted absent (RFC §3.5).
This reverses a recorded decision, so it needs explicit approval + criteria.

Scope if approved (~10 files + full validation chain):
- `packages.txt` / `packages-skl.txt`: +konsole, −ptyxis, −foot;
  `10-packages.sh`: drop the konsole removal/assertion.
- `40-desktop.sh`: `xdg-terminals.list`, Kickoff favorites and panel
  launchers → `org.kde.konsole`; remove Ptyxis dconf/gsettings defaults.
- `/usr/libexec/tamagi/term` + popup helpers: Konsole with a dedicated
  floating profile (replaces foot's instant-popup role).
- `tamagi-theme`: `apply_ptyxis`/`apply_foot` → Konsole profile +
  `.colorscheme` sync (OpenCode/Neovim sync unchanged).
- `tests/image.sh`, `tests/desktop.sh`: invert Konsole/foot assertions;
  i18n strings mentioning Ptyxis/foot.

Trade-offs (honest): lose Ptyxis container-awareness (podman/distrobox tabs) —
Tamagi's `dev-tool`/distrobox wrappers already cover the dev flow; Konsole
startup is slightly heavier than foot but reuses Qt libs Plasma already loads.
Criteria to agree: Konsole-only vs Konsole+foot fallback; SKL too?; default
profile = single tab, no session restore, JetBrains Mono, theme-synced.

### 4.2 plasma-systemmonitor in base; Mission Center leaves the catalog
KDE-first curation (owner's standing preference). `plasma-systemmonitor` is
small and reuses `libksysguard` (already in the image via plasma-workspace);
Mission Center is a 35 MB GTK4 Flatpak, off by default. Swap: add the package,
replace the `flatpaks.list`/`basics.list` lines, retarget the
`Meta+Shift+M` shortcut (`open-or-install io.missioncenter.MissionCenter`
→ `org.kde.plasma-systemmonitor`), update tests/i18n. Net: image +~2 MB,
catalog −35 MB, one less GTK app.

### 4.3 partitionmanager vs gnome-disk-utility (evaluate only)
gnome-disks is asserted in tests and used for formatting; KDE's
`partitionmanager` is the native equivalent. Worth it only if the owner wants
full toolkit consolidation; otherwise keep gnome-disks (works, small).

## 5. Two novidades (new differentiators)

### 5.1 Tamagi Status — Rust + Qt + Kirigami (brief ready: newkdeapp.md)
A read-only Kirigami window into the atomic system: os-release identity +
bootc deployments (booted / staged / rollback) + Refresh. **No KDE distro
ships this**, and Discover cannot show it (its backends are intentionally
absent). Official KDE route: **cxx-qt** (develop.kde.org Rust tutorial).
Standalone crate `tamagi-status/` outside the `rust/` workspace (the image
build stages have no Qt6-devel); the QML runtime is already in the image
(Kirigami 6.32, qqc2-desktop-style, Qt 6.11.2). Packaging (Flatpak
`org.tamagi.Status` vs RPM vs sysext layer) is a later owner decision.

### 5.2 AI plasmoid — local AI in the Plasma panel
No plasmoid exists in `system_files` today. A small QML widget (Plasma
executable data engine polling a read-only helper): llama-server state
(running / model loaded), autopilot on/off with a toggle
(`tamagi perf autopilot`), active AI profile. Click opens the
`tamagi ai ask` popup. This is the Plasma-native successor of the pending
libcosmic applet idea (AGENT-HANDOFF §2.1) and would be the only panel widget
in any KDE distro showing local-AI state. Cheap: pure QML + existing CLI, no
new daemon, read-only by default. Owner gate: new user-visible subsystem.

## 6. Relevance: how Tamagi stands out among KDE Plasma distros

The field is crowded (Kinoite, Aurora, Kalpa, Fedora KDE, BigLinux, Manjaro
KDE…). Tamagi should not compete on "more apps" or "more theming". Its
defensible position is an intersection nobody else ships as a coherent product:

1. **Atomic + curated minimal Plasma.** bootc/composefs base with a
   deliberately small shell and a size budget ("the image gets smaller, not
   bigger"). Kinoite is atomic but full-fat; Aurora is atomic but
   gaming-maximalist; Kalpa is experimental. Tamagi = atomic + lean +
   *measured* (445 image checks, VM ISO install/upgrade/rollback tests).
2. **Local-first AI as an OS feature, not an app.** llama.cpp Vulkan stack,
   multi-provider router, offline recovery (`tamagi ai heal`), scheduler
   autopilot, NPU detection, read-only MCP diagnostics. No other KDE distro
   integrates local AI into the system layer (update/rollback/perf). The two
   novidades (§5) make this visible in the Plasma UI.
3. **One-command system ownership.** `tamagi` CLI + sysext layers + curated
   catalog + Rust installer + the SKL school edition — a product, not a remix.
   SKL (Chromebook classroom, passwordless student, locked panel) is a real
   niche nobody else serves.
4. **Brand identity.** The Tamagi theme (yellow/black/salmon), crest
   wallpapers and the M3 guide give a recognizable face; most KDE distros
   ship stock Breeze.

Solo-maintainer sustainability: every proposal reuses existing pipelines
(theme generator, catalog, CLI, tests). The only new subsystems are the two
small UI pieces (§5), both read-only and fail-safe.

## 7. Open owner decisions (gates)

1. Commit §1 on a feature branch (current: `feat/o7-apu-moe`; a dedicated
   `feat/plasma-identity` branch may be cleaner) — after the chain is green.
2. Make Tamagi the default theme, or keep Ipê as default?
3. Approve the Konsole swap (§4.1) and its acceptance criteria.
4. Approve plasma-systemmonitor (§4.2); commission the partitionmanager
   evaluation (§4.3)?
5. Green-light the two novidades (§5): assign the `newkdeapp.md` executor;
   commission the plasmoid brief.
6. Packaging path for Tamagi Status (Flatpak / RPM / layer).
