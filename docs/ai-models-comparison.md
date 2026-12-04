# AI Model Families Comparison (Late 2026) — Qwen vs. Mistral vs. GLM-5.3 vs. DeepSeek vs. Others

**Last updated:** 2026-12-03  
**Purpose:** Objective, all-parameter comparison of the major open-weights and frontier coding model families ("all parents") for two concrete decisions in Tamagi OS:
1. **Developing Tamagi OS itself** (replacing the retired Claude CTO workflow with the best active coding/agentic models).
2. **Running AI on `Tamagi-DxAI`** (both **local offline** via `llama.cpp` Vulkan/CPU and **cloud API** via `opencode`, `qwen`, `hermes`, `gemini`, `codex`).

---

## 1. Master Comparison Matrix (All Parameters)

| Model Family (Parent) | Flagship / Best Coding Variants (2026) | Architecture (Total / Active Params) | Context Window | License / Weights | SWE-bench / Agentic Coding Strength | Local `llama.cpp` Friendliness (Consumer GPU/RAM) | Best Superpower |
|---|---|---|---|---|---|---|---|
| **Qwen** *(Alibaba)* | `Qwen3-Coder-Next`, `Qwen3.5-397B-A17B`, `Qwen3.8-27B` (dense), `Qwen4-Max` | **80B / 3B active** (`Coder-Next`), **27B dense** (`3.8-27B`), **397B / 17B** (`3.5`) | **256K** | **Apache 2.0** (open weights) | **Elite** (`~70.6%` SWE-bench Verified on 80B-A3B; `~77.2%` on 27B/3.5 tier) | **#1 Best overall** — 27B dense fits 24 GB VRAM; 80B-A3B runs fast on 48–64 GB RAM/VRAM | Best all-around open coding family (local + cloud + native `qwen-code` CLI & MCP) |
| **GLM** *(Zhipu / Z.ai)* | `GLM-5.3` (Aug 2026), `GLM-5.3-Flash` | **744B / ~40B active** (`5.3`), **320B / 18B active** (`5.3-Flash`, sparse+linear hybrid) | **1M** (128K output) | **MIT** (open weights) | **Open SOTA on Terminal & Security** (Terminal Bench 3.0: `28.3`, FrontierSWE: `78.1`, CyberGym: `84.5%`) | **Cloud / Server only** (too large for consumer desktop VRAM; Flash needs server-class RAM) | Long-horizon terminal/agentic workflows, 1M context, cybersecurity/auditing, configurable reasoning (`low`/`high`/`max`) |
| **DeepSeek** *(DeepSeek AI)* | `DeepSeek-V3.2` / `V4` / `R2` (`deepseek-reasoner` & `deepseek-chat`) | Large MoE + **DeepSeek Sparse Attention (DSA)** | **128K – 256K+** | **MIT** (open weights) | **Elite logic & algorithms** (top-tier math, Rust/C/systems debugging, low API cost) | **Cloud / High-RAM server** (distills exist for local, full MoE is server-scale) | Deep backend reasoning, complex systems debugging, best cloud cost-to-intelligence ratio |
| **Mistral** *(Mistral AI)* | `Devstral` / `Devstral 2` (24B+), `Codestral`, `Mistral Large 3` (675B/41B) | **24B dense** (`Devstral-Small`), **22B** (`Codestral`), **675B / 41B MoE** (`Large 3`) | **128K – 256K** | **Apache 2.0** (`Large 3`, `Devstral`) | **Strong mid-size agent** (`Devstral` built with OpenHands/Vibe CLI; `Large 3` ~92% HumanEval) | **#2 Best local** (`22B–24B` fits cleanly on 16–24 GB VRAM with great speed) | European/GDPR privacy posture, ultra-fast IDE autocomplete (FIM via Codestral), clean 24B local agent |
| **Kimi** *(Moonshot AI)* | `Kimi K2.5` / `K2.6` / `K3.1 Pro` | Large native multimodal MoE | **256K+** | Open weights (K2.x) / API | **Elite frontend & multi-agent swarms** (native vision-to-code + long agent loops) | **Cloud / Server only** | Best visual/UI-to-code (screenshots/mockups → UI) and multi-agent orchestration |
| **MiniMax** *(MiniMax)* | `MiniMax M2` / `M2.7` / `M3.1 Flash` | Ultra-sparse MoE (**~230B / ~10B active**) | **128K – 256K** | Open weights / API | **Very fast IDE agent** (tuned for OpenCode, Cline, Roo, Cursor, Claude Code) | **Cloud / High-RAM** (fast on unified memory) | Highest speed-per-dollar for daily interactive coding loops |
| **Gemini** *(Google)* | `Gemini 3 / 4` (via `gemini` CLI & Antigravity `agy`) | Frontier proprietary multimodal | **1M – 2M** | Proprietary (API / CLI) | **Frontier** (repo-wide context, multimodal UI review, planning + coding) | **Cloud only** | Huge native context, multimodal screenshot/UI verification, product + engineering continuity |
| **OpenAI Codex** | `Codex` CLI / GPT-5 series | Frontier proprietary | **256K – 1M** | Proprietary (API / CLI) | **Frontier** (strong autonomous repo editing & tool use) | **Cloud only** | Reliable autonomous refactoring and strict spec following |

