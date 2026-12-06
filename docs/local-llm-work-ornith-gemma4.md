# Local LLM workboard — `Ornith-1.5-9B-Q4_K_M` + the Gemma 4 family

Two tracks. **Track O (Ornith):** code fixes in Bash, Python and Rust. **Track G (Gemma 4):** multimodal, multilingual and catalog work. Each model gets the jobs it is strongest at.

**Branch:** `feat/v1.7.5`. Work runs in a Btrfs CoW shadow; the owner applies it after review (`AGENTS.md`).
**Architecture context:** [`tamagi-radical-architecture-rfc.md`](./tamagi-radical-architecture-rfc.md).
Its §7 lists which audit items are already fixed. **This queue holds only what is still open.**

Rules for the model:
- Read [`AGENTS.md`](../AGENTS.md) and [`validation.md`](./validation.md) first.
- **English** in code, comments, tests and docs. Every user-facing string needs its line in `system_files/usr/share/tamagi/i18n/{pt,es,fr}.tsv`.
- **Read only the listed line ranges.** Never paste a 1,000-line file into the context.
- Never run `podman`, `distrobox` or `just build`/`test` from inside the jail. The host runs them after `tamagi ai shadow diff`.

---

## 0. Provisioning (verified values)

| Item | Value | Source |
|---|---|---|
| Weights | `bartowski/Ornith-1.5-9B-GGUF` → `Ornith-1.5-9B-Q4_K_M.gguf`, **5.91 GB** | Hub listing |
| Vision projector | `mmproj-Ornith-1.5-9B-f16.gguf`, 0.92 GB (auto-downloaded by `tamagi ai pull`) | Hub listing |
| Architecture | Qwen3.5 hybrid: 32 layers, 8 full-attention (4 KV heads × 256), 24 linear-attention; 262,144 native context | `config.json` |
| Type | reasoning model (`<think>` blocks), tool calls in `<tool_call>` | model card |
| Sampling, precise coding | `temperature 0.6, top_p 0.95, top_k 20, min_p 0, presence_penalty 0` | model card |
| Sampling, general | `temperature 1.0, top_p 0.95, top_k 20, min_p 0, presence_penalty 1.5` | model card |
| Speculative decoding | **off** (hybrid/recurrent layers; bartowski: "Speculative decoding: no") | GGUF card |

**Memory math** (why 32K context is cheap here):
- KV per token = 2 (K, V) × 8 layers × 4 heads × 256 dims = 16,384 values. That is ≈ 32 KiB at f16, or ≈ 17 KiB at q8_0.
- 32,768 tokens × 17 KiB ≈ **0.55 GB** at q8_0; 65,536 ≈ 1.1 GB.
- On an 8 GB GPU: 5.5 GiB weights + 0.55 GB KV + compute buffers fits. Keep the projector in system RAM.

```bash
tamagi ai pull bartowski/Ornith-1.5-9B-GGUF:Q4_K_M   # also fetches + registers the mmproj
tamagi ai use Ornith-1.5-9B-Q4_K_M
```

Then add the coding settings to the model's section in `~/.config/tamagi/llama-presets.ini`. The `mmproj` line is already written by `pull`; keys are `llama-server` long options without the dashes.

```ini
[Ornith-1.5-9B-Q4_K_M]
ctx-size = 32768
temp = 0.6
top-p = 0.95
top-k = 20
min-p = 0.0
reasoning-budget = 4096
no-mmproj-offload = true
```

`reasoning-budget` is a Tamagi choice rather than a card value: it caps `<think>` length on long agent loops. It is `-1` (unlimited) by default, and 0 ends thinking immediately.

Run the agent in a shadow (it edits a CoW copy; you review the diff before applying):

```bash
# Tamagi 1.7.4 (installed today): --offline cannot reach the local model (BUG-30),
# so use the host network inside the shadow:
tamagi ai run --host --full-net --shadow --shadow-id ornith-sprint opencode
# From the 1.7.5 image on: no internet, local model only
tamagi ai run --host --offline --shadow --shadow-id ornith-sprint opencode
```

---

## Task O1 — Lint gate against bare internal helpers (BUG-17, remaining part)

- **Read only:**
  - `Justfile` lines `101–117` (the `lint` recipe);
  - `system_files/usr/share/tamagi/actions.toml`: `grep -n 'command = ' | head -40` for the shape.
