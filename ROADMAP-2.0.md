# ROADMAP — Tamagi 2.0 ("Tachico B")

**Status:** Planning approved to start after the real-machine testing period of v1.5 (`Tamagi-DxAI` + `Tamagi-SKL`).
**Codename:** **Tachico B**
**Strategic direction:** Keep Tamagi's lean, agentic identity (Aeon + Bluefin Dakota balance), combining **three pillars**:
1. **Open, frictionless Local and Agentic AI** (inspired by the [Bluefin AI](https://docs.projectbluefin.io/ai/) architecture + Tamagi's native innovations).
2. **Stability, determinism and a [TunaOS](https://github.com/tuna-os/tunaos-packages/blob/main/ROADMAP.md)-grade supply chain**.
3. **Next-generation COSMIC** following and amplifying [COSMIC Epoch 2 and Epoch 3](https://system76.com/blog/post/cosmic-epoch-2-and-3-roadmap).

---

## Phase 0 — v1.5 Stabilization Period on Real Hardware (Now)

Before opening new features in 2.0, v1.5 (`feat/v1.5-dxai-skl`) runs on real hardware (see the checklist in [RETURN.md](./RETURN.md)). We only open the 2.0 branch once we close the real field findings:

| Phase 0 exit criterion | Goal |
|---|---|
| Daily use on real hardware (`Tamagi-DxAI`) | Zero critical regressions in boot, suspend/resume, GPU/Vulkan, audio, Wi-Fi/BT, `bootc upgrade` and `tamagi-layer` |
| Pilot on real hardware (`Tamagi-SKL`) | Validate `aluno` autologin, locked panel under continuous use, video/audio in classes (YouTube/Meet/Classroom) and remote management via SSH/Cockpit |
| Closed list of real COSMIC + hardware pain points | Record concrete compositor, fractional scaling, multi-monitor, printer or gaming failures to prioritize in the 2.0 milestones |

---

## Pillar 1 — Local and Agentic AI (Main Focus)

**Reference:** [Bluefin AI (`docs.projectbluefin.io/ai/`)](https://docs.projectbluefin.io/ai/) — the *"Bring Your Own LLM"* model, open standards from the Agentic AI Foundation (AAIF) and CNCF, automatic GPU acceleration and RHEL Lightspeed-style tools (`linux-mcp-server`).

### 1.1 Unified Local Endpoint and Automatic Hardware Acceleration
- **Unified OpenAI-compatible API (`127.0.0.1:9931`):** keep `llama.cpp` (Vulkan + multi-variant CPU) as the zero-overhead default on the host and add **RamaLama** (via Podman) as an optional backend managed by `tamagi ai local` to run GGUF/OCI models in a container with automatic GPU detection (AMD ROCm, NVIDIA CUDA, Intel Vulkan) without dirtying the base system.
- **Real NPU support (AMD Ryzen AI `amdxdna` and Intel Core Ultra `ivpu`):** already present in the v1.5 OGC kernel — expose detection in `tamagi sys doctor` and an assisted inference profile in `tamagi ai local recommend`.
- **Clean Local ↔ Cloud switch ("Bring Your Own LLM"):** a single profile in `~/.config/tamagi/ai.toml` that automatically synchronizes provider/endpoint across `tamagi ai ask`, CLI agents and MCP servers.

### 1.2 Agentic AI Foundation agents + "Tamagi Lightspeed" (`linux-mcp-server`)
- **New curated agents in the catalog (`tamagi ai agents`):**
  - **Goose (`block-goose-cli`)** — the AAIF's main open-source agent with native support for MCP and local/remote models.
  - **Crush** (Charm) and **Mistral Vibe** as terminal options beyond Claude Code, Codex, Gemini CLI, Antigravity (`agy`), Qwen Code, OpenCode and CLIO.
- **`tamagi-linux-mcp` (inspired by `linux-mcp-server` / Bluespeed):** a **strictly read-only** MCP server running in a Podman Quadlet (`--cap-drop=ALL`, 0 MB idle) that exposes structured diagnostics (`tamagi sys doctor --json`, `tamagi why`, filtered `journalctl`, `bootc status`, `sched_ext` metrics) so any agent (Goose, Claude, Gemini, local `llama.cpp`) can investigate system failures safely.
- **Optional Podman AI Lab in the catalog:** for those who prefer a local graphical interface to test models and playgrounds without weighing down the base image.

### 1.3 Evolution of Tamagi's Exclusive Innovations
- **`tamagi ai flights` v2 (Agent Black Box):** add per-file diff summary, domains blocked/allowed by the Egress Guard, duration, exit code and a `tamagi ai flights replay <id>` command / Markdown/JSON export for auditing.
- **Parallel CoW Shadow Workspaces:** allow running 2+ simultaneous agents on distinct Btrfs shadows over the same repository (`tamagi ai run --shadow --name a1 claude`, `--name a2 codex`) with side-by-side comparison (`tamagi ai shadow compare a1 a2`) before `apply`.
- **Declarative per-project Egress Guard:** read the `[egress]` section of `tamagi-workspace.toml` to allow extra domains only in that project (e.g. a company's private staging) without opening the global allowlist.

---

## Pillar 2 — TunaOS-Grade Stability and Supply Chain

**Reference:** [TunaOS Packages Roadmap (`tuna-os/tunaos-packages/ROADMAP.md`)](https://github.com/tuna-os/tunaos-packages/blob/main/ROADMAP.md) — a single deterministic factory, exact promotion of the bytes approved at the gate (*promote what you gate*), zero unpinned COPRs, per-edition parity as an automatic gate, SBOM/SLSA and *upstream shadowing* verification.

### 2.1 Promote-What-You-Gate & Update Channels (`stable` / `testing`)
- **Build once, test, promote the same digest:** in CI (GitHub Actions / GHCR), generate the candidate image (`:testing`), run the whole battery (`lint` → `test` → `test-skl` → `test-installer-ui` → `test-iso` → `test-iso-skl` → `test-upgrade`) and **re-tag/sign exactly the same SHA-256 digest** to `:stable` — never rebuild at publication.
- **Explicit channels (`stable` and `testing`):** `Tamagi-DxAI` and `Tamagi-SKL` publish separate channels (`:dxai-stable`, `:dxai-testing`, `:skl-stable`, `:skl-testing`), with atomic switching via `tamagi sys setup switch-image`.

### 2.2 Per-Edition Parity Gate and Upstream Shadowing Detector
- **Per-edition closure contract (Package Closure Gate):** replace ad-hoc checks with CI-verified manifests that guarantee the exact closure of each edition (e.g. `Tamagi-SKL` never accidentally receives `cosmic-store`, `chromedriver`, `llama-server` or `libvirt`; `Tamagi-DxAI` never loses `cosmic-ext-storage`, `rclone`, `btm`, `gamescope` or `bootc` lint).
- ***Upstream Shadowing* detector:** a CI script that compares any package or binary coming from outside the official Fedora repositories against the Fedora upstream version, alerting immediately if any of our pins falls behind a security fix.
- **Retirement of unpinned COPRs:** migrate any remaining personal-COPR dependency (such as `lact` or `hardening-extra` in the optional catalog) to official releases with verified SHA-256/signature or packages promoted with their own attestation.

### 2.3 Signing, SBOM/SLSA, Key Rotation and Full Secure Boot
- **SBOM + SLSA Provenance on every release:** attach a signed SBOM (Syft/SPDX) and SLSA attestation via `cosign` to the OCI images (`DxAI` and `SKL`) and to the multi-edition ISO.
- **Key rotation and *disaster recovery* documentation:** formalize the rotation procedure between `tamagi.pub` / `tamagi-2.pub` (already supported in `policy.json`) with an automated rollback and quarantine test.
- **End-to-end signed Secure Boot:** enable boot with **Secure Boot ON** on the installed system (signing `systemd-boot`/UKI or a Tamagi `shim` + MOK chain + automatic integration with TPM PCR 7), removing the v1.5 restriction of turning Secure Boot off.
- **Verified determinism (`SOURCE_DATE_EPOCH`):** fix timestamps and validate in CI that two builds with the same inputs do not generate undue divergence in the `rechunk` layers.

### 2.4 Operational Stability of `Tamagi-SKL` (Labs and Schools)
- **Lightweight fleet management:** optional support for a declarative inventory (`skl-fleet.toml`) so the teacher/IT can apply `homepage`, `open`, `history`, `lock`/`unlock` and update windows across 10–40 machines via SSH/Tailscale at once.
- **Automatic session reset on inactivity / class change:** an optional timer (configurable in `/etc/tamagi/skl.conf`) that clears cookies/login between classes while keeping the 15-day (360h) auditable history.

---

## Pillar 3 — COSMIC Improvements (Aligned with Epoch 2 and Epoch 3)

**Reference:** [System76 COSMIC Epoch 2 and 3 Roadmap](https://system76.com/blog/post/cosmic-epoch-2-and-3-roadmap) — focus on `libcosmic`/Iced performance, visual polish, Wayland protocols, native HDR, accessibility and native Rust apps.

### 3.1 Curated Adoption of COSMIC Epoch 2 (Short/Medium Term)
- **Reactive `libcosmic`/Iced rebase (-60% to -80% CPU + lower VRAM):** update `tamagi-welcome` and `cosmic-ext-storage` to the new reactive `libcosmic` base as soon as it stabilizes in Fedora, reducing battery consumption on notebooks and UI latency.
- **Visual polish with Material 3 / Ipê sobriety:**
  - Adopt **Frosted Glass (blur)** and the **Vulkan Renderer** of `cosmic-comp` with a lightweight option (*Reduced Motion / No Blur* automatic on `Tamagi-SKL` and on older integrated GPUs).
  - Integrate the **CuteCOSMIC Qt6 Platform Theme** into the `DxAI` image so Qt6 apps automatically follow the **Ipê / Ipê Light** palette and the `Roboto Flex` + `JetBrains Mono` fonts.
- **Productivity and native workflows:**
  - Enable and document `COSMIC Clipboard Manager`, **named Workspaces**, the Epoch 2 default shortcuts (`Super+D`, `Alt+\``, `Alt+Space`), the native **Printers** dialog, **Firmware Manager** and **Tiling Window Exceptions** directly in COSMIC Settings.
  - Evaluate replacing external tools once the native Epoch 2 ones reach real parity (`COSMIC Screenshot` with video/annotation vs `tamagi-capture`; `COSMIC Image Viewer` and `COSMIC Reader` vs the Loupe/Papers Flatpaks).

### 3.2 Curated Adoption of COSMIC Epoch 3 (Final Target of 2.0 "Tachico B")
- **Native HDR in `cosmic-comp` + Night Light + Restore Session:**
  - With native HDR in the compositor, games and media run in HDR directly inside the COSMIC session (simplifying the `tamagi install gaming` / `gamescope` flow).
  - Optional **Restore Session** for dev workstations (reopen windows and positions after a `bootc upgrade` reboot!).
  - **SVG Cursors** with adjustable size and accessibility features (live captions, flash notifications, sticky/slow keys).
- **Smart theming & dynamic applets:**
  - Take advantage of `cosmic-panel` **Applet Hotloading** and build a **native Tamagi applet in `libcosmic`** (lightweight, optional on the bar) for one-click status: local `llama.cpp` model, active agent flights/shadows, temporary leases with a countdown and the `sched_ext` profile (`ai`/`balanced`/`latency`).
  - Integrate **accent/theme auto-match from the wallpaper** with our Ipê palette and keep it in sync with `Ptyxis`, `foot` and Neovim.
- **Further trimming of GTK/Python dependencies:**
  - **Migrate `tamagi-menu` (`Super+A`) from Python+GTK4 to pure `libcosmic` (Rust):** removes the GTK4/libadwaita/PyGObject runtime from the command palette, cuts the opening time to <30 ms and aligns 100% of Tamagi's own UI on `libcosmic`.
  - When the **native Flatpak permissions GUI** (`xdg-permission-store`) and the **`COSMIC Keyring`** mature in Epoch 3, re-evaluate removing `Flatseal` from the essentials and trim the base image even further.

---

## Milestone Schedule — Tamagi 2.0 ("Tachico B")

| Milestone | Focus | Concrete deliverables |
|---|---|---|
| **M0 — v1.5 Soak Test** | Real hardware | Real-machine bug/adjustment report (`DxAI` + `SKL`), targeted v1.5.x fixes |
| **M1 — TunaOS Base** | Stability & CI | *Promote-what-you-gate* pipeline (`:testing` → `:stable`), per-edition Package Closure Gate, *upstream shadowing* detector, SBOM + SLSA + key rotation |
| **M2 — COSMIC Epoch 2 + Rust UI** | Desktop & polish | Reactive `libcosmic` in `tamagi-welcome`/`cosmic-ext-storage`, Frosted/Vulkan renderer, CuteCOSMIC Qt6, **`tamagi-menu` rewritten in `libcosmic`**, review of Epoch 2 native apps |
| **M3 — AI 2.0 (Bluefin AI + Tamagi)** | Local & agentic AI | `tamagi-linux-mcp` (read-only Lightspeed), Goose + optional RamaLama, NPU detection (`amdxdna`/`ivpu`), `tamagi ai flights` v2, parallel Shadow CoW and per-project Egress Guard |
| **M4 — Tachico B RC & Release** | Epoch 3 + Secure Boot | End-to-end signed Secure Boot (TPM PCR 7), COSMIC Epoch 3 (native HDR, Night Light, Restore Session, hotload Tamagi applet), `Tamagi-SKL` fleet CLI, 2.0 multi-edition ISO validated on VM + real hardware |

---

## 2.0 Approval Criteria ("Tachico B" Release Gate)

A 2.0 release is only promoted to `:stable` if it meets **all** the criteria below:
1. `just lint`, `just test` (`DxAI`), `just test-skl` (`SKL`), `just test-desktop`, `just test-installer-ui`, `just test-iso`, `just test-iso-skl`, `just test-preserve-home` and `just test-upgrade` passing with **0 failures** on the same promoted digest.
2. **Package Closure Gate** green for `Tamagi-DxAI` and `Tamagi-SKL`, with **0 alerts** of *upstream shadowing* without explicit justification.
3. OCI images and ISO signed (`cosign`) with verifiable **SBOM + SLSA attestation**.
4. Documented validation on **real physical hardware** (not just VM) for both editions (`DxAI` + `SKL`), including Secure Boot + TPM+PIN and an atomic update between two real releases.

---

## Governance of this Roadmap (Currency Rule)

Inspired by TunaOS rule `#506`: whenever a milestone or item above is completed, cancelled or replaced, its line must be updated in the **same PR/commit** that delivers the change — keeping this file always a faithful mirror of the project's real state.