---

## 2. Head-to-Head Analysis (What Actually Matters for Tamagi)

### A. Qwen vs. Mistral — **Local `llama.cpp` on `Tamagi-DxAI`**
- **Winner for local coding: `Qwen` (`Qwen3.8-27B` / `Qwen3-Coder-Next` 80B-A3B).**
  - On a typical developer machine (16–24 GB VRAM or 32–64 GB RAM with Vulkan), Qwen gives noticeably higher real-world SWE-bench and multi-file tool-calling reliability than Mistral's 24B tier, and already has first-class integration in Tamagi (`qwen` / `qwen-code` + `tamagi-mcp` auto-sync).
- **Where `Mistral` wins:**
  - **FIM / IDE tab-autocomplete (`Codestral`)** is faster and lighter (~90 tok/s).
  - **EU/GDPR compliance** (important if Tamagi-SKL or enterprise users require a European vendor).
  - **`Devstral`** is a strong 24B fallback for `llama.cpp` when you want Apache 2.0 weights with low latency.

### B. GLM-5.3 vs. DeepSeek — **Heavy Cloud Open-Weights Agents**
- **Winner for OS/terminal/agentic engineering: `GLM-5.3` (Z.ai).**
  - Released August 2026 under MIT, **GLM-5.3** was specifically post-trained for **long-horizon terminal tasks** (`Terminal Bench 3.0: 28.3`, open SOTA), **1M context**, and **security/vulnerability auditing** (`CyberGym: 84.5%`). For an OS project like Tamagi (bash scripts, `Containerfile`, `systemd`, `bootc`, `composefs`, SELinux, Rust CLI), strong terminal/agentic execution + 1M context is a direct match.
  - **`GLM-5.3-Flash`** (320B/18B active) gives much cheaper/faster daily runs while keeping strong tool use.
- **Where `DeepSeek` wins:**
  - **Pure algorithmic logic, Rust borrow-checker/architecture puzzles, and lowest API cost** (`deepseek-reasoner` + `deepseek-chat`). When you don't need 1M context or heavy terminal loops and just want sharp reasoning at minimal cost, DeepSeek is unbeatable.

### C. Kimi & MiniMax — **Specialists**
- **Pick `Kimi` (`K2.5` / `K3`)** when working on **visual UI** (e.g., `tamagi-welcome` Material 3 Expressive screens, COSMIC theming, infographics, comparing `output/installer-shots/*.png`).
- **Pick `MiniMax` (`M2.7` / `M3.1 Flash`)** when you want an **ultra-fast, ultra-cheap daily driver** inside `opencode` for rapid edits and boilerplate.

---

## 3. Clear Recommendation ("What's Best Overall?")

There is no single winner across all hardware and budgets — the winning setup for **Tamagi OS** is a **3-tier stack**:

| Tier | Role | Recommended Model | Why |
|---|---|---|---|
| **1. Local Offline (`llama.cpp` Vulkan on Tamagi-DxAI)** | 100% private, offline coding & `tamagi ai ask` | **Qwen** (`Qwen3.8-27B` for 16–24 GB VRAM; `Qwen3-Coder-Next` 80B-A3B for 48–64 GB; `Mistral Devstral-24B` as EU/lightweight alternative) | Highest open coding accuracy per GB of RAM/VRAM, Apache 2.0, native `llama.cpp` GGUF support |
| **2. Open-Weights Cloud Agent (`opencode` / `hermes`)** | Heavy terminal/OS tasks, security audits, long-horizon fixes | **GLM-5.3** (heavy tasks / 1M context / security) + **DeepSeek** (cheap daily reasoning) or **MiniMax M2.7/M3.1** (ultra-fast cheap edits) | Best open-weights agentic terminal performance (MIT license) without proprietary lock-in |
| **3. Primary Repo Development (Tamagi OS Core)** | Architecture, Rust/OS code, docs, multimodal UI verification | **Gemini / Antigravity (`agy`)** + **GLM-5.3 / Qwen** via `opencode` | Replaces the retired Claude CTO role with native 1M+ context, multimodal screenshot checks, and open-weights fallback |

> **Actionable takeaway for Tamagi 1.7.4:** Implement **Idea 2 (`tamagi ai profile` / `ai.toml`)** from [`docs/tamagi-1.7.4-ideas.md`](./tamagi-1.7.4-ideas.md) so every user can switch cleanly between `local` (Qwen/Devstral), `glm` (`GLM-5.3`), `deepseek`, `qwen`, `mistral`, `kimi`, and `minimax` in one command.

---

## 4. How AI Agents Improve Tamagi OS (Practical Workflows)

