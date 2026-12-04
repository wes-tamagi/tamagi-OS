# Tamagi OS 1.7.4 — 3 New Ideas & Proposals

**Target branch:** `feat/v1.7.4` (building on `v1.7.3`, commit `f5bb504`)  
**Status:** Proposed for owner (`Wes`) review before implementation  
**Architecture alignment:** Follows [`AGENTS.md`](../AGENTS.md) invariants (leaner image, deterministic builds, official Fedora `bootc` + Fedora kernel, zero unpinned third-party sources) and bridges `v1.7.3` toward [`ROADMAP-2.0.md`](../ROADMAP-2.0.md).

---

## Idea 1 — Native `libcosmic` Panel Applet (`cosmic-ext-tamagi-applet`) & Remove GTK4/libadwaita from the Base Image

### Problem
In `v1.7.3`, Tamagi replaced the 944-line resident Python/GTK4 `tamagi-menu` daemon with a static Rust `pop-launcher` plugin (`tamagi-launcher-plugin`). However, `tamagi-dns` (the 2-click DNS switcher) and minor popup helpers still pull `gtk4`, `libadwaita`, and `python3-gobject` UI glue into the base image, and users still lack a glanceable, 1-click live status indicator in the COSMIC panel.

### Proposal
Build a single lightweight, static-friendly **`libcosmic` panel applet** (`cosmic-ext-tamagi-applet`) in the existing `rustdesk` stage of `Containerfile` (sharing tokens and `m3.rs` styling with `tamagi-welcome`) that provides:
1. **2-Click DNS Switcher** (Cloudflare, Google, Quad9, OpenDNS, DHCP, custom — calling `/usr/libexec/tamagi/dns-helper` via polkit), replacing the GTK4 `tamagi-dns` window.
2. **Live System & AI Status Pills:**
   - Staged `bootc` update ready to reboot (`tamagi update`).
   - Local `llama.cpp` server status (`127.0.0.1:9931` on/off + active GGUF model).
   - Active AI agent shadows (`tamagi ai shadow`) or temporary leases (`tamagi sys lease`).
3. **Quick Toggles:** Theme (`Ipê` Dark / Light), Privacy/Shield (`tamagi sys shield`), and `sched_ext` profile (`ai` / `balanced` / `latency`).

### Image Size & Invariant Impact
- **Net smaller image:** Lets us remove `gtk4`, `libadwaita`, and Python GTK4 GUI wrappers from the base image (while keeping CLI `gum` fallbacks for SSH/TTY), making Tamagi a **100% pure Rust + native COSMIC** desktop.
- **Zero extra daemon bloat:** Runs natively inside `cosmic-panel` only when enabled (disabled by default in `Tamagi-SKL` / `SKL`).

### Acceptance Criteria
- Applet compiles in `Containerfile` with `cargo test --release --locked` and zero new unpinned sources.
- All UI strings translated in `system_files/usr/share/tamagi/i18n/{pt,es,fr}.tsv`.
- Verified with `just lint`, `just build`, `just test`, `just test-desktop`, and `just test-iso`.

---

## Idea 2 — Unified Multi-Provider AI Router & Profiles (`~/.config/tamagi/ai.toml` + `tamagi ai profile`)

### Problem
Tamagi `v1.7.3` supports local `llama.cpp` plus multiple CLI coding agents (`opencode`, `qwen`, `hermes`, `gemini`, `codex`, `claude`). Today, switching between a local GGUF model (e.g., `Qwen3-Coder-Next` or `Qwen3.8-27B`) and OpenAI-compatible cloud providers (`GLM-5.3` / Z.ai, `DeepSeek`, `Mistral Devstral`, `Qwen/DashScope`, `Kimi`, `MiniMax`) requires manually editing separate JSON/TOML config files and updating `egress-guard` allowlists.

### Proposal
Introduce a declarative user config `~/.config/tamagi/ai.toml` managed by `tamagi ai profile`:
- **Built-in provider presets:** `local` (`127.0.0.1:9931`), `qwen`, `glm` (Z.ai `GLM-5.3` / `GLM-5.3-Flash`), `deepseek`, `mistral` (Devstral / Codestral), `kimi`, `minimax`, and `custom`.
- **Single-command switching:** `tamagi ai profile use <name>` syncs the active OpenAI-compatible endpoint and model across `tamagi ai ask`, `opencode`, and `tamagi-mcp` without duplicating API keys in plaintext (reads secrets via env/keyring or Landlock-protected `~/.config/tamagi/secrets/`).
- **Scoped `egress-guard` allowlists:** Only enables the active provider's API domain (e.g., `api.z.ai`, `api.deepseek.com`, `api.mistral.ai`, `api.moonshot.ai`) instead of opening all endpoints globally.
- **Hardware-aware local recommendations:** `tamagi ai local recommend` inspects available VRAM/RAM (Vulkan/ROCm/CUDA/CPU) and suggests the best quantized GGUF tier (e.g., 8B–14B for 8 GB VRAM, `Qwen3.8-27B` / `Devstral-24B` for 16–24 GB VRAM, `Qwen3-Coder-Next` 80B-A3B for 48–64 GB RAM/VRAM).

