# AGENT-HANDOFF.md — Current State & Active Workboard (v1.7.4 → v1.7.5)

*Model-agnostic coordination document for Tamagi's active AI stack (**Local LLM (`llama.cpp`), Antigravity / Gemini, and Qwen**). Replaces the retired `claude-serve.md` (which was frozen at v1.3).*

**Owner (final word):** Wes  
**Active branch:** `feat/v1.7.5` (branched from `v1.7.4`, `d2df1f3`; plan in [`docs/tamagi-1.7.5-plan.md`](./docs/tamagi-1.7.5-plan.md)). §2 below is the finished `v1.7.4` record.  
**Last updated:** 2026-12-06

---

## 1. Current Baseline (`v1.7.3`)

Shipped on `main` (tag `v1.7.3`, commits `fe1c257`, `413b23f`, `f5bb504`):
- **Base & Kernel:** `quay.io/fedora/fedora-bootc:45` + **official Fedora stock kernel** (`KERNEL_FLAVOR=main`) + `v4l2loopback` built via RPM Fusion Free (`akmod-v4l2loopback`), with Universal Blue residues removed.
- **Unified CLI (`/usr/libexec/tamagi`):** 33 internal `tamagi-*` scripts plus `tamagi-doctor` and `tamagi-why` moved out of `/usr/bin/`, leaving a clean public surface (`tamagi`, `tamagi-layer`, `skl`) with single-Tab bash completion.
- **Rust `pop-launcher` Plugin:** Replaced the 944-line resident Python/GTK4 `tamagi-menu` daemon with static Rust `tamagi-launcher-plugin` (`/usr/lib/pop-launcher/plugins/tamagi/plugin.ron`), keeping the COSMIC panel + `cosmic-ext-classic-menu` Start button.
- **SKL Chromebook UX:** Passwordless `student` login fixed after reboot (`passwd -d`, `nopasswdlogin` + PAM, Chromium `--password-store=basic`, `restorecon`), Google Classroom & Drive WebApps, maximized browser + bookmark bar.
- **Docs:** Added [`fordeveloper.md`](./fordeveloper.md) and [`docs/arquitetura-recomendacoes.md`](./docs/arquitetura-recomendacoes.md).

---

## 2. Active `v1.7.4` Work (Branch `feat/v1.7.4`)