Agents help Tamagi in two distinct places: **building the OS** (this repository) and **running on the OS** (`Tamagi-DxAI`). The model choice above matters less than the workflow around it.

### A. Building Tamagi (developer side)

| Workflow | How the agent is used | Guardrail that makes it safe |
|---|---|---|
| **Role split & handoff** | Product/research agent drafts proposals in `docs/`; engineering agent implements on a feature branch; coordination lives in [`AGENT-HANDOFF.md`](../AGENT-HANDOFF.md) | Owner approves every proposal before it becomes code ([`AGENTS.md`](../AGENTS.md)) |
| **Validation discipline** | Agent runs the narrowest check that exercises its change (`just lint` → `just build` → `just test` → …) and reports exact pass/fail/not-run | [`docs/validation.md`](./validation.md): never green from a build alone |
| **Fast Rust iteration** | `just dev` / `just dev-test`: Podman on the host, Cargo inside `dev/Containerfile` with persistent `/cargo` + `/target` volumes — same toolchain as the image build, no host RPMs | Repo stays clean; no `podman` inside `bwrap` |
| **Art & i18n generation** | Agent regenerates crest wallpapers (`just dev-wallpapers <name>`), infographics, and `pt/es/fr` translations | `just lint` fails on missing i18n; tests pin wallpaper counts/formats |
| **Parallel experiments** | Two agents on separate Btrfs CoW shadows of the repo (`tamagi ai run --shadow --name a1 …`), compared before `apply` | Shadow is disposable; Egress Guard limits network per agent |
| **Hardware/VM bug triage** | Agent reads structured diagnostics via the read-only MCP (`mcp-tamagi-os`: `tamagi_doctor`, `tamagi_boot_errors` with secret redaction, `tamagi_deployments`, `tamagi_why`) instead of raw log dumps | Zero write/exec tools; Landlock protects secrets |

**Concrete loop:** a user reports a Wi-Fi drop on real hardware → the agent pulls `tamagi_doctor` + `tamagi_boot_errors` over MCP → proposes a fix on a shadow clone → owner reviews → `apply` → validation chain → commit on the feature branch. The agent never touches `main`, signing, or upstream repos.

### B. Running on Tamagi (user side)

- **`tamagi ai ask`** — 100% offline answers via local `llama.cpp` (Vulkan), no account, no network.
- **`tamagi-mcp` auto-sync** — every installed agent (`opencode`, `qwen`, `gemini`, `hermes`, `claude`, `codex`) automatically gets the read-only Tamagi diagnostics MCP, turning any of them into a safe system doctor.
- **`tamagi ai profile`** (1.7.4) — one command switches the active provider (`local`/`glm`/`deepseek`/`qwen`/`mistral`/`kimi`/`minimax`) and scopes the `egress-guard` allowlist to that provider only.
- **On-demand agents** — `tamagi ai agents install <name>` keeps the base image at 0 MB of agent bloat; each agent runs jailed (`agent-jail`, Landlock, Egress Guard) with optional shadow workspaces.

---

## 5. Recommended Setup for the Owner's Workstation

The development machine runs **Tamagi-DxAI 1.7.3** itself. Inventory and recommendation:

| Agent | State | Role in the recommended stack |
|---|---|---|
| **Qwen Code** (`qwen` / `qwen-code`) | Installed | Daily driver: open-weights family, native MCP sync, local + cloud |
| **OpenCode** (`opencode`) | Installed | Heavy terminal/OS tasks with **GLM-5.3** (1M context, security) or **DeepSeek** (cheap reasoning) via `tamagi ai profile` |
| **Gemini CLI** (`gemini`) | Installed (0.72.0, `~/.local/bin/gemini`); run `gemini` once for Google login | Primary repo agent: 1M+ context, multimodal screenshot/UI verification (installer shots, wallpapers, infographics) |
| **Hermes** (`hermes`) | Installed | Self-improving local agent, Nous Research |
| **Codex** (`codex`) | Optional: `tamagi ai agents install codex` | Autonomous refactoring fallback |
| **Claude Code** (`claude`) | Legacy (retired as CTO since v1.3) | Kept only as a user-facing catalog option; project coordination no longer depends on it |

**Setup steps (Gemini CLI):**
1. `tamagi ai agents install gemini` — the shipped bootstrapper installs `@google/gemini-cli` via `mise` into `~/.local/bin` (checksum/registry handled by `agent-manager`).
2. Run `gemini` once and complete the Google login (interactive; the agent cannot do this step for you).
3. `tamagi-mcp` syncs the Tamagi diagnostics MCP into `~/.gemini/settings.json` automatically.

**Why this stack:** Gemini for repo-wide planning + multimodal checks, Qwen for everyday open-weights coding, OpenCode+GLM/DeepSeek for long terminal sessions and audits — no single-vendor lock-in, and every piece is already integrated with Tamagi's jail, Egress Guard, and MCP sync.