- **Change:** in the `lint` recipe, after the existing `! grep -rnE "tamagi (agents|devbox|db) "` line, add a gate that fails when `actions.toml` `command =` lines call a retired bare helper:
  ```bash
  && ! grep -nE "^command = .*[^/[:alnum:]_-]tamagi-(try|devbox|db|doctor|update|perf|boot-report|snap|setup)([^[:alnum:]_-]|$)" system_files/usr/share/tamagi/actions.toml \
  ```
  The recipe body is inside single quotes (`bash -c '…'`), so the pattern uses double quotes and no quote characters inside. `$` before `)` is literal to bash there.
  - Paths like `/usr/libexec/tamagi/tamagi-…` must stay allowed: the `[^/…]` guard does that.
  - Do **not** write `(^|[^/…])`: GNU grep then matches libexec paths too (verified).
  - Expected: 0 hits on the current tree, 3 hits on `git show HEAD:system_files/usr/share/tamagi/actions.toml` (the BUG-10 lines).
- **Verify:**
  ```bash
  R='^command = .*[^/[:alnum:]_-]tamagi-(try|devbox|db|doctor|update|perf|boot-report|snap|setup)([^[:alnum:]_-]|$)'
  grep -nE "$R" system_files/usr/share/tamagi/actions.toml; echo "exit=$? (1 = clean)"
  git show HEAD:system_files/usr/share/tamagi/actions.toml | grep -cE "$R"   # 3
  ```

## Task O2 — `egress-guard --self-test` (BUG-08, remaining part)

- **Read only:**
  - `system_files/usr/libexec/tamagi/egress-guard` lines `100–195` (`explicit_hosts`, `build_allowlist`, `is_public_ip`, `connect_safe_upstream`, `is_allowed`) and `413–470` (`main`);
  - `tests/image.sh` lines `606–617`.
- **Change:**
  1. Add a `--self-test` mode to `main()`. It prints one JSON line `{"ok": true, "checks": N}` and exits 0, or names the failing check and exits 1. No network access.
     - `is_public_ip`: false for `127.0.0.1`, `10.0.0.1`, `172.16.0.1`, `192.168.1.1`, `169.254.169.254`, `::1`, `fe80::1`, `fc00::1`, `::ffff:192.168.1.1`, `0.0.0.0`; true for `1.1.1.1` and `2606:4700:4700::1111`.
     - `is_allowed`: `127.0.0.1:9931` allowed; `1.1.1.1:443` blocked; `api.anthropic.com:22` blocked (port).
     - `build_allowlist("", local_only=True)` contains no default domain; `explicit_hosts("a.lan, b.corp")` == `("a.lan", "b.corp")`.
     - `connect_safe_upstream("localhost", 443)` raises `PermissionError`.
  2. In `tests/image.sh`, inside the existing egress-guard block, add: `"$G" --self-test | jq -e ".ok == true and .checks >= 15" >/dev/null`.
- **Verify:**
  ```bash
  python3 -I system_files/usr/libexec/tamagi/egress-guard --self-test
  find system_files -name __pycache__   # must print nothing (never py_compile inside system_files/)
  ```

## Task O3 — libexec fallback in `welcome` (BUG-06, defense in depth)

- **Read only:** `welcome/src/system.rs` lines `44–80` (`detached`, `find_in_path`) and `110–125` (`spawn_quiet`).
- **Change:** add `fn resolve_program(name: &str) -> PathBuf`.
  - When `name` starts with `tamagi-`, contains no `/`, and `find_in_path(name)` is `None`, return `/usr/libexec/tamagi/<name>` if that file is executable.
  - Otherwise return `PathBuf::from(name)`.
  - Use it in `detached()` (`Command::new(resolve_program(program))`). This mirrors `rust/tamagi/src/state.rs` `which()` L73–87.
  - Add a unit test for the pure part: names containing `/` or not starting with `tamagi-` come back unchanged.
- **Verify (host):** `just dev-test`.

## Task O4 — Scale `--cache-ram` to the machine (1.7.5 RAM goal, plan A2 "next")

- **Read only:** `system_files/usr/libexec/tamagi/ai` lines `117` (`ram_gb`) and `383–403` (`cmd_serve`).
- **Fact:** `llama-server`'s `--cache-ram` defaults to **8192 MiB**. That is host RAM reserved for prompt-cache reuse, too much on 8–16 GB laptops.
- **Change:** in `cmd_serve`, compute a default from `ram_gb`: ≤ 16 → `1024`, ≤ 32 → `2048`, else `4096`.
  - Honour `TAMAGI_AI_CACHE_RAM` (validated `^-?[0-9]+$`) as an override, and pass `--cache-ram "$value"`.
  - Add one line to the `help` text near the other `TAMAGI_AI_*` variables, if such a list exists in the lines you read.
- **Verify:** `bash -n system_files/usr/libexec/tamagi/ai && shellcheck -S warning system_files/usr/libexec/tamagi/ai`.

## Task O5 — `ornith` preset (only after owner Gate 6)

- **Read only:**
  - `system_files/usr/share/tamagi/ai/presets.tsv` lines `1` and `14–16`;
  - `tests/image.sh` line `366`.
