# Tamagi 1.7.5 plan — lighter on RAM, stronger on AMD

**Status:** proposal (2026-12-04). Every workstream marked **[gate]** needs owner
approval before implementation (AGENTS.md human decision gates). Branch:
`feat/v1.7.5`. Baseline: `v1.7.4` (`d2df1f3`, CI run `47295588185` success).

Two owner goals: **reduce RAM consumption** and **improve AMD CPU/GPU behaviour**.
All changes stay inside the architecture invariants: Fedora stable + official
Fedora kernel, packages only via `build_files/`, optional weight goes to the
catalog, no new third-party sources without pinning + approval.

## P. KDE Plasma replaces COSMIC (owner decision, 2026-12-06)

**Progress (2026-12-06):** P1–P7 and P10 are implemented on `feat/v1.7.5`:
- **P1–P3:** package set, look-and-feel `org.tamagi.desktop` (panel layout, wallpaper package, `Tamagi*.colors`), `/etc/xdg` defaults, global shortcuts.
- **P4:** KRunner bridge.
- **P5:** student-only Kiosk.
- **P6:** autostart, session and remotes.
- **P7:** live ISO autologin.
- **P10:** tests and docs.

Still to do:
- **P8:** a visual check of `welcome/` under KWin.
- **P9:** the COSMIC → Plasma migration of an existing install.
- The full validation chain.

Base: `fedora-bootc:45` + curated Plasma 6.8.4 (RFC §3.5). Every step lands
separately with its own narrow validation; the release needs the full chain,
with `test-upgrade` and `test-preserve-home` from a COSMIC 1.7.4 install.

| # | Change | Where |
|---|---|---|
| P1 | Package set: drop the 26 COSMIC packages; add the measured image set of RFC §3.5 (shell + Dolphin + Konsole + 13-package Kinoite checklist; measured −9 MiB vs COSMIC before the checklist). No KDE apps beyond that: they go to `flatpaks.list` (Flathub only, no Fedora remote). SKL gets the same core | `build_files/packages.txt`, `packages-skl.txt`, `10-packages.sh`, `40-desktop.sh`, `flatpaks.list` |
| P1b | **Approved 2026-12-06:** Discover with the Flatpak backend only (never `-rpm-ostree`/PackageKit) and **without `plasma-discover-notifier`** (owner: the notifications annoy; `tamagi-update` keeps updating Flatpaks); not in SKL | `packages.txt` |
| P2 | Branding and themes: Tamagi colour schemes, wallpaper and look-and-feel as Plasma files instead of COSMIC RON (`make-cosmic-themes.py`, `templates/*.ron` go) | `50-branding.sh`, `system_files/usr/share/` |
| P3 | Helpers that write COSMIC config move to `kwriteconfig6` / `plasma-apply-*`: `tamagi-theme`, `tamagi-panel`, `tamagi-font`, `tamagi-lang`, `tamagi-privacy`, `tamagi-capture`, `start-menu`, `tamagi-theme-sync.*` | `system_files/usr/libexec/tamagi/`, user units |
| P4 | `tamagi-launcher` becomes a KRunner D-Bus runner (same verbs + "ask the local AI"); still only a launcher | `rust/tamagi-launcher/` |
| P5 | SKL lockdown via KDE Kiosk `[$i]` keys instead of COSMIC config | `tamagi-skl`, SKL defaults |
| P6 | Sessions and autostart: Plasma Wayland session, Gamescope session entry, `OnlyShowIn`/autostart files, `mimeapps.list`, remove `cosmic.flatpakrepo` | `system_files/etc/`, `gamescope-session` |
| P7 | Live ISO: Plasma live session with the installer autostart | `live/build-live.sh`, `live/files/` |
| P8 | `welcome/` (libcosmic) stays: runs on KWin; check it follows the Plasma light/dark setting | `welcome/` |
| P9 | Upgrade from COSMIC: a once-per-user migration (wallpaper, dark/light, accent, keyboard layout) and the display manager switch; COSMIC files in `~/.config` are left untouched | `firstrun`, `once-per-image` |
| P10 | Tests and docs: `tests/desktop.sh`, `image.sh`, `vm_check.py`, i18n, `AGENTS.md` invariant line, README | `tests/`, docs |

A4 (native `libcosmic` panel applet) is **cancelled** by P. Secure Boot
(RFC §0.3) is a separate, independent workstream.

## 0. Baseline first (no behaviour change)

- Add a `mem` section to `tamagi-doctor --json` and a RAM line to
  `tamagi-perf status/--json`: idle RSS total, zram size/compression/usage,
  llama-server RSS + KV cache bytes, top-10 resident processes.
- New `tests/ram.sh` (VM, no model loaded): records idle session RSS and asserts
  the zram device exists with the configured size; prints a budget report.
- Run it on `v1.7.4` and on the owner's AMD hardware; **the numbers define the
  1.7.5 acceptance targets** (proposal: −25 % idle session RSS in the VM, −30 %
  peak RSS during a local AI session, no regression in `just test`/ISO checks).

## A. RAM consumption

