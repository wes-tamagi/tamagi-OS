# Tamagi 1.7.5 plan — lighter on RAM, stronger on AMD

**Status:** proposal (2026-12-04). Every workstream marked **[gate]** needs owner
approval before implementation (AGENTS.md human decision gates). Branch:
`feat/v1.7.5`. Baseline: `v1.7.4` (`d2df1f3`, CI run `47295588185` success).

Two owner goals: **reduce RAM consumption** and **improve AMD CPU/GPU behaviour**.
All changes stay inside the architecture invariants: Fedora stable + official
Fedora kernel, packages only via `build_files/`, optional weight goes to the
catalog, no new third-party sources without pinning + approval.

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
| A1 | Explicit zram config: `zram-size = ram / 2` (cap 8 GiB), `compression-algorithm = zstd`, `swap-priority = 100`; keep `vm.swappiness = 180` | `system_files/etc/systemd/zram-generator.conf` (overrides the Fedora package default) | no |
| A2 | **Already shipped (`v1.7.4`):** `llama-server` defaults to `--cache-type-k q8_0 --cache-type-v q8_0` (`TAMAGI_AI_CACHE_TYPE:-q8_0`). Next: `--cache-ram` is **already on with an 8192 MiB default** in the pinned llama.cpp, so *lower* it by RAM (≤ 16 GB → 1024, ≤ 32 GB → 2048, else 4096) with a `TAMAGI_AI_CACHE_RAM` override | `system_files/usr/libexec/tamagi/ai` server flags | done / next |
| A3 | Default context `TAMAGI_AI_CTX` 16384 → 8192 (env override stays); idle unload `--sleep-idle-seconds` 900 → 300 so weights leave RAM sooner | same file | **[gate]** user-visible default |
| A4 | Land the pending 1.7.4 idea #1: native `libcosmic` panel applet, then drop `gtk4`/`libadwaita` from the base image | `rust/`, `build_files/packages.txt` | **[gate]** architecture |
| A5 | `MemoryHigh=` (soft pressure, not a hard cap) on `llama-server.service` sized from RAM; audit timers/oneshots for needless residents | `system_files/usr/lib/systemd/user/llama-server.service` | no |
| A6 | SKL: confirm no AI/VM residents remain (already lean); extend `tests/ram.sh` budget to the SKL image | `tests/` | no |

RAM math to document in `tamagi ai setup` output: weights (mmap, shared) +
KV cache (ctx × per-token bytes × quantization) + compute buffers; show the
effect of A2/A3 before/after.

## B. AMD CPU and GPU

| # | Change | Where | Gate |
|---|---|---|---|
| B1 | Per-profile EPP written by `perf-helper` (eco `balance_power`, balanced `balance_performance`, ai/performance `performance`) instead of relying on tuned alone; `amd_pstate` is **already active by default** in the Fedora kernel (`CONFIG_X86_AMD_PSTATE_DEFAULT_MODE=3`), so no mode switch or karg; no-op when `/sys/devices/system/cpu/amd_pstate/status` is absent | `system_files/usr/libexec/tamagi/perf-helper` | no |
| B2 | Enable `amd_prefcore` (Zen 5 preferred cores, kernel 7.3 supports it) when present; report in `tamagi-perf status` | perf-helper + kargs detection | no |
| B3 | APU graphics memory: expose `amdgpu.gttsize=` tuning for llama.cpp Vulkan offload on APUs (default stays kernel default; `tamagi sys perf gtt <MiB>` opt-in with a warning that GTT steals system RAM) | new karg drop-in + perf subcommand | **[gate]** hardware risk |
| B4 | `scx_lavd` as the latency scheduler for AMD APUs. **Not packaged in Fedora 45** (repos carry only `scx_layered`, `scx_rustland` 0.0.3, `scx_rusty` 0.5.4), so it needs a pinned `sched-ext/scx` build stage (commit + checksum); then `scx-launch` allowlist + `latency` profile | `Containerfile`, `scx-launch`, `perf-helper` | **[gate]** new third-party source |
| B5 | ROCm visibility without image weight: catalog entries for `rocm-smi`/HIP runtime via `tamagi-layer`; a HIP llama.cpp build variant is **out of scope** unless the owner approves a new build stage (Vulkan/RADV stays default) | `catalog.tsv` | **[gate]** for the build variant only |
| B6 | NPU (`amdxdna`): doctor checks firmware presence (`linux-firmware`), `tamagi-perf` already lists the accel device; no userspace driver work in 1.7.5 | `rust/tamagi` doctor | no |

## Validation

- Narrowest chain per change; full chain before the bump:
  `just lint → build → test → build-skl → test-skl → build-skl-fork →
  test-skl-fork → test-desktop → test-installer-ui → build-iso → test-iso →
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