- **Change:**
  1. Insert after `qwen35-9b`:
     `ornith	bartowski/Ornith-1.5-9B-GGUF	Ornith-1.5-9B-Q4_K_M.gguf	5.5	32768	code	Ornith 1.5 9B — agente de código e raciocínio (8 GB VRAM)	Ornith 1.5 9B — coding & reasoning agent (8 GB VRAM)`.
     Fields are TAB-separated; the size column is GiB like its neighbours (5.91 GB = 5.5 GiB).
  2. Update the regex and the count `29 → 30` in `tests/image.sh` L366, plus the description string.
- **Verify:** `awk -F'\t' 'NF != 8 && !/^#/' system_files/usr/share/tamagi/ai/presets.tsv` prints nothing.

## Task O6 — Read-only review of the approval allowlist

- **Read only:** `system_files/usr/libexec/tamagi/agent-local` lines `81–127` (`TAMAGI_READ_ONLY`) and `370–405` (`is_read_only`).
- **Deliverable:** a written list, not a patch, of any tuple whose command can write, delete, start services or reach the network. Check each against the owning script's `case` block: `rust/tamagi/src/main.rs` `route_ai`/`route_dev`/`route_sys` give the helper names.
  - Known safe-by-design: bare `tamagi sys export` prints; with a file argument it is refused.
  - Report false positives too.
- **Verify:** none. The owner or host agent reviews the list.

---

## Track G — Gemma 4 family

### G0. Provisioning (verified values)

All five sizes are already Tamagi presets, pointing at ggml-org's builds of Google's **QAT `q4_0`** checkpoints. Keep them: they are trained to be quantized, and other quants are bigger (RFC §2.2). Sizes are from the Hub listings.

| Preset | Model | Weights (QAT Q4_0) | Projector (auto) | MTP draft (Q4_0) | Native context | Use it for |
|---|---|---:|---:|---:|---:|---|
| `mini` | gemma-4-E2B-it | 2.84 GB | 0.56 GB Q8_0 (≤ 16 GB RAM) / 0.99 GB BF16 | 59 MB | 128K | quick i18n/TSV checks on any machine |
| `leve` | gemma-4-E4B-it | 4.59 GB | 0.56 GB Q8_0 / 0.99 GB BF16 | 60 MB | 128K | i18n review (G2), text + image + audio on 8–16 GB laptops |
| `medio` | gemma-4-12B-it | 7.22 GB | 0.18 GB BF16 | 254 MB | 262K | screenshot QA (G1), catalog proposal (G4) |
| `gemma26` | gemma-4-26B-A4B-it (MoE, 8 of 128 experts active) | 14.62 GB | 0.81 GB Q8_0 / 1.19 GB BF16 | 252 MB | 262K | the fastest strong model on APUs / 16 GB GPUs; MTP trial (G3) |
| `gemma31` | gemma-4-31B-it (dense) | 17.99 GB | 0.81 GB Q8_0 / 1.20 GB BF16 | 280 MB | 262K | highest quality when memory allows |