Full specs in [`docs/tamagi-1.7.4-ideas.md`](./docs/tamagi-1.7.4-ideas.md):
1. **[Pending owner approval]** **Native `libcosmic` Panel Applet (`cosmic-ext-tamagi-applet`)** — 2-click DNS switcher + live `bootc`/`llama.cpp`/agent status in the COSMIC bar, allowing removal of `gtk4`/`libadwaita` from the base image.
2. **[Implemented on `feat/v1.7.4`, validated 2026-12-03 (full chain + 1.7.4 bump re-run)]** **Multi-Provider AI Router (`~/.config/tamagi/ai.toml` + `tamagi ai profile`)** — `/usr/libexec/tamagi/ai-profile` (`local`, `glm`, `deepseek`, `qwen`, `mistral`, `kimi`, `minimax`, `set-custom`), OpenCode `{env:...}` sync, `agent-local` Bearer token support, and `egress-guard` domain allowlisting.
3. **[Implemented on `feat/v1.7.4`, validated 2026-12-03 (full chain + 1.7.4 bump re-run)]** **Read-Only System Diagnostics MCP (`mcp-tamagi-os` v1.7.4)** — expanded to 7 strictly read-only tools (`tamagi_boot_errors` with secret redaction, `tamagi_deployments`, and `tamagi_ai_profile` alongside `tamagi_doctor`, `tamagi_composefs`, `tamagi_why`, and `tamagi_layers`).
4. **[Implemented on `feat/v1.7.4`, validated 2026-12-03 (full chain + 1.7.4 bump re-run)]** **3 new illustrated crest wallpapers** — `yu` 勇 (courage, crimson), `chi` 智 (wisdom, indigo), `meiyo` 名誉 (honour, gold) added to `tools/art-wallpapers.py` and generated into `system_files/usr/share/backgrounds/tamagi/art/` (13 total, 2560×1440 JPEG). `tests/image.sh` and `README.md` counts updated. Regenerate with `just dev-wallpapers <name>`.
5. **[Implemented on `feat/v1.7.4`]** **Development container** — `dev/Containerfile` + `just dev-build` / `just dev` / `just dev-test` / `just dev-wallpapers`: Podman runs on the host (outside any sandbox), Cargo inside the image with persistent `/cargo` + `/target` volumes; toolchain mirrors the `rustdesk`/`tamagitools` stages plus ShellCheck and the wallpaper generators.
6. **[Done on owner workstation]** **Gemini CLI 0.72.0 installed** via `tamagi ai agents install gemini` (`~/.local/bin/gemini`); recommended as primary repo agent (see [`docs/ai-models-comparison.md`](./docs/ai-models-comparison.md) §5). Remaining user step: run `gemini` once for the interactive Google login. Qwen Code + OpenCode (GLM-5.3/DeepSeek via `tamagi ai profile`) stay as the open-weights daily stack.
8. **[Done on `feat/v1.7.4`, validated]** **English-only repository text** (owner decision 2026-12-03) — all Portuguese developer text translated to English: Justfile/Containerfile/build comments and logs, CI workflow, test labels and result lines, CLI/config/installer comments and messages, docs (incl. diagrams), package lists, udev/polkit rules, service `Description=`. User-facing strings stay English source with `pt/es/fr` i18n tables, `keys.{pt,es,fr}.txt`, `.desktop` `Comment[pt]`, and Python `MSG_pt/es/fr` pairs preserved. Test output format now `Result: N ok, N failure(s)` / `RESULT: ok` / `N strings + actions.toml, N problem(s)`. Boot-check report protocol anglicized consistently (`FAILED:`/`== Health checks ==`, report grep + `tests/iso.sh` injection + `tests/image.sh` updated together). `tests/image.sh` runs in `TAMAGI_LANG=pt`, so its PT greps are intentional i18n assertions and were kept. Historical quoted outputs in `RETURN.md` and 1.7.1 media left as-is. Validated: `just lint` (963 strings, 0 problems), `just build` (8 cargo suites ok, bootc lint 13 passed/1 skipped), `just test` (**441 ok, 0 failure(s)**).
9. **[Fixed on `feat/v1.7.4`]** **`chromium` catalog line restored** — `welcome` offers Chromium (`BROWSERS`) and `tamagi-browser` installs it, but `catalog.tsv` had lost the line (the `pt/es/fr` translations were still there). The image build skips `browsers_are_in_the_catalog` (it copies only `welcome/`); `just dev-test` mounts the whole repo and exposed it. Line re-added; no i18n change needed.
10. **[Implemented on `feat/v1.7.4`, owner-approved 2026-12-03]** **Offline AI recovery assistant (`tamagi ai heal`)** — `/usr/libexec/tamagi/ai-heal` (Python stdlib): collects read-only diagnostics (doctor, composefs, bootc deployments, failed units, redacted boot errors, layers, quarantine) confined by Landlock (`sandbox --mode leitura`), asks the **local** llama.cpp model (127.0.0.1 only, never cloud) for a diagnosis + recovery plan, and executes only allowlisted actions (`rollback`, `update`, `doctor-fix`, `unquarantine`, `layer-remove <name>`), each after explicit confirmation. `--plan` prints the plan as JSON; `--self-test` validates the allowlist offline. Menu action `ai.heal`; checks in `tests/image.sh`.
11. **[Implemented on `feat/v1.7.4`, owner-approved 2026-12-03]** **AI scheduler autopilot + NPU detection** — `tamagi perf autopilot on|off|status`: `tamagi-ai-autopilot.timer` (30 s) samples llama-server CPU time and coding-agent processes; while AI runs it switches to the `ai` profile (`throughput-performance` + `scx_rustland` via `perf-helper`), and restores the previous profile after two idle samples (manual profile changes become the new restore target). `tamagi-perf status/--json` now report NPUs via the kernel DRM accel subsystem (`amdxdna`/`ivpu`/`qaic`). Menu action `system.ai_autopilot`; units + checks in `tests/image.sh`.
12. **[Done on `feat/v1.7.4`]** **English-only sweep completed** — the 2026-12-03 sweep had missed `scx-launch`, `packages.txt`, `packages-skl.txt` and ~20 libexec scripts (`update-changes`, `agent-local`, `tamagi-snap`, `tamagi-rewind`, `tamagi-capture`, `tamagi-browser`, `tamagi-antigravity`, `tamagi-theme`, `tamagi-harden`, `lark-setup`, `isolate-window`, `tamagi-lang`, `sniffnet-setup`, `home-snapshots`, …). Translated by a background agent; Python scripts keep their inline `pt/en/es/fr` MSG dicts, shell edits were comments/existing keys. `tests/i18n-strings.py`: **969 strings + actions.toml, 0 problem(s)** (after adding `isolate-window` to the checker's script list, which had let the new `code` key slip through). CLI interface names (`sandbox --mode leitura`, `--curto`, …) intentionally unchanged (tests reference them).

13. **[Done on `feat/v1.7.4`, validated]** **Version bump to `1.7.4`** (codename `Kazunobu M` kept; SKL fork stays `0.1 Semente`) — `Containerfile`, `tests/image.sh`, `README.md`. Full `qwen_work.md` Task 1 chain green (run 2): `just test` **445 ok, 0 failure(s)**, SKL + fork **409 ok** each, desktop/installer-ui/ISO/preserve-home/TPM all `RESULT: ok`; Task 3 re-run on the 1.7.4 image green (ISO SHA-256 `738200e7…`). Two root-cause fixes along the way: `ai-autopilot`/`ai-heal` exec bits (repo mode 644 → 755) and agent-local's localized reply-language instruction restored as a `REPLY_INSTRUCTION` dict (the sweep had anglicized it, breaking the PT-mode assertion). Not run this session: `just test-iso-skl`, `just test-iso-skl-fork`, hardware tests. `just test-upgrade` passed on 2026-12-04 (34 ok, 0 failure(s)) after fixing stale pre-1.7.3 bare CLI names (`tamagi-update`, `tamagi-boot-report`, `tamagi-doctor`) in `tests/vm_upgrade.py`, the `ai-heal` allowlist and user-facing hints — the v1.7.3 unification moved them behind `tamagi update …` / `tamagi sys …`; `tests/image.sh` had hidden this by prepending libexec to PATH. Full table in [`RETURN.md`](./RETURN.md). **Committed on `feat/v1.7.4`; owner approved the local merge to `main` on 2026-12-04 (no push), executed in the same session.**

### Kernel decision for AI workloads (2026-12-03, goal "best version of Tamagi")

**Keep the official Fedora stock kernel (`KERNEL_FLAVOR=main`).** Verified inside the built image (`7.3.6-300.fc45.x86_64` config): `CONFIG_SCHED_CLASS_EXT=y` (BPF schedulers, `scx_rustland`/`scx_rusty` shipped), `CONFIG_DRM_ACCEL=y` with `AMDXDNA=m`/`IVPU=m`/`QAIC=m` (Ryzen AI / Intel NPU), `HSA_AMD=y`+`SVM=y` (ROCm), `PREEMPT_LAZY`+`PREEMPT_DYNAMIC`, `CONFIG_RUST=y`. No third-party kernel is needed or allowed (AGENTS.md invariant; XanMod previously rejected). The AI gains are userspace: item 11 (autopilot + NPU detection) and the shipped Vulkan llama.cpp stack.

### `bootc` / `updates-testing` check (qwen_work.md Task 2, 2026-12-03)

Fedora 45 stable `updates` = **bootc 1.17.1-1.fc45**; `updates-testing` = **1.17.5-1.fc45**. Stable is below the required 1.17.5 → `build_files/05-latest.sh` **unchanged** (keep `--enablerepo=updates-testing` for bootc only). Re-check when Fedora promotes 1.17.5+ to stable.

---

## 3. Reference Documents

| Document | Purpose |
|---|---|
| [`AGENTS.md`](./AGENTS.md) | Non-negotiable safety rules, architecture invariants, and human decision gates |
| [`RETURN.md`](./RETURN.md) | Build artifacts, validation history, and strategic notes |
| [`docs/validation.md`](./docs/validation.md) | Required validation chain (`just lint` → `just test-iso`) and reporting rules |
| [`docs/tamagi-1.7.4-ideas.md`](./docs/tamagi-1.7.4-ideas.md) | Detailed proposals for Tamagi `1.7.4` |
| [`docs/tamagi-1.7.5-plan.md`](./docs/tamagi-1.7.5-plan.md) | 1.7.5 plan: RAM reduction + AMD CPU/GPU improvements (proposal) |
| [`docs/tamagi-radical-architecture-rfc.md`](./docs/tamagi-radical-architecture-rfc.md) | Base/kernel/desktop/encryption/launcher RFC, owner gates 1–6, and the BUG-01…33 audit with fix status |
| [`docs/local-llm-work-ornith-gemma4.md`](./docs/local-llm-work-ornith-gemma4.md) | Open task queues for the local models: Ornith-1.5-9B (code) and the Gemma 4 family (vision, translations, MTP, catalog) |
| [`docs/ai-models-comparison.md`](./docs/ai-models-comparison.md) | 2026 comparison of Qwen, Mistral, GLM-5.3, DeepSeek, Kimi, MiniMax, Gemini, Codex |
| [`docs/arquitetura-recomendacoes.md`](./docs/arquitetura-recomendacoes.md) | Architecture audit and pending cleanups (`updates-testing`, Phase 2 applet) |
| [`ROADMAP-2.0.md`](./ROADMAP-2.0.md) | Long-term plan for Tamagi `2.0` ("Tachico B") |
| [`fordeveloper.md`](./fordeveloper.md) | Quick developer orientation guide |

---

## 4. Next: `1.7.5` (proposal, branch `feat/v1.7.5`)

[`docs/tamagi-1.7.5-plan.md`](./docs/tamagi-1.7.5-plan.md) — owner goals: lower RAM
consumption (explicit zram config, KV-cache q8_0 + smaller default ctx, sooner
idle unload, libcosmic applet/gtk4 removal, MemoryHigh) and AMD CPU/GPU
improvements (amd_pstate active + per-profile EPP, amd_prefcore, scx_lavd,
opt-in amdgpu GTT tuning, ROCm via catalog). Baseline measurement first
(`tests/ram.sh` + doctor `mem` section); gated items need owner approval.
`v1.7.4` shipped: merge `d2df1f3` pushed, CI run `47295588185` success (recorded
in [`RETURN.md`](./RETURN.md)).

**Working tree of `feat/v1.7.5` (uncommitted):** audit fixes BUG-01…29 from the
[RFC §7](./docs/tamagi-radical-architecture-rfc.md). Green:
- `just lint` (981 strings, 0 problems);
- `just dev-test` (8 suites, 131 tests);
- `just build` + `just test` (**445 ok, 0 failure(s)**; bootc lint 13 passed);
- `just build-skl` + `just test-skl` (**409 ok, 0 failure(s)**).

Also green: `test-desktop`, `test-installer-ui`, `build-iso`, `test-iso`, `test-preserve-home`.

**Full chain on `bb339e3` (2026-12-06, base kernel 7.3.7):** `lint → build → test` (445 ok) `→ build-skl → test-skl` (409 ok) `→ build-iso` (5.9 GiB, `6b3ed884…a089`) `→ test-iso → test-iso-skl`, all green. BUG-27, the single SKL image, the BUG-30/31 jail tunnel and llama.cpp `v1.1.1` are now validated in a real build.

Also green on this ISO: `test-upgrade` (update staged, atomic switch on reboot, bad image rolls back) and `test-preserve-home`.

Commit only with the owner's agreement. Open owner decisions: RFC §9 gates 1–6 + the CJK
font question (BUG-18).

**Approved 2026-12-06 and implemented:** Tamagi Launcher.
- Standalone crate `rust/tamagi-launcher/`, prefix-free matches, `ia <question>` → `tamagi ai ask --local`; see the [RFC §5–6](./docs/tamagi-radical-architecture-rfc.md).
- Published on 2026-12-06 as the GitHub pre-release `tamagi-launcher-v1.1.0` (static x86_64 tarball + SHA256SUMS), built from `b71af14`.

## 5. Handoff Rules

1. **Before editing code:** Read `AGENTS.md`, check this file for owner-approved scope, and inspect the actual executable files (`Containerfile`, `build_files/`, `Justfile`, `tests/`).
2. **Before claiming work is done:** Run the required checks from [`docs/validation.md`](./docs/validation.md) and report exact pass/fail/not-run status.
3. **Never commit or push to `main`:** Always work on a feature branch (currently `feat/v1.7.5`) and wait for owner approval before committing or releasing.