| # | Change | Where | Gate |
|---|---|---|---|
| A1 | **Dropped (2026-12-06):** the zram size is a ceiling, not a reservation (owner's machine: 31.2 G device holding 1.7 G of data in 974 M of RAM), so shrinking it saves no RAM and makes large local models hit the OOM killer sooner. The existing drop-in (`min(ram, 32768)`, zstd) stays; its comment was translated to English | `system_files/usr/lib/systemd/zram-generator.conf.d/10-tamagi.conf` | no |
| A2 | **Already shipped (`v1.7.4`):** `llama-server` defaults to `--cache-type-k q8_0 --cache-type-v q8_0` (`TAMAGI_AI_CACHE_TYPE:-q8_0`). Next: `--cache-ram` is **already on with an 8192 MiB default** in the pinned llama.cpp, so *lower* it by RAM (≤ 16 GB → 1024, ≤ 32 GB → 2048, else 4096) with a `TAMAGI_AI_CACHE_RAM` override | `system_files/usr/libexec/tamagi/ai` server flags | done / next |
| A3 | Default context `TAMAGI_AI_CTX` 16384 → 8192 (env override stays); idle unload `--sleep-idle-seconds` 900 → 300 so weights leave RAM sooner | same file | **[gate]** user-visible default |
| A4 | **Cancelled (2026-12-06)** by workstream P (Plasma replaces COSMIC) | — | — |
| A5 | `MemoryHigh=` (soft pressure, not a hard cap) on `llama-server.service` sized from RAM; audit timers/oneshots for needless residents | `system_files/usr/lib/systemd/user/llama-server.service` | no |
| A6 | SKL: confirm no AI/VM residents remain (already lean); extend `tests/ram.sh` budget to the SKL image | `tests/` | no |

RAM math to document in `tamagi ai setup` output: weights (mmap, shared) +
KV cache (ctx × per-token bytes × quantization) + compute buffers; show the
effect of A2/A3 before/after.

## B. AMD CPU and GPU

| # | Change | Where | Gate |
|---|---|---|---|
| B1 | **Already covered by tuned (verified on the built image, tuned 2.29):** `powersave` sets EPP `power`, `balanced` `balance_performance`, `throughput-performance` `performance`, and `latency-performance` uses the `performance` governor (EPP forced to `performance`). No EPP writes in `perf-helper`; `tamagi-perf` now reports the `amd_pstate` mode next to the EPP | `system_files/usr/libexec/tamagi/tamagi-perf` | no |
| B2 | **Already on:** `amd_prefcore` is enabled by default in the Fedora kernel (`/sys/devices/system/cpu/amd_pstate/prefcore` = `enabled` on the owner's Ryzen 7 5700); `tamagi-perf status/--json` now reports it | `tamagi-perf` | no |
| B3 | APU graphics memory: expose `amdgpu.gttsize=` tuning for llama.cpp Vulkan offload on APUs (default stays kernel default; `tamagi sys perf gtt <MiB>` opt-in with a warning that GTT steals system RAM) | new karg drop-in + perf subcommand | **[gate]** hardware risk |
| B4 | `scx_lavd` as the latency scheduler for AMD APUs. **Not packaged in Fedora 45** (repos carry only `scx_layered`, `scx_rustland` 0.0.3, `scx_rusty` 0.5.4), so it needs a pinned `sched-ext/scx` build stage (commit + checksum); then `scx-launch` allowlist + `latency` profile | `Containerfile`, `scx-launch`, `perf-helper` | **[gate]** new third-party source |
| B5 | ROCm visibility without image weight: catalog entries for `rocm-smi`/HIP runtime via `tamagi-layer`; a HIP llama.cpp build variant is **out of scope** unless the owner approves a new build stage (Vulkan/RADV stays default) | `catalog.tsv` | **[gate]** for the build variant only |
| B6 | NPU (`amdxdna`): doctor checks firmware presence (`linux-firmware`), `tamagi-perf` already lists the accel device; no userspace driver work in 1.7.5 | `rust/tamagi` doctor | no |

## Validation

- Narrowest chain per change; full chain before the bump:
  `just lint → build → test → build-skl → test-skl → test-desktop → test-installer-ui → build-iso → test-iso →
  test-preserve-home → test-upgrade`, plus `tests/ram.sh` on both editions.
- `tests/vm_check.py`: conditional AMD assertions (only when the VM CPU is AMD,
  i.e. host-passthrough on the owner's machine): `amd_pstate` status active,
  EPP matches profile, `scx_lavd` present.
- Hardware matrix (owner-run, recorded in RETURN.md): AMD APU laptop +
  AMD desktop GPU — idle RSS, AI session peak RSS, Vulkan tokens/s before/after,
  GTT offload behaviour. VM results never substitute for hardware results.

## Order and risks

1. §0 baseline → A1, A2 (`--cache-ram`), A5, B1, B2, B6 (no gates) → re-measure.
2. Gated items A3, A4, B3, B4, B5 with owner decisions; each lands separately
   with its own narrow validation.
3. Full chain, bump `TAMAGI_VERSION=1.7.5` (codename decision: owner), record
   artifacts + CI in RETURN.md, merge/push only on explicit approval.

Risks: q8_0 KV slightly reduces long-context quality (A2); 8k ctx truncates very
long documents (A3, override documented); too-large GTT starves system RAM (B3,
opt-in + warning); `scx_lavd` is younger than rusty/rustland (B4, keep fallback);
gtk4 removal touches the welcome/installer stack (A4, full installer-ui chain).
