# RETURN.md — Tamagi OS 1.7.4 ("Kazunobu M") Project State

Last updated: 2026-12-03 (base tag `v1.7.3`, commit `fdc8942` / `f5bb504`; active development branch `feat/v1.7.4` — **1.7.4 validated locally and committed; owner approved the local merge to `main` on 2026-12-04 (no push), executed in the same session**).

> **Active handoff & 1.7.4 planning:** See [`AGENT-HANDOFF.md`](./AGENT-HANDOFF.md), [`docs/tamagi-1.7.4-ideas.md`](./docs/tamagi-1.7.4-ideas.md), [`docs/ai-models-comparison.md`](./docs/ai-models-comparison.md), and [`docs/validation.md`](./docs/validation.md).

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
3. **Terminals (`Ptyxis` + `foot`, no `cosmic-term`, single-tab fix):**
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

- **Fedora RPMs & Official Kernel:** Always pull the latest stable Fedora (`45` → `46` → `47`) RPMs and official Fedora kernel (`v4l2loopback` via RPM Fusion Free, no Universal Blue `akmods`) on every build; prefer official Fedora RPMs over third-party binaries whenever upstream Fedora is current (`bootc`, `cosmic-*`, `ptyxis`, `foot`, `scx_*`, `mesa`, `pipewire`, `qemu`, `podman`, `distrobox`).
- **Pinned Third-Party Sources (`Containerfile`):** Keep explicit version/checksum pins for `llama.cpp` (`LLAMA_CPP_REF`), `cosmic-ext-classic-menu` (`CLASSIC_MENU_REF`), `starship` (`STARSHIP_VERSION`), `bottom` (`BOTTOM_VERSION` + `BOTTOM_SHA256`), and `mise` (`MISE_VERSION`), paired with an automated CI freshness check (Dependabot/Renovate + Upstream Shadowing Gate in `ROADMAP-2.0.md`) so pins never fall behind upstream releases or security fixes.
- **Zero Unpinned COPRs in 2.0:** Replace any remaining optional COPR layers (`lact`, `hardening-extra`) with official Fedora packages or checksum-verified upstream releases.