### Image Size & Invariant Impact
- **~0 MB image growth:** Implemented inside the existing static `rust/tamagi` binary + lightweight helper logic in `/usr/libexec/tamagi/`.
- **Zero extra base packages:** Purely declarative user config + existing `llama.cpp` and `egress-guard`.

### Acceptance Criteria
- Unit tests in `rust/tamagi` for `ai.toml` parsing, validation, and profile switching.
- `tests/image.sh` verifies `tamagi ai profile list` and `egress-guard` domain scoping.
- Full `pt/es/fr` i18n coverage; passes `just lint`, `just build`, `just test`.

---

## Idea 3 — Read-Only System Diagnostics MCP Server (`tamagi-linux-mcp`) + `tamagi sys doctor --json`

### Problem
When a user hits a Wi-Fi drop, a slow boot, a `composefs` verification question, or a failed unit on real hardware, they have to run 8+ diagnostic commands manually and paste logs into an AI agent. Meanwhile, `tamagi-mcp` already auto-syncs MCP servers to every installed agent (`opencode`, `qwen`, `gemini`, `hermes`, `claude`), and `ROADMAP-2.0.md` Pillar 1.2 already targets a read-only "Tamagi Lightspeed" diagnostic bridge.

### Proposal
Ship a **strictly read-only** diagnostic MCP endpoint (extending `/usr/libexec/tamagi/mcp-tamagi-os` or adding `/usr/libexec/tamagi/tamagi-linux-mcp`) backed by structured `--json` output from `tamagi-doctor`:
- **Structured JSON telemetry:** Add `--json` to `tamagi-doctor` (matching `tamagi-cfs status --json`) reporting all 14+ health checks (SELinux, `composefs` + `fs-verity`, `bootc status`, failed systemd units, `systemd-analyze` boot time, GPU/Vulkan/Wi-Fi driver status, disk/Btrfs health, Flatpak remotes).
- **Read-only MCP tools exposed to any agent:**
  - `tamagi_doctor` — full structured health snapshot.
  - `tamagi_boot_errors` — filtered `journalctl -b -p err` (redacted of secrets/hostnames).
  - `tamagi_why_file` — provenance of any path via `tamagi-why` (`[composefs + fs-verity]`, sysext, Flatpak, or `/var`).
  - `tamagi_deployments` — `bootc status` + staged rollback availability.
- **Zero idle overhead & strict safety:** Launched on demand over stdio by the MCP client (0 MB RAM when unused), **zero write/exec tools**, and respects Landlock/sandbox boundaries.

### Image Size & Invariant Impact
- **< 50 KB:** Reuses the existing Rust `tamagi-doctor` and `mcp-tamagi-os` infrastructure with no new dependencies or daemons.
- **High user & developer ROI:** Turns any local (`llama.cpp`) or cloud coding agent into a safe, accurate Tamagi system doctor — especially valuable for diagnosing real-hardware reports on laptops and `Tamagi-SKL` labs.

### Acceptance Criteria
- `tamagi sys doctor --json` produces valid, schema-tested JSON inside `tests/image.sh` and `tests/vm_check.py`.
- `mcp-tamagi-os` / `tamagi-linux-mcp` read-only tool calls tested automatically in `tests/image.sh`.
- Confirmed zero write paths and redaction of sensitive fields; passes `just lint`, `just build`, `just test`, `just test-iso`.

---

## Summary Comparison

| # | Idea | User Impact | Image Size Delta | Aligns With |
|---|---|---|---|---|
| **1** | `libcosmic` Panel Applet + drop GTK4/libadwaita | 1-click DNS, live AI/update status, 100% native COSMIC | **Smaller** (removes GTK4/libadwaita) | `docs/arquitetura-recomendacoes.md` Phase 2 |
| **2** | `tamagi ai profile` (`ai.toml` multi-provider router) | 1-command switch Local ↔ GLM-5.3 / Qwen / DeepSeek / Mistral | **~0 MB** | `ROADMAP-2.0.md` Pillar 1.1 |
| **3** | Read-only `tamagi-linux-mcp` + `doctor --json` | Instant AI troubleshooting on real hardware with zero write risk | **< 50 KB** | `ROADMAP-2.0.md` Pillar 1.2 |

> **Owner decision gate:** Approve 1, 2, or all 3 items (and preferred order) before opening implementation commits on `feat/v1.7.4`.
