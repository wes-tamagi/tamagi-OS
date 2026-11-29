# RETURN.md — Tamagi OS 1.7.1 ("Kazunobu M") Project State

Last updated: 2026-11-29 (branch `feat/v1.7-composefs-opencode-ux` — **Tamagi OS 1.7.1 "Kazunobu M"**).

## Current Artifacts (`Tamagi-DxAI 1.7.1` + `Tamagi-SKL 1.7.1` + `SKL`)

- **Local multi-edition ISO (`:dxai` + `:skl` + `:skl-os` deduplicated in `tamagi-oci/`):**
  - `output/imagens_iso/tamagi_nova.iso` (`6.4 GB`, SHA-256 `8991cecda550c04aea77c988d719251819a7d92647e893759a5a522914b899b6`)
- **OCI images built locally for `1.7.1`:** `localhost/tamagi:latest` (`Tamagi-DxAI 1.7.1`, `6.97 GB`), `localhost/tamagi-skl:latest` (`Tamagi-SKL 1.7.1`, `5.26 GB`), `localhost/skl:latest` (`SKL` fork `0.1`, `5.26 GB`)
  - Registry targets: `ghcr.io/wes-tamagi/tamagi:latest` (`Tamagi-DxAI 1.7.1`), `ghcr.io/wes-tamagi/tamagi-skl:latest` (`Tamagi-SKL 1.7.1`), and `ghcr.io/wes-tamagi/skl:latest` (`SKL` standalone fork in [`skl/`](./skl/README.md))
- **PDF Guide, Infographics & Promotional Video:**
  - Official `1.7.1` PDF Guide (EN): [`docs/tamagi-v1.7.1-guide.pdf`](./docs/tamagi-v1.7.1-guide.pdf)
  - Technical & `1.7.1` release infographic: [`docs/infografico-tamagi-1.7.1.svg`](./docs/infografico-tamagi-1.7.1.svg), [`docs/infografico-tamagi-1.7.1.png`](./docs/infografico-tamagi-1.7.1.png)
  - Beginner / Windows switcher infographic (`1.7.1`): [`docs/infografico-tamagi-iniciantes.svg`](./docs/infografico-tamagi-iniciantes.svg), [`docs/infografico-tamagi-iniciantes.png`](./docs/infografico-tamagi-iniciantes.png)
  - 1080p 60fps H.264 + AAC promotional video (36s, `1.7`): [`docs/tamagi-1.7-promo.mp4`](./docs/tamagi-1.7-promo.mp4) (generator: [`tools/make-promo-video.py`](./tools/make-promo-video.py))

> **Install with Secure Boot disabled in firmware.** The installer detects Secure Boot on screen 1 and blocks before touching the disk because installed systems boot unsigned `systemd-boot` (end-to-end Secure Boot is tracked in [ROADMAP-2.0.md](./ROADMAP-2.0.md)).

### Validation Summary (`1.7.1`)

| Check | Result |
|---|---|
| `just lint` (ShellCheck + Python AST + anti-legacy CLI grep + i18n `pt/es/fr`) | **Passed** (`942 textos + actions.toml, 0 problema(s)`, `lint ok`) |
| Rust unit tests (`cargo test --release --locked` on `rust/` + `welcome/` inside build) | **Passed** |
| `just build` (`Tamagi-DxAI 1.7.1` + `bootc container lint` 14/14 + `rechunk`) | **Passed** (`localhost/tamagi:latest`, `6.97 GB`, kernel `7.3.5-ogc3.1.fc45.x86_64`, `initramfs.img` `128 MB`) |
| `just test` (`tests/image.sh` on `Tamagi-DxAI 1.7.1`) | **Passed** (`436 ok, 0 falha(s)`) |
| `just test-installer-ui` (`tamagi-welcome --install` on `1.7.1`, dark + light themes) | **Passed** (`19 pages in the dark and in the light theme`, `answers ok`) |
| `just build-skl` + `just test-skl` (`Tamagi-SKL 1.7.1`) | **Passed** (`localhost/tamagi-skl:latest`, `5.26 GB`; `396 ok, 0 falha(s)`) |
| `just build-skl-fork` + `just test-skl-fork` (`SKL` fork `0.1`, `skl-os`) | **Passed** (`localhost/skl:latest`, `5.26 GB`; `396 ok, 0 falha(s)`) |
| `just build-iso` (`output/imagens_iso/tamagi_nova.iso`, SHA-256 `8991cecd…`) | **Passed** (`6.4 GB`, `:dxai` + `:skl` + `:skl-os` deduplicated) |
| `just test-iso` (VM unattended install & boot of `1.7.1` `Tamagi-DxAI` ISO) | **Passed** (`RESULTADO: ok`, `vm-install` 1 min, `cosmic-greeter` in `16s`, SELinux Enforcing, composefs OK, no Plymouth) |
| `just test-iso-skl`, `just test-iso-skl-fork`, `just test-preserve-home`, `just test-upgrade`, real hardware boot | **Not run on `1.7.1`** |

---

## Summary of Architectural & UX Upgrades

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