- **Sampling** (Google's `generation_config.json`): `temperature 1.0, top_p 0.95, top_k 64`. Do not lower the temperature like for coding models.
- **Why long context is cheap here:** most layers use sliding-window attention (1,024 tokens on 12B/26B/31B, 512 on E2B/E4B), and llama.cpp caches only the window (`--swa-full` is off by default).
  - Past the window, only the global layers grow. The 12B has 8 of 48 layers global, with 1 KV head × 512 dims and K = V. By config arithmetic that is ≈ 8 KiB per extra token at f16 (*estimate*; llama.cpp's real layout may differ, so check `llama-server` startup logs).
- **Projector:** `tamagi ai pull` picks the Q8_0 projector on machines with ≤ 16 GB RAM, F16/BF16 otherwise.

```bash
tamagi ai pull medio          # or mini / leve / gemma26 / gemma31
tamagi ai use gemma-4-12B-it-Q4_0
```

```ini
; ~/.config/tamagi/llama-presets.ini — the mmproj line is written by `pull`
[gemma-4-12B-it-Q4_0]
ctx-size = 32768
temp = 1.0
top-p = 0.95
top-k = 64
min-p = 0.0
```

Run it in its own shadow:

```bash
tamagi ai run --host --full-net --shadow --shadow-id gemma4-sprint opencode   # 1.7.5+: --offline
```

### Task G1 — Material 3 screenshot audit (`medio`, vision)

- **Inputs:**
  - the 19 installer pages in `output/installer-shots/dark/` and `output/installer-shots/light/` (refresh with `just test-installer-ui`);
  - `docs/estilo-m3.md` (read the headings, then only the color and spacing sections).
- **Deliverable:** a findings table, no code: page · theme · problem · rule from `estilo-m3.md` · suggested fix. Check:
  - text or warnings cut off or needing a scroll at 920×700, especially Review and the destructive warning;
  - contrast of the Ipê accent text below WCAG AA (4.5:1);
  - inconsistent corner radius or spacing between pages.
- **Verify:** the owner opens 3 of the reported pages and confirms. Findings feed RFC §5 item 4.

### Task G2 — Translation review (`leve` or `medio`)

- **Inputs, one slice per run** (keep context small):
  1. the strings changed on this branch: `git diff -U0 -- system_files/usr/share/tamagi/i18n/`;
  2. then one 100-line slice at a time of `system_files/usr/share/tamagi/i18n/{pt,es,fr}.tsv` (same line range in all three; `<source>\t<translation>`; ≈ 1,390 lines each).
- **Deliverable:** a list of `file:line`, current translation, suggested translation and why. Look for wrong meaning, untranslated text, wrong placeholders (`%s`, `{name}`, `$var` must survive), Brazilian Portuguese vs European Portuguese, and inconsistent terms ("camada", "caixa", "instantâneo").
- **Do not edit the TSVs.** The owner applies accepted lines.
- **Verify:** `python3 -I tests/i18n-strings.py system_files --check` must still report `0 problem(s)` after the owner applies them.

### Task G3 — MTP speculative decoding trial (`gemma26` or `medio`)

- **Fact:** ggml-org ships MTP draft heads (`mtp-<model>-Q4_0.gguf`), and the pinned `llama-server` has `--spec-type draft-mtp` + `--spec-draft-model`. In the router INI these are the keys `spec-type` and `spec-draft-model`.
- **Task:** write `tools/ai-spec-bench.sh` (Bash, ShellCheck-clean). Given a model id and its MTP file, it:
  1. sends the same 3 fixed prompts (≈ 300-token answers) to the running `127.0.0.1:9931` server via `POST /completion` with `"n_predict": 300`;
  2. prints `timings.predicted_per_second` for each.

  The owner then runs it twice: without, and with `spec-type = draft-mtp` + `spec-draft-model = <path>` in the model's INI section (restart with `systemctl --user restart llama-server`).
- **Deliverable:** the script plus a short results table template. **No preset or default changes**; enabling MTP by default is an owner decision (RFC Gate 6).
- **Verify:** `bash -n tools/ai-spec-bench.sh && shellcheck -S warning tools/ai-spec-bench.sh`.

### Task G4 — Preset catalog trim proposal (`medio`)

- **Inputs:**
  - `system_files/usr/share/tamagi/ai/presets.tsv` (30 lines, TAB-separated: `preset, repo, file, size_GiB, ctx, role, description_pt, description_en`);
  - RFC §2.2 (`docs/tamagi-radical-architecture-rfc.md`).
- **Deliverable:** a proposed `presets.tsv` of ≤ 18 rows inside a fenced block in your answer, plus a "removed → replaced by" list.
  - Keep one model per hardware tier and role.
  - Keep the Gemma QAT entries and the `qwen3-emb` embedding model.
  - Add `ornith`.
  - Write natural Brazilian Portuguese descriptions.
- **Do not edit the file** (Gate 6). If approved, the owner applies it together with Ornith task O5 and the count in `tests/image.sh` L366.

---

## Track O addition — O7: prefer MoE presets on AMD APUs (for Ornith)

- **Read only:** `system_files/usr/libexec/tamagi/ai` lines `117–150` (`ram_gb`, `vram_gb`, `recommend`).
- **Change:** in `recommend()`, when the machine has an AMD GPU (`/sys/class/drm/card*/device/vendor` contains `0x1002`), `vram_gb` is below 4 and RAM is ≥ 32 GB, return `gemma26` if it fits (`size * 2 <= ram`).
  - Decode on an APU is memory-bandwidth-bound, and the 26B-A4B MoE reads only its active experts per token.
  - Otherwise keep today's logic.
- **Verify:** `bash -n system_files/usr/libexec/tamagi/ai && shellcheck -S warning system_files/usr/libexec/tamagi/ai`. The owner checks `tamagi ai presets` on the APU laptop.

---

## Host gate (owner or host agent, outside the jail)

Cross-review before applying: Gemma reads Ornith's diff for i18n and doc regressions, and Ornith reads Gemma's diff (`tools/ai-spec-bench.sh`) for shell edge cases.

```bash
tamagi ai shadow diff ornith-sprint
tamagi ai shadow diff gemma4-sprint
# after review:
tamagi ai shadow apply ornith-sprint
tamagi ai shadow apply gemma4-sprint
just lint && just dev-test && just build && just test && just build-skl && just test-skl
```
