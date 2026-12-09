# RETURN.md — Tamagi OS 1.7.6 ("Kazunobu M") Project State

Last updated: 2026-12-08. `main` == `origin/main` at `ad336a4` (**1.7.6, KDE Plasma first**, PR #8). Maintenance fixes for 1.7.6 users live on branch `fix/1.7.6-maintenance` (uncommitted until the owner agrees); **1.7.7 is not released yet** — its task queue is [below](#177-task-queue-small-tasks-for-other-agents).

> **Read first:** [`AGENTS.md`](./AGENTS.md) (rules), [`docs/validation.md`](./docs/validation.md) (checks), [`AGENT-HANDOFF.md`](./AGENT-HANDOFF.md) (older handoff, stale after 1.7.5 — see task D1), [`docs/tamagi-radical-architecture-rfc.md`](./docs/tamagi-radical-architecture-rfc.md) (owner gates, BUG audit).

## What Shipped in `1.7.5` and `1.7.6` (on `main`)

- **1.7.5** (`a455e4c`, `b323562`, PR #4): newest Fedora kernel, installer-only live session, leaner Plasma, five-step installer.
- **KDE-first** (PR #5, `8013cdd`): first-login window and installer on Kirigami with the Ipê look; COSMIC is gone (`tamagi-cosmic-to-plasma` carries keyboard, theme and dock pins over once).
- **Apps** (PR #6, `c49535a`): more opt-in KDE apps from Flathub at first login; GCompris/KGeography/Kalzium/KTurtle for SKL.
- **SKL alias** (PR #7, `10423a5`): the single `skl` image is also pushed as `tamagi-skl` so 1.7.4 school machines keep updating.
- **1.7.6** (`4a4ed2c`, PR #8): Konsole replaces Ptyxis (foot stays for popups), Plasma System Monitor replaces Mission Center, Tamagi Status window, Local AI panel widget, Tamagi theme + gocryptfs for Plasma Vault; `tamagi ai recommend` prefers a MoE preset on AMD APUs (`40f42ee`).

## 1.7.6 Maintenance Fixes (branch `fix/1.7.6-maintenance`, not a new version)

Small fixes that reach every 1.7.6 user with the next image update; the version string stays `1.7.6`. Found on the owner's workstation (Ryzen 7 5700 + Radeon RX 7600, kernel `7.3.8-300.fc45`, Plasma 6.8.4).

| # | Problem | Fix | Files |
|---|---|---|---|
| M1 | Konsole missing from the menu, KRunner and the panel (only Global Shortcuts listed it) after updating from 1.7.5; Ptyxis still listed. Every file of a bootc image has the epoch as mtime, so KSycoca never noticed that apps were added or removed. | Once per image and user, at login, `kbuildsycoca6 --noincremental` (stamp keyed on `composefs.digest=`). | `system_files/usr/libexec/tamagi/plasma-app-index`, `system_files/etc/xdg/autostart/tamagi-app-index.desktop` |
| M2 | The COSMIC → Plasma migration dropped the terminal pin (`com.system76.CosmicTerm` was skipped, `org.gnome.Ptyxis` no longer exists). | Map both to `org.kde.konsole`; users already migrated get Konsole pinned once (second stamp `plasma-migrated-terminal`). | `system_files/usr/libexec/tamagi/cosmic-to-plasma` |
| M3 | foot 1.28 refused `/etc/xdg/foot/foot.ini` and every theme-generated `~/.config/foot/foot.ini` (`[cursor].color` and `[colors]` were removed upstream). | `[colors-dark]` with `cursor=`; tests now run `foot --check-config` on both. | `system_files/etc/xdg/foot/foot.ini`, `system_files/usr/libexec/tamagi/tamagi-theme`, `tests/image.sh` |
| M4 | `tamagi perf set performance/ai/latency` never touched the GPU. | `perf-helper` sets AMD `pp_power_profile_mode` (3D_FULL_SCREEN / COMPUTE / POWER_SAVING / BOOTUP_DEFAULT) and `power1_cap` (max in performance/latency/ai, default otherwise); `61-tamagi-gpu.rules` + `tamagi-gpu-profile.service` re-apply it at boot; `tamagi perf status`/`--json` show it. | `perf-helper`, `tamagi-perf`, `system_files/usr/lib/udev/rules.d/61-tamagi-gpu.rules`, `system_files/usr/lib/systemd/system/tamagi-gpu-profile.service`, `i18n/{pt,es,fr}.tsv` |
| M5 | Fedora 45 only ships `scx_rusty 0.5.4` / `scx_rustland 0.0.3`; on kernel 7.3 their BPF fails to load ("Invalid argument") and `tamagi-scx.service` restarted every 5 s forever in the ai/performance/latency profiles. | `perf-helper` waits for `/sys/kernel/sched_ext/state` = `enabled`, otherwise disables the unit and keeps EEVDF (warning on stderr); the unit gets `StartLimitBurst=3`. Real fix is task P1. | `perf-helper`, `system_files/usr/lib/systemd/system/tamagi-scx.service` |
| M6 | `tamagi-combustion.service` still had a Portuguese `Description=` (repository text is English-only). | Translated (text only; after the M1–M5 build, covered by `just lint` only). | `system_files/usr/lib/systemd/system/tamagi-combustion.service` |

Validation of M1–M5: see the table at the end of the [1.7.7 task queue](#validation-of-the-maintenance-fixes).

## 1.7.7 Task Queue (Small Tasks for Other Agents)

Written for agents with a small context (local models included). Each task is self-contained: read only the files it names, plus [`AGENTS.md`](./AGENTS.md).

**Rules for every task**

1. Branch from `main` (after M1–M5 merge: from the branch that holds them) as `task/<id>-<slug>`, e.g. `task/p2-perf-menu`. Never commit to `main`; commit only when the owner agrees.
2. English in code, comments and docs. Every new string passed to `t "…"` (shell) or shown to users needs a line in `system_files/usr/share/tamagi/i18n/{pt,es,fr}.tsv` (`English<TAB>translation`).
3. `just lint` must end with `lint ok`. Shell edits: also `shellcheck -x -S warning <file>`.
4. Tasks marked **gate** stop at a written proposal or a branch; the owner decides before merge.
5. Do not run `tamagi-theme set …` or `perf-helper` on a real session to test: export `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME` to a temp dir **and** `unset WAYLAND_DISPLAY DISPLAY`, otherwise the live desktop (wallpaper, colours) changes.
6. Report: the diff summary, which checks ran (and which did not), in `RETURN.md` under the task — replace its "Status" line, do not append logs.

### Performance

**P1 — sched_ext schedulers that load on kernel 7.3** (research, **gate**: new third-party source)
- Context: M5. `rpm -q scx_rusty scx_rustland` = `0.5.4-9.fc45` / `0.0.3-9.fc45`; both fail with `Failed to load BPF program: Invalid argument` on `7.3.x`. Upstream is `github.com/sched-ext/scx` (1.x, ships `scx_lavd`, `scx_bpfland`, `scx_rusty`).
- Do: check whether Fedora 45/46 or `updates-testing` has a current `scx-scheds` package (`dnf5 repoquery 'scx*'` in `quay.io/fedora/fedora:45`); if not, write the options (A: drop sched_ext from the profiles; B: build pinned upstream `scx` in a Containerfile stage with checksum, like `bottom`/`starship`). Size each option (MB in the image).
- Output: a section "sched_ext on 7.3" in `docs/tamagi-radical-architecture-rfc.md` §9 (owner gates) with a recommendation. No code.
- Status: open.

**P2 — `tamagi perf pick` menu matches the profiles** (S)
- File: `system_files/usr/libexec/tamagi/tamagi-perf`, function `cmd_pick`.
- Bugs: the menu has no `ai` entry; `latency` says `scx_rusty` but `perf-helper` uses `scx_rustland`; `performance` should say the GPU part too.
- Do: add `ai` ("Local AI: throughput + GPU compute mode"), fix the two descriptions (mention "AMD GPU at full power limit" for performance/latency). Add the new/changed strings to the three `.tsv` files; remove lines of strings no longer used.
- Done when: `just lint` ok; `grep -c scx_rusty` in `cmd_pick` is 1 (performance only).
- Status: **done on `task/p2-perf-menu`** (from `fix/1.7.6-maintenance`, uncommitted) — `ai` entry added, latency says `scx_rustland`, performance/latency mention the AMD GPU power limit; 2 strings replaced + 1 new in `pt/es/fr`. Checks: `just lint` (1073 strings, 0 problems), `grep -c scx_rusty` in `cmd_pick` = 1. Not run: `just build`/`just test` (no test covers the menu text).

**P3 — aligned `tamagi perf status` columns** (S)
- File: same, `cmd_status`. Labels are padded by hand (`"Kernel"                :`), so columns drift and break in pt/es/fr.
- Do: print every line with `printf '%-30s: %s\n' "$(t "Label")" "$value"`; keep the same labels (no i18n change).
- Done when: `TAMAGI_LANG=pt bash system_files/usr/libexec/tamagi/tamagi-perf status` shows all `:` in one column; `tamagi-perf --json` unchanged.
- Status: open.

**P4 — testable GPU tuning (fake sysfs)** (S/M)
- Files: `system_files/usr/libexec/tamagi/perf-helper` (`amdgpu_tune`, `amdgpu_mode_index`), `tamagi-perf` (`gpu_status`), `tests/image.sh` (check after "tamagi-perf: AMD GPU follows the profile").
- Do: read the DRM root from `${TAMAGI_PERF_DRM:-/sys/class/drm}` (same pattern as `TAMAGI_AI_DRM` in commit `40f42ee`). Add an image test that builds a fake `card0/device/{vendor,pp_power_profile_mode,hwmon/hwmon0/power1_cap{,_max,_default}}` tree in `/tmp`, runs the profile logic for `performance` and `balanced`, and asserts the written index and cap. `perf-helper` needs root and calls `tuned-adm`: test only the two functions (source-able split or a `gpu` subcommand honouring the env var).
- Done when: the new check passes in `just test`.
- Status: open.

**P5 — GameMode switches the profile during games** (M, **gate**: behaviour change)
- Context: `gamemode` is installed (DxAI) but has no Tamagi config; `tamagi perf set latency` now also gives the AMD GPU its 3D mode and full power limit.
- Do: propose `system_files/etc/gamemode.ini` with `[custom] start=`/`end=` running `/usr/libexec/tamagi/tamagi-perf set latency` and restoring the previous profile (save it in `$XDG_RUNTIME_DIR/tamagi-perf-before-game`). `pkexec` of `perf-helper` needs no password for wheel users (`50-tamagi-perf.rules`).
- Done when: the branch exists, `just lint` ok, a manual test with `gamemoderun sleep 5` shows the switch and the restore (`tamagi perf status`). Owner approves before merge.
- Status: open.

### Terminals

**T1 — foot: keep, replace with Konsole, or xterm?** (proposal, **gate**)
- Context: M3 fixed foot's config. Owner asked whether a simpler terminal (xterm) should replace foot. foot is used only by `system_files/usr/libexec/tamagi/popup` (floating windows, `--app-id` drives KWin rules) and as fallback in `term`.
- Facts to weigh: xterm is X11-only (runs under XWayland, no Wayland app-id, so the `tamagi-popup` window rules stop matching; bitmap/Xft fonts, no Ipê theme sync); Konsole is already the fallback in `popup` (`--hide-menubar --hide-tabbar`) but starts slower than foot (measure: `hyperfine 'foot -e true' 'konsole -e true'`).
- Do: write the comparison (startup ms, RSS, image MB, what breaks) in `docs/newpropos.md` with a recommendation. Default recommendation unless measurements disagree: **no xterm**; either keep foot (now valid config) or drop it for Konsole.
- Status: open.

**T2 — (only if the owner picks "drop foot" in T1) remove foot** (M)
- Files: `build_files/packages.txt`, `build_files/packages-skl.txt`, `build_files/40-desktop.sh` (`xdg-terminals.list`), `system_files/etc/xdg/foot/`, `system_files/usr/libexec/tamagi/{popup,term,tamagi-theme (apply_foot),tamagi-font}`, `tests/image.sh` (checks that mention foot: `grep -n foot tests/image.sh`).
- Done when: `just lint`, `just build`, `just test` green; `rpm -q foot` fails in the image.
- Status: blocked on T1.

### Plasma

**K1 — Kickoff favourites of users who came from COSMIC** (investigation, M)
- Context: on the owner's machine the Kickoff favourites in `~/.local/share/kactivitymanagerd/resources/database` (table `ResourceLink`, agent `org.kde.plasma.favorites.applications`) are Plasma's stock list (kontact, kwrite, discover — not installed) instead of Tamagi's `MENU_FAVORITES` (`build_files/40-desktop.sh` lines ~386 and ~449–468), and the applet config still names `org.gnome.Ptyxis.desktop`.
- Do: find why (layout script vs. KAStats port order), then propose a once-per-user fix-up in `cosmic-to-plasma` (it already has a second-stamp pattern, see M2). Read the DB with `python3 -c 'import sqlite3…'` in read-only mode (`?mode=ro`); never write it while `kactivitymanagerd` runs.
- Status: open.

**K2 — M1 on a real upgrade** (validation, S)
- Do: after M1 merges, run `just test-upgrade` and add a step to `tests/vm_upgrade.py` asserting `~/.local/state/tamagi/app-index-image` changes after the staged update reboots (log in the test user once).
- Status: open.

### Docs and release

**D1 — refresh `AGENT-HANDOFF.md`** (S): its header still says active branch `feat/v1.7.5` and lists v1.7.4 work. Replace §1–§4 with a short 1.7.6 baseline (copy the "What Shipped in 1.7.5 and 1.7.6" list above) and point to this queue. Status: open.

**D2 — 2.0 desktop target after KDE-first** (S, product agent, **gate**): rewrite the *Desktop Target* row of "Release Scenarios for Edition 2.0" below for Plasma (6.x on Fedora 46/47) and drop the `libcosmic` applet items; owner decides. Status: open.

**R1 — version bump to 1.7.7** (S, **gate**: only when the owner says "release"): `grep -rn '1\.7\.6' Containerfile tests/image.sh README.md` and change each to `1.7.7` (codename stays `Kazunobu M`); comments that name 1.7.6 as history (e.g. in `cosmic-to-plasma`) stay. Done when `just build && just test` are green on the bumped image. Status: waiting for the owner.

### Validation of the Maintenance Fixes

| Check | Result |
|---|---|
| `just lint` (ShellCheck + AST + i18n) | **Passed** — `1072 strings + actions.toml, 0 problem(s)`, `lint ok` |
| `foot --check-config` on `/etc/xdg/foot/foot.ini` and on `tamagi-theme`-generated configs (ipe, nord) | **Passed** (foot 1.28.0) |
| `cosmic-to-plasma` in a temp `HOME`: fresh migration (CosmicTerm → Konsole) and already-migrated fix-up (Ptyxis → Konsole), idempotent | **Passed** |
| GPU tuning on hardware (RX 7600, `perf-helper performance`) | **Passed** — `3D_FULL_SCREEN · 145 W / 145 W` (was `BOOTUP_DEFAULT · 135 W`) |
| scx fallback on hardware | **Passed** — warning printed, `tamagi-scx` inactive + disabled, no restart loop |
| `kbuildsycoca6 --noincremental` on the owner's session (M1 by hand) | **Passed** — Konsole indexed, Ptyxis gone |
| `just build` + `just test` (`localhost/tamagi:latest`, M1–M5 + the 4 new/extended checks) | **Passed** — `Result: 457 ok, 0 failure(s)` (log `output/validation-1.7.6-maint.log`; the `dracut-install … /root` error line is pre-existing, also in the 1.7.4 logs) |
| `just build-skl` + `just test-skl` (owner, local) | **Passed** — `Result: 424 ok, 0 failure(s)` |
| CI on PR #10 (`build.yml`, run `48253976002`: tamagi, tamagi-nvidia, skl) | **Passed** — all three jobs green |
| `just build-iso` (owner, after PR #10 merge) | **Passed** — `output/imagens_iso/tamagi_nova.iso`, `7,016,382,464 bytes`, SHA-256 `6136af433726f7082d6ad915514e81dc69eae250e3f2b0ddfa6de09baa5c299b` |
| `just test-iso` (owner) | **Passed** — `RESULT: ok`; VM install booted `Tamagi-DxAI 1.7.6` to the login screen (`vm-greeter.png`), 0 `FAILED:` in the boot report, 0 `dracut Warning`/`deprecated` in `vm-install.log` |
| `just test-upgrade` (owner) | **Passed** — `RESULT: ok`: the automatic update stages the new image, the reboot switches atomically and a bad image rolls back on its own |

## What Shipped in `1.7.4` (branch `feat/v1.7.4`, committed `542daaf..40ca14b`)

- **Multi-Provider AI Router:** `~/.config/tamagi/ai.toml` + `tamagi ai profile` (`local`, `glm`, `deepseek`, `qwen`, `mistral`, `kimi`, `minimax`, `set-custom`), OpenCode `{env:...}` key sync, `agent-local` Bearer support, `egress-guard` 2026 domain allowlisting.
- **Read-Only System Diagnostics MCP:** `mcp-tamagi-os` with 7 strictly read-only tools (boot errors with secret redaction, deployments, AI profile, doctor, composefs, why, layers).
- **Offline AI Recovery Assistant (`tamagi ai heal`):** Landlock-confined read-only diagnostics → local llama.cpp model (127.0.0.1 only) → allowlisted recovery plan (`rollback`, `update`, `doctor-fix`, `unquarantine`, `layer-remove`), each action confirmed by the user; `--plan` and `--self-test` modes.
- **AI Scheduler Autopilot + NPU Detection:** `tamagi perf autopilot on|off|status` switches to the `ai` profile (`throughput-performance` + `scx_rustland`) while local inference runs and restores the previous profile when idle; `tamagi-perf` reports NPUs via the kernel DRM accel subsystem (`amdxdna`/`ivpu`/`qaic`).
- **Security:** LUKS2 `aes-xts-plain64` with 512-bit key, `fbcon=nodefer console=tty0` boot prompt, PQC hybrid SSH (`mlkem768x25519-sha256` first, `sntrup761` fallback).
- **Kernel decision (2026-12-03):** keep the official Fedora stock kernel (`KERNEL_FLAVOR=main`); verified `CONFIG_SCHED_CLASS_EXT=y`, `CONFIG_DRM_ACCEL=y` (NPU modules), `HSA_AMD=y`+SVM, `PREEMPT_LAZY`/`DYNAMIC` in `7.3.6-300.fc45`. AI gains are userspace (autopilot, NPU detection, Vulkan llama.cpp).
- **3 new crest wallpapers** (`yu` 勇, `chi` 智, `meiyo` 名誉; 13 art total), **development container** (`dev/Containerfile` + `just dev-build/dev/dev-test/dev-wallpapers`), **English-only repository text** completed (969 i18n strings, 0 problems), `chromium` catalog line restored, version bumped to `1.7.4`.
- **`bootc` / `updates-testing`:** Fedora 45 stable `updates` = 1.17.1, `updates-testing` = 1.17.5 → `build_files/05-latest.sh` unchanged (stable below required 1.17.5).

## What Shipped in `1.7.3` (Since `1.7.2`)

- **Official Fedora Kernel + RPM Fusion Free `v4l2loopback` (`fe1c257`):** Switched from Universal Blue `akmods:ogc-45` to the official Fedora stock kernel (`KERNEL_FLAVOR=main`) + `akmod-v4l2loopback` built from RPM Fusion Free, and removed Universal Blue residues (`/usr/share/tamagi/image-info.json`).
- **Unified CLI in `/usr/libexec/tamagi` (`f5bb504`):** Moved 33 internal `tamagi-*` scripts plus `tamagi-doctor` and `tamagi-why` out of `/usr/bin/`, keeping a clean public surface (`tamagi`, `tamagi-layer`, `skl`), unified `tamagi ai antigravity`, and enabled single-Tab bash completion (`show-all-if-ambiguous`).
- **Static Rust `pop-launcher` Plugin (`f5bb504`):** Replaced the 944-line resident Python/GTK4 `tamagi-menu` daemon with `rust/tamagi/src/launcher_bin.rs` (`/usr/lib/pop-launcher/plugins/tamagi/plugin.ron`), preserving the COSMIC panel and `cosmic-ext-classic-menu` Start button.
- **SKL Chromebook Passwordless Login & UX (`f5bb504`):** Fixed `student` passwordless login after reboot (`passwd -d`, `nopasswdlogin` + PAM, Chromium `--password-store=basic`, `restorecon`, skip firstrun/boot-report), added Google Classroom & Drive WebApps, bookmark bar, and `--start-maximized`.
- **Developer Docs (`413b23f`):** Added [`fordeveloper.md`](./fordeveloper.md) and updated [`docs/arquitetura-recomendacoes.md`](./docs/arquitetura-recomendacoes.md).

## Last Recorded Artifacts (`Tamagi-DxAI 1.7.4` + `Tamagi-SKL 1.7.4` + `SKL`)

- **Local multi-edition ISO (`:dxai` + `:skl` + `:skl-os` deduplicated in `tamagi-oci/`):**
  - `output/imagens_iso/tamagi_nova.iso` (`6,554,587,136 bytes`, SHA-256 `738200e7e32175e8b9269e4f7c157585ea2c65ddb43cf9ef238cc7529445f308`)
- **OCI images built locally for `1.7.4`:** `localhost/tamagi:latest` (`Tamagi-DxAI 1.7.4`, `6.43 GB`), `localhost/tamagi-skl:latest` (`Tamagi-SKL 1.7.4`, `4.71 GB`), `localhost/skl:latest` (`SKL` fork `0.1`, `4.71 GB`), `localhost/tamagi-live:latest` (`6.63 GB`)
  - Registry targets: `ghcr.io/wes-tamagi/tamagi:latest` (`Tamagi-DxAI 1.7.4`), `ghcr.io/wes-tamagi/tamagi-skl:latest` (`Tamagi-SKL 1.7.4`), and `ghcr.io/wes-tamagi/skl:latest` (`SKL` standalone fork in [`skl/`](./skl/README.md))
- **CI (GitHub Actions `build.yml`, run `47295588185`, push of `d2df1f3`, 2026-12-04):** **success** — both jobs `Build, test and publish (dxai)` and `(skl)` green (981 steps), images cosign-signed and published. Local `main` == `origin/main` at `d2df1f3`.
- **PDF Guide, Infographics & Promotional Video:**
  - Official `1.7.1` PDF Guide (EN): [`docs/tamagi-v1.7.1-guide.pdf`](./docs/tamagi-v1.7.1-guide.pdf)
  - Technical & `1.7.1` release infographic: [`docs/infografico-tamagi-1.7.1.svg`](./docs/infografico-tamagi-1.7.1.svg), [`docs/infografico-tamagi-1.7.1.png`](./docs/infografico-tamagi-1.7.1.png)
  - Beginner / Windows switcher infographic (`1.7.1`): [`docs/infografico-tamagi-iniciantes.svg`](./docs/infografico-tamagi-iniciantes.svg), [`docs/infografico-tamagi-iniciantes.png`](./docs/infografico-tamagi-iniciantes.png)
  - 1080p 60fps H.264 + AAC promotional video (36s, `1.7`): [`docs/tamagi-1.7-promo.mp4`](./docs/tamagi-1.7-promo.mp4) (generator: [`tools/make-promo-video.py`](./tools/make-promo-video.py))

> **Install with Secure Boot disabled in firmware.** The installer detects Secure Boot on screen 1 and blocks before touching the disk because installed systems boot unsigned `systemd-boot` (end-to-end Secure Boot is tracked in [ROADMAP-2.0.md](./ROADMAP-2.0.md)).

### Validation Summary (`1.7.4`, 2026-12-03)

Full `qwen_work.md` Task 1 chain ran in order on `feat/v1.7.4` (run 2, after fixing two root causes: `ai-autopilot` exec bit and the localized agent reply-language instruction); the Task 3 bump re-ran `lint → build → test → build-skl → test-skl → build-iso → test-iso` on the `1.7.4` image. Logs: `output/validation-chain-1.7.4-run2.log`, `output/validation-1.7.4-bump.log`.

| Check | Result |
|---|---|
| `just lint` (ShellCheck + Python AST + anti-legacy CLI grep + i18n `pt/es/fr`) | **Passed** (`969 strings + actions.toml, 0 problem(s)`, `lint ok`; final re-run after adding `isolate-window` to the checker's script list) |
| Rust unit tests (`just dev-test`: `cargo test --release --locked` on `rust/` + `welcome/`) | **Passed** (8 suites: 8+27+3+4+3+5+13+67, 0 failed; run 2 — no Rust changes since) |
| `just build` (`Tamagi-DxAI 1.7.4` + `bootc container lint` 13 passed/1 skipped + `rechunk`) | **Passed** (`localhost/tamagi:latest`, `6.43 GB`, kernel `7.3.6-300.fc45.x86_64`) |
| `just test` (`tests/image.sh` on `Tamagi-DxAI 1.7.4`) | **Passed** (`445 ok, 0 failure(s)`) |
| `just build-skl` + `just test-skl` (`Tamagi-SKL 1.7.4`) | **Passed** (`localhost/tamagi-skl:latest`, `4.71 GB`; `409 ok, 0 failure(s)`) |
| `just build-skl-fork` + `just test-skl-fork` (`SKL` fork `0.1`, `skl-os`) | **Passed** (`localhost/skl:latest`, `4.71 GB`; `409 ok, 0 failure(s)`; run 2, pre-bump image — version-string-only delta) |
| `just test-desktop` (COSMIC session under Xvfb + `cosmic-bg` wallpaper verification) | **Passed** (`RESULT: ok`; run 2, pre-bump image) |
| `just test-installer-ui` (`tamagi-welcome --install`, dark + light themes) | **Passed** (`installer ui ok: 19 pages in the dark and in the light theme`; run 2, pre-bump image) |
| `just build-iso` (`output/imagens_iso/tamagi_nova.iso`, SHA-256 `738200e7…`) | **Passed** (`6,554,587,136 bytes`, `:dxai` + `:skl` + `:skl-os` deduplicated) |
| `just test-iso` (VM unattended install & boot of `1.7.4` `Tamagi-DxAI` ISO) | **Passed** (`RESULT: ok`; includes new assertions: AI profile defaults to `local`, `mlkem768x25519-sha256` first in `kexalgorithms`) |
| `just test-preserve-home` (VM install preserving `/var/home` + Snapper `#1`) | **Passed** (`RESULT: ok`; run 2, pre-bump image) |
| `bash tests/iso.sh … --tpm` (TPM auto-unlock install) | **Passed** (`RESULT: ok`; `fbcon=nodefer` + `console=tty0` in cmdline; LUKS2 `aes-xts-plain64` `key_size: 64` = 512-bit; run 2, pre-bump image) |
| `vm-install.log` cleanliness | **Passed** (0 `dracut Warning`, 0 `deprecated`) |
| `just test-upgrade` (VM registry upgrade / quarantine rollback) | **Passed** (`RESULT: ok`, 34 ok, 0 failure(s); 2026-12-04, after fixing stale pre-1.7.3 bare CLI names in `tests/vm_upgrade.py`) |
| `just test-iso-skl` / `just test-iso-skl-fork` (VM ISO of school editions) | **Not run this session** (image-level SKL tests passed) |
| Real laptop Wi-Fi/GUI DNS hardware tests | **Not run locally (hardware-dependent)** |

---

## Summary of Architectural & UX Upgrades

0. **1.7.2 Laptop Wi-Fi Stability, Broad Firmware, 2-Click DNS Switcher, Dual Office Suites, COSMIC 1.12 Wallpaper & Bug Fixes:**
   - **COSMIC 1.12 Default Wallpaper Fix (`build_files/40-desktop.sh` + `tamagi-theme`):** Populated `com.system76.CosmicBackground`, `com.system76.CosmicBackground.Dark` (`ipe-mon.png`), and `com.system76.CosmicBackground.Light` (`ipe-light-mon.png`) with `transition_duration: 500` and `same-on-all = true` (fixing COSMIC 1.12 `cosmic-bg` failing on deleted `/usr/share/backgrounds/cosmic/system76-cosmic-dark.png`), and updated `tamagi-theme` to sync mode-specific `.Dark`/`.Light` configs while preserving custom wallpapers chosen in COSMIC Settings.
   - **Wi-Fi Firmware & Latency Tuning:** Added broad Wi-Fi/Bluetooth/WWAN firmware (`iwlwifi-dvm-firmware`, `iwlwifi-mld-firmware`, `iwlegacy-firmware`, `iwlbluetooth-firmware`, `mediatek-firmware`, `b43-openfwwf`, `libertas-firmware`, `nxpwireless-firmware`, `tiwilink-firmware`, `atmel-firmware`, `qcom-wwan-firmware`, `usb_modeswitch-data`, `iw`, `wireless-regdb`) in `packages.txt` + `packages-skl.txt`, added `system_files/usr/lib/modprobe.d/60-tamagi-wifi.conf` (verified `power_save`/`ASPM` parameters for `iwlwifi`, `iwlmvm`, `iwldvm`, `rtw88`, `rtw89`, `mt7921e`, `mt7925e`), tuned `resolved.conf.d/10-tamagi-dns.conf` (`Cache=yes`, `DNSSEC=no`, `DNSOverTLS=no`) to prevent 5s broken-router timeouts on DHCP, and set `net.ipv4.tcp_notsent_lowat = 131072` in `61-tamagi-performance.conf`.
   - **Omarchy-Style 2-Click DNS Switcher (`tamagi sys dns`):** Added `tamagi-dns` (themed GTK4/libadwaita popup + `gum` picker + CLI) backed by `/usr/libexec/tamagi/dns-helper` and polkit rule `50-tamagi-dns.rules` for Cloudflare, Google, Quad9, OpenDNS (with opportunistic DoT), DHCP reset, and validated custom IPs.
   - **OnlyOffice + LibreOffice:** Kept both `org.onlyoffice.desktopeditors` (`on` by default) and `org.libreoffice.LibreOffice` (`off` selectable) offered together in `flatpaks.list` and `basics.list`.
   - **Bug Fixes:** Fixed `tamagi sys shield` hints in `tailscale-setup`/`main.rs`, `skl-os` exclusion in `etc/chromium/tamagi.conf` + `skl-browser-launch`, `student` home ownership + `restorecon` in `firstboot`, stale `tamagi setup`/`tamagi profiles` references in welcome/firstrun, `sudo -n` fallback in `tamagi-privacy`, `hermes` agent validation in `state.rs`/`plan.rs`, and `system.md` examples.
   - **Kernel Evaluation:** Evaluated XanMod kernel and kept `akmods:ogc-45` so atomic signed kernel updates remain automatic.

1. **Silent Fast Boot (Plymouth Removed — `-54.6%` Initramfs, `-30.4%` Boot Time):**
   - Removed `plymouth`, `plymouth-theme-spinner`, and the 60-frame PNG animation from the image and initramfs (`dracut --omit plymouth`), shrinking `initramfs.img` from `282 MB` to `128 MB` (`-154 MB`), cutting OCI image sizes by `~170 MB` each, shrinking the multi-edition ISO from `6.8 GB` to `6.4 GB`, and reducing VM boot to `cosmic-greeter` from `23s` to `16s`.
   - Replaced `rhgb` / `plymouth.use-simpledrm=1` with `kargs = ["quiet", "loglevel=3", "rd.systemd.show_status=auto", "rd.udev.log_level=3"]` for a flicker-free firmware BGRT handoff to `cosmic-greeter` and deterministic `systemd-ask-password-console` LUKS/TPM+PIN prompting across all GPUs (including NVIDIA).
2. **`composefs-rs` + `bootc 1.17.5` + Complete AI Coding Agent Suite (`opencode`, `qwen-code`, `hermes`):**
   - Added `/usr/bin/cfsctl` (`bootc internals cfs` from `containers/composefs-rs`) and `tamagi sys cfs` (`/usr/bin/tamagi-cfs`: `status [--json]`, `fsck` with `--require-verity`, `images`, `measure` via `fs-verity`, `gc`), upgraded `system-update` to mount staged deployments via `bootc internals cfs --system mount`, fixed `composefs.digest=` parsing in `tamagi-boot`, added `composefs` as the 14th check in `tamagi-doctor`, and tagged `/usr` provenance with `[composefs + fs-verity]` in `tamagi-why`.
   - Added on-demand bootstrappers for `/usr/bin/opencode` (AVX2/baseline auto-detection, SHA-256 verified), `/usr/bin/qwen` + `/usr/bin/qwen-code` (`@qwen-code/qwen-code`, native via `mise`), and `/usr/bin/hermes` (`NousResearch/hermes-agent`, non-interactive installer), plus `egress-guard` allowlists (`qwen.ai`, `chat.qwen.ai`, `portal.qwen.ai`, `nousresearch.com`, `portal.nousresearch.com`, `inference-api.nousresearch.com`, `hermes-agent.nousresearch.com`), Landlock secret protection for `.qwen` and `.hermes`, `tamagi-mcp` auto-sync for `~/.qwen/settings.json`, and First Boot (`basics.list`) & bash completion entries.
3. **Terminals (`Ptyxis` + `foot`, no `cosmic-term`, single-tab fix) — historical, Konsole replaced Ptyxis in 1.7.6:**
   - Fixed `Super+Enter` opening two tabs in Ptyxis (`restore-session=false` in dconf + `gsettings`, cold-start `ptyxis -d "$PWD"` without `--new-window`), added lightweight `foot` (`/etc/xdg/foot/foot.ini` + theme sync) for instant popups and fallback, and removed `cosmic-term`.
4. **Icons & UI/UX Polish:**
   - Fixed warning-triangle (`!`) missing icons by creating complete `Papirus`, `Papirus-Dark`, and `Papirus-Light` inheritance chains (`Cosmic,Pop,Adwaita,hicolor`), replacing 4 non-existent symbolic icon names in `actions.toml`, adding `width`/`height` attributes to all custom SVGs, designing 6 new custom vector icons (`opencode`, `tamagi-agent`, `tamagi-menu`, `tamagi-vm`, `tamagi-lark`, `skl`), syncing `tamagi-menu` highlight color to the active theme accent, and adding live app search in `tamagi-welcome`.
5. **First Boot — LibreOffice & Expanded GPU Drivers:**
   - Added `org.libreoffice.LibreOffice`, `ge-proton`, `opencode`, `qwen`, and `hermes` to `basics.list`, created `drivers.list` (NVIDIA GeForce/RTX, NVIDIA CUDA, AMD Radeon VA-API/VDPAU, AMD ROCm, Intel Arc/Iris Xe media, Intel oneAPI Level Zero/OpenCL compute, LACT, Vulkan tools, extra codecs), upgraded `nvidia-setup` (`install`, `cuda`, `remove`, `remove-cuda`), and added a hardware-aware **GPU & hardware drivers** step (`detect_gpus()`) in both `tamagi-welcome` and `tamagi-firstrun`.
6. **Native Steam + GE-Proton + `gamescope` + MangoHud:**
   - Pre-installed native `steam` + 32-bit PipeWire/ALSA/`gamescope` libs in `Tamagi-DxAI`, enabled the **Tamagi Gaming** login session out of the box, configured `STEAM_EXTRA_COMPAT_TOOLS_PATHS` (`/usr/lib/environment.d/60-tamagi-gaming.conf`), and added `tamagi pkg gaming ge-proton [install|update|list|remove]` (SHA-512 verified) and `tamagi pkg gaming mangohud [preset|status|reset]`.
7. **Standalone `SKL` Fork (`skl-os`):**
   - Added standalone `SKL` school fork (`skl/Containerfile`, `skl/Justfile`, `skl/README.md`, `NAME="SKL"`, `LOGO=skl`, `/usr/bin/skl` CLI, GRUB boot entry, GUI edition selector in `tamagi-welcome --install`, and deduplicated `:skl-os` tag in `tamagi_nova.iso`).
8. **Secondary Disks at Installation (`/run/media` vs `/mnt/…`):**
   - Added `ExtraDisksMount` (`RunMedia` vs `Mnt`) to `tamagi-welcome --install` and `configure_extra_disks()` in `/usr/libexec/tamagi-install` (`blkid` superblock detection, `/var/mnt/<slug>` + `/mnt/<slug>` with SELinux `mnt_t` labels and `nofail,x-systemd.device-timeout=5s` in `/etc/fstab`, never erasing user data).

---

## Strategic Planning — Tamagi OS 2.0 ("Tachico B")

### 0. Release Scenarios for Edition 2.0 ("Tachico B")

> **Superseded in part (2026-12-07):** since 1.7.6 the desktop is **KDE Plasma**, not COSMIC. The *Desktop Target* row and the `libcosmic` applet below are historical; the 2.0 desktop target needs a new owner decision (task D2).

| Dimension | Scenario 0.1 — After Fedora 46 | Scenario 0.2 — Together with / After Fedora 47 |
|---|---|---|
| **Target Base** | `quay.io/fedora/fedora-bootc:46` + official Fedora kernel (`v4l2loopback` via RPM Fusion Free) | `quay.io/fedora/fedora-bootc:47` + official Fedora kernel (`v4l2loopback` via RPM Fusion Free) |
| **Desktop Target** | **COSMIC Epoch 2** (reactive `libcosmic`, Frosted/Vulkan renderer, CuteCOSMIC Qt6) | **COSMIC Epoch 3** (native compositor HDR, Restore Session, applet hotloading) |
| **2.0 Scope** | TunaOS CI pipeline (`:testing` → `:stable` promote-what-you-gate, Package Closure Gate, SBOM + SLSA), optional `libcosmic` panel applet (DNS + live status, dropping GTK4/libadwaita), NPU (`amdxdna`/`ivpu`) detection, `SKL` fleet CLI (`skl-fleet.toml`), signed Secure Boot (2.0.0 or 2.0.1) | Full generational leap: signed Secure Boot + TPM PCR 7 out of the box, native COSMIC Epoch 3 HDR + native Tamagi `libcosmic` panel applet, full TunaOS CI gates, mature `SKL` fleet management |
| **Intermediate Path** | Direct `1.7.4` (F45) → `2.0` (F46), then Epoch 3 in `2.1` (F47) | Ship a lean `1.8` maintenance rebase onto Fedora 46 so `1.7.x` users stay on a supported Fedora base while `2.0` matures for F47 |
| **Trade-off** | Faster delivery to users & schools, smaller migration delta, earlier field feedback | Zero half-measures (every headline 2.0 feature ships day 1), but longer wait (~10–12 months) |

- **Recommended path:** **Scenario 0.1** if COSMIC Epoch 2 + signed Secure Boot stabilize cleanly on Fedora 46 (leaving Epoch 3 HDR for `2.1`); otherwise **Scenario 0.2** with a minimal `1.8` F46 base rebase in between so no `2.0` milestone promise is compromised.

### 1. School Pricing Strategy (`Tamagi-SKL` & `SKL` Fork)

Never sell "OS licenses" — keep the image open-source and monetize **deployment, managed fleet operations, compliance, and SLA** (the same model as Red Hat / ChromeOS Education management, at a fraction of Windows/ChromeOS TCO):

| Tier | Suggested Pricing (BRL / USD equiv.) | What Is Included |
|---|---|---|
| **Pilot / Community** | **Free** (up to 10 PCs, self-supported) | Public ISO + documentation; frictionless 1-lab proof of concept |
| **Lab Onboarding (One-time)** | **R$ 1.500 – R$ 3.500 / lab** (~$300–$700, up to 30 PCs) | PXE/USB deployment, Tailscale + SSH admin setup, custom school homepage/lockdown, 1h IT/teacher onboarding |
| **Managed Lab (Flat — Best for Schools)** | **R$ 490 / month** (up to 30 PCs) · **R$ 990 / month** (up to 80 PCs) *(15% off annual)* | Managed `skl-fleet.toml` updates, remote support SLA, 15-day audit history setup, atomic rollback guarantee |
| **Per-Seat Alternative** | **R$ 15 – R$ 29 / PC / month** (~$3–$6/PC/mo) | Useful for larger networks (>80 PCs) or custom private GHCR images |

- **Best fit for a lean founder:** **One-time Onboarding (`R$ 2.000/lab`) + Flat Monthly/Annual Lab Plan (`R$ 490/mo` for up to 30 PCs)**. It avoids per-seat counting friction, fits school budgets easily, and sells a clear ROI: revive existing 5-year-old lab PCs with zero Windows/antivirus licensing and self-healing atomic updates.

### 2. AI Agent Catalog Curation (Should We Cut Any?)

**Yes.** Even though agents are installed on demand (0 MB in the base image), each entry carries ongoing maintenance across `agent-manager`, `egress-guard`, `tamagi-mcp`, `catalog.tsv`, `basics.list`, `tests/image.sh`, bash completion, and `i18n/*.tsv`.

- **Keep (Core Tier 1 — 7 agents):**
  1. `opencode` (primary open-source TUI, deep Tamagi theme/MCP/`llama.cpp` integration)
  2. `claude` (Claude Code — Anthropic)
  3. `codex` (Codex CLI — OpenAI, SHA-256 verified GitHub release)
  4. `gemini` + `antigravity` (`agy`) (Google CLI & agentic suite — evaluate merging if upstream converges)
  5. `qwen` / `qwen-code` (Alibaba coding CLI with MCP sync)
  6. `hermes` (Nous Research self-improving agent)
  7. `local` (`tamagi ai ask` + `llama.cpp` Vulkan — 100% offline OS agent)
- **Cut in 2.0 (Low ROI / Redundant):**
  1. **`clio`** — niche Perl agent requiring a Distrobox + Perl stack just to talk to local `llama.cpp`; fully superseded by `opencode`, `hermes`, and `tamagi ai ask`. Removing it eliminates special-case `CLIO_DIR` and Perl `needs_box()` code paths.
  2. **`openclaw`** — general personal-assistant bot overlapping with `hermes` and outside the core coding/workstation focus.

### 3. Latest Packages & Freshness Policy

- **Fedora RPMs & Official Kernel:** Always pull the latest stable Fedora (`45` → `46` → `47`) RPMs and official Fedora kernel (`v4l2loopback` via RPM Fusion Free, no Universal Blue `akmods`) on every build; prefer official Fedora RPMs over third-party binaries whenever upstream Fedora is current (`bootc`, `plasma-*`/`kwin`, `konsole`, `foot`, `mesa`, `pipewire`, `qemu`, `podman`, `distrobox`) — except `scx_*`: Fedora 45's builds are too old for kernel 7.3 (see M5 / task P1).
- **Pinned Third-Party Sources (`Containerfile`):** Keep explicit version/checksum pins for `llama.cpp` (`LLAMA_CPP_REF`), `cosmic-ext-classic-menu` (`CLASSIC_MENU_REF`), `starship` (`STARSHIP_VERSION`), `bottom` (`BOTTOM_VERSION` + `BOTTOM_SHA256`), and `mise` (`MISE_VERSION`), paired with an automated CI freshness check (Dependabot/Renovate + Upstream Shadowing Gate in `ROADMAP-2.0.md`) so pins never fall behind upstream releases or security fixes.
- **Zero Unpinned COPRs in 2.0:** Replace any remaining optional COPR layers (`lact`, `hardening-extra`) with official Fedora packages or checksum-verified upstream releases.
