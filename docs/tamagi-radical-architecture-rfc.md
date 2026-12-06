# RFC: Tamagi OS next generation — pragmatic architecture and codebase audit

**Status:** gates 1–6 approved by the owner on 2026-12-06 (§9); the audit fixes were committed as `c9bf015`.
**Baseline audited:** `v1.7.4` (`d2df1f3`), branch `feat/v1.7.5`.
**Method:** the base, kernel and AI claims were checked against the executable
truth, not memory:
- the Fedora kernel's config (`/usr/lib/modules/7.3.6-300.fc45.x86_64/config`, the same kernel the image ships);
- the pinned `llama-server --help` (build `b1b770d90`);
- `dnf5 repoquery` against the Fedora 45 repositories;
- Hugging Face Hub file listings;
- the repository's scripts and tests.

Numbers that were not measured are marked *estimate*.

Companion task queue for the local model: [`local-llm-work-ornith-gemma4.md`](./local-llm-work-ornith-gemma4.md).

---

## Decisions at a glance

| # | Topic | Recommendation | Gate |
|---|---|---|---|
| 0 | Base | Stay **100 % `fedora-bootc`** for every edition now. `centos-bootc:stream10` only for the school edition, and only when the triggers in §0.1 are met | Gate 1 |
| 0 | Kernel | **Official Fedora kernel, no change.** No CachyOS/XanMod/custom builds | — |
| 1 | Rust in the kernel | Use what Fedora already ships (Rust `drm_panic` QR, Rust binder, `sched_ext`); invest in Rust **userspace that drives kernel interfaces** (sched_ext, eBPF), never a forked `vmlinuz` | Gate 2 for new sources |
| 2 | AI models | Add `ornith` (coding, 8 GB VRAM), keep Gemma 4 on the QAT `Q4_0` builds, auto-download `mmproj` (done), right-size `--cache-ram` | Gate 6 |
| 3 | Desktop | **Keep COSMIC** (owner decision), with a desktop-neutral core and a Fedora 46 checkpoint. KDE and XFCE: no | Gate 3 ✔ |
| 4 | Encryption | **Encrypt everything** (single LUKS2 under `/efi`, as today) + `no-read/write-workqueue` | Gate 5 |
| 5 | UX/UI | M3 polish in `welcome/` (Oklab mixing, selected-shape morph, shorter installer) | — |
| 6 | Launcher | **`tamagi-launcher` is only a launcher:** a standalone, publishable COSMIC launcher plugin with prefix-free verbs and an "ask the local AI" option. The bar and classic menu stay. Cancel the panel applet | Gate 4 ✔ |
| 7 | Bugs | 18 audit findings + 13 found while verifying them (3 surfaced by the `bash -ec` test fix); details in §7 | Gate 6 |
| 8 | Local LLM | Two task queues with verified sampling, context and memory math: Ornith-1.5-9B (code) and the Gemma 4 family (vision, translations, MTP drafts, catalog) | — |

---

## 0. Base OS, supply chain and kernel

### 0.1 `fedora-bootc` vs `centos-bootc`

Tamagi is already a full `fedora-bootc` migration: no Universal Blue layers remain (`v1.7.3`).
So the real question is whether part of Tamagi should move to CentOS Stream.

| Dimension | `quay.io/fedora/fedora-bootc:45` | `quay.io/centos-bootc/centos-bootc:stream10` |
|---|---|---|
| Lifecycle | ~13 months per release; rebase every 6 months | ~5 years (matches RHEL 10 full support). **No SLA**: Stream is upstream of RHEL, so fixes land there first, but nobody guarantees them |
| Kernel / Mesa | Current (`7.3.x`, new RADV, `amdxdna`, `sched_ext`) | 6.12-based enterprise kernel, conservative Mesa |
| 32-bit gaming | `steam` + i686 multilib through RPM Fusion | EL10 dropped broad i686 desktop multilib: Steam only via Flatpak |
| COSMIC | Official Fedora packages | Not in AppStream (community packaging at best) |
| GNOME / `gnome-kiosk` | Yes | Yes, in AppStream |
| RPM Fusion | Free + Nonfree | EL10 repositories exist (free/nonfree) |

**Verdict:**
1. **DxAI stays on `fedora-bootc` for good.** An AI, gaming and dev workstation needs current kernels, Mesa, RADV and NPU drivers.
2. **The school editions stay on `fedora-bootc` for now.** Moving them to CentOS costs:
   - a second package base, a second CI matrix and a second set of package names (`gum`, `foot`, `starship` and the COSMIC stack are not all in EPEL 10);
   - *and* a second desktop, because COSMIC is not in AppStream.

   For a one-maintainer project that is more work than the lifecycle gain, until a customer pays for that lifecycle.
3. **Triggers that flip SKL to `centos-bootc:stream10` + `gnome-kiosk`:**
   - (a) a fleet contract that requires a multi-year frozen base;
   - (b) the school UX becomes "kiosk Chromium", not a desktop;
   - (c) the consolidated school image passes the existing `tests/image.sh` SKL section on EL10.

   Size win: *estimate*, measure before promising anything.
4. **Do now, on Fedora:** merge `Tamagi-SKL` and the `SKL` fork into **one** school image. They differ only in branding (`NAME`, logo, codename), yet the project builds, tests and ships two 4.71 GB images.

**Supply-chain hardening (no gate, all invariant-safe):**
- `build_files/05-latest.sh` pulls `bootc` from `updates-testing`. Fedora 45 stable has 1.17.1, which is below the required 1.17.5. Drop the flag the day stable reaches 1.17.5 (re-check each build).
- `tamagi-layer --rpmfusion` and `--repo` now enforce `gpgcheck=1`:
  - RPM Fusion: the local `/etc/pki/rpm-gpg` key when present, else rpmfusion.org's published key;
  - `--repo` now *requires* a key URL.

  See BUG-02.

### 0.2 Kernel

**Keep `KERNEL_FLAVOR=main` (the official, Fedora-signed kernel).** The audited config already has the features third-party kernels are chosen for:

| Feature | Fedora 7.3.6 config | Why it matters |
|---|---|---|
| `CONFIG_SCHED_CLASS_EXT=y` | yes | BPF schedulers (`scx_*`) without a custom kernel |
| `CONFIG_PREEMPT_LAZY=y`, `PREEMPT_DYNAMIC=y` | yes | desktop latency; `preempt=full` available as a karg |
| `CONFIG_X86_AMD_PSTATE=y`, default mode 3 | **active by default** | the 1.7.5 plan's B1 only needs per-profile EPP, not a mode switch |
| `CONFIG_LRU_GEN=y` + `_ENABLED=y` | yes | MGLRU already on |
| `CONFIG_ZRAM=m` + zstd backend | yes | the explicit zram config in plan A1 is all that's missing |
| `CONFIG_DRM_ACCEL_AMDXDNA=m` | yes | Ryzen AI NPU |
| `CONFIG_RUST=y` | yes | see §1 |
| `CONFIG_MODULE_SIG_FORCE` | **not set** | unsigned modules load only while Secure Boot is off (lockdown enforces signatures when it is on) |

Third-party kernels gain at most low single-digit percentages (*estimate*). They also lose:
- Fedora's signed-kernel chain;
- same-day CVE builds;
- the "no third-party kernel" invariant.

**`v4l2loopback` and Secure Boot (corrected).** The earlier draft said that moving `v4l2loopback` to `tamagi-layer` makes Secure Boot work. **It does not:** a module in a sysext is just as unsigned as an akmod.

The real choice comes with the 2.0 Secure Boot work **[gate]**:
- **(a)** move `v4l2loopback` out of the base and into the catalog, documented as "needs Secure Boot off or an enrolled MOK";
- **(b)** sign it at build time with a Tamagi MOK key. That needs a CI secret, plus a one-time MOK enrollment for each user.

Recommendation: **(a)**. Virtual camera output is a niche (OBS); a base image that boots with Secure Boot on is not.

---

## 1. Rust in the kernel: what pays off

What the Fedora 7.3.6 kernel actually ships (verified):

| Rust component | State | Tamagi action |
|---|---|---|
| `drm_panic` QR encoder (Rust) | `CONFIG_DRM_PANIC_SCREEN="qr_code"`, runtime `drm.panic_screen=qr_code`: **already the default** | Nothing to add. The earlier draft proposed a karg that is a no-op. Document it and test on hardware (`echo c > /proc/sysrq-trigger` on a test machine) |
| Rust binder (`ANDROID_BINDER_IPC_RUST=y`) | built in | Waydroid gets the memory-safe binder for free; no work |
| Rust PHY (`ax88796b_rust`), `rnull` | modules | none |
| `nova_core` / `nova-drm` (NVIDIA, Rust) | **not enabled** in Fedora | The earlier draft's doctor check for it is dropped until Fedora enables it |

Where Rust *does* pay off for Tamagi is **Rust userspace driving kernel interfaces**, with no custom `vmlinuz`:

1. **sched_ext schedulers.** Fedora 45 ships only `scx_layered`, `scx_rustland` 0.0.3 and `scx_rusty` 0.5.4, all old.
   - **`scx_lavd` is not packaged in Fedora.** The 1.7.5 plan's B4 ("Fedora package, invariant-safe") was wrong and has been corrected.
   - The pragmatic path is a pinned `Containerfile` build stage for the `sched-ext/scx` release that has `scx_lavd`: commit + checksum, like `llama.cpp` **[gate: new third-party source]**.
   - Payoff: `scx_lavd` makes its scheduling decisions in BPF, with a userspace power-mode switcher. That could replace the 30-second `tamagi-ai-autopilot.timer` (now fixed, BUG-13).
2. **eBPF egress enforcement (2.0).** Port `egress-guard`'s policy to a cgroup `connect4/connect6/sendmsg` program written with Rust + `aya`. Unlike an HTTP proxy, it cannot be bypassed by binaries that ignore `HTTPS_PROXY`, and it covers UDP/QUIC. It is a new build dependency **[gate]**.
3. **Doctor visibility.** Add a `kernel` line to `tamagi sys doctor --json`: `sched_ext` state, panic screen and `amd_pstate` mode. It costs nothing and helps support.

---

## 2. AI models for `llama.cpp` (`tamagi ai`)

### 2.1 Engine (verified against the pinned `llama-server`)

| Flag | State | Recommendation |
|---|---|---|
| `--cache-type-k/v q8_0` | shipped in `v1.7.4` | keep |
| `--cache-ram N` (prompt cache, MiB) | **already on: default 8192 MiB** | For the 1.7.5 RAM goal, **lower** it, scaled to RAM: ≤ 16 GB → 1024, ≤ 32 GB → 2048, else 4096. Add `TAMAGI_AI_CACHE_RAM` override (Ornith task O4) |
| `--sleep-idle-seconds` | 900 | 300 is plan item A3 **[gate]** |
| `--spec-type ngram-simple` | available | Fine for dense transformer models. **Not** for hybrid linear-attention models (Qwen3.5 family incl. Ornith); bartowski's card says "Speculative decoding: no". `--draft-max` was **removed**: use `--spec-draft-n-max` |
| `--spec-type draft-mtp` | available | ggml-org's Gemma 4 repos ship small MTP draft heads (`mtp-gemma-4-12B-it-Q4_0.gguf`, 254 MB). Worth a measured trial; router-INI wiring per model is still to be verified **[gate]** |
| `--mmproj` / `--no-mmproj-offload` | available | `tamagi ai pull` now downloads the projector automatically: Q8_0 on machines with ≤ 16 GB RAM when the repo has one (Gemma 4 E2B/E4B: 0.56 GB instead of 0.99 GB), else F16, then BF16. It stores it **outside** `--models-dir`, because the router treats every subdirectory there as a model, and registers it in `llama-presets.ini` (BUG-07). On 8 GB GPUs, `no-mmproj-offload = true` keeps the projector in system RAM |

### 2.2 Preset changes (sizes from Hub listings)

The earlier draft said legacy `Q4_0` was degrading Gemma 4. **That was wrong:**
- ggml-org's Gemma 4 GGUFs are converted from Google's **QAT `q4_0`** checkpoints (`google/gemma-4-12B-it-qat-q4_0-unquantized`), which are trained to be quantized;
- swapping them for Unsloth `UD-Q5_K_XL` adds ~1.4 GB per model, which works against the RAM goal.

Keep them.

| Preset | Change | File (verified) | Size | Why |
|---|---|---|---:|---|
| `ornith` *(new)* | add | `bartowski/Ornith-1.5-9B-GGUF` → `Ornith-1.5-9B-Q4_K_M.gguf` (+ `mmproj-…-f16.gguf` 0.92 GB) | 5.91 GB | Best coding model that fits 8 GB VRAM. MIT; Qwen3.5 hybrid architecture (8 of 32 layers full attention ⇒ ~17 KiB/token KV at q8_0, so 32K context costs ~0.55 GB); 262K native context; vendor-reported SWE-bench Verified 70.6 |
| `medio` | keep | `ggml-org/gemma-4-12B-it-GGUF` QAT `Q4_0` (+ BF16 mmproj 175 MB) | 7.22 GB | QAT quality at the lowest RAM |
| `medio-hq` *(optional)* | add | `unsloth/gemma-4-12b-it-GGUF` → `gemma-4-12b-it-UD-Q5_K_XL.gguf` | 8.61 GB | Only for 12–16 GB GPUs that want more headroom on quality |
| `leve` / `gemma26` / `gemma31` | keep QAT `Q4_0` | — | — | Unsloth `UD-Q4_K_XL` is *bigger* (E4B 5.13 GB vs 4.6 GB; 26B-A4B 17.0 GB vs 14.6 GB) |
| catalog size | trim 30 → ~18 | merge duplicates (`mistral`/`ministral-3*`, `qwen3-1.7b` vs `qwen35-2b`, `phi4` vs `qwen3-14b`, `llama70` vs `qwen3-80b`) | — | Choice paralysis; every row costs a test line and i18n strings **[gate]** |

**Hardware-aware recommendation:** on AMD APUs with ≥ 32 GB unified memory, `recommend()` should prefer sparse MoE presets (`gemma26` 26B-A4B, `grande` 35B-A3B) over dense ~27B ones. Decode on APUs is memory-bandwidth-bound, and MoE moves only the active experts.

---

## 3. Desktop: GNOME OS model vs COSMIC vs KDE vs XFCE

Pragmatism means pricing **migration cost** as well as end state. Tamagi's desktop integration is COSMIC-specific code:
- `tamagi-theme`, `tamagi-panel`, `tamagi-keys`;
- the pop-launcher plugin;
- COSMIC RON defaults in `build_files/40-desktop.sh`;
- `tests/image.sh` assertions;
- `test-desktop`.

The installer and first-login app (`welcome/`, libcosmic/iced) would run under any Wayland compositor.

| Criterion | GNOME | KDE Plasma 6 | COSMIC (current) | XFCE |
|---|---|---|---|---|
| Wayland maturity (HDR, VRR, fractional scale, IME) | high | highest | improving: HDR/session-restore still maturing | X11-first; Wayland experimental |
| Extra toolkit cost in Tamagi | none (Tamagi already ships GTK4/libadwaita for 2 tools) | Qt6 + KF6 | libcosmic (+ GTK4 for 2 tools) | GTK3 |
| Kiosk / lockdown | `dconf` locks + `gnome-kiosk` | KDE Kiosk `[$i]` | none (Tamagi uses ownership + immutable-file workarounds) | weak |
| In CentOS Stream 10 AppStream | yes | EPEL | no | partial |
| Migration cost for Tamagi | rewrite the desktop layer + tests | rewrite + new toolkit | **zero** | rewrite, then a dead end |
| Session RSS | *estimate* | *estimate* | measured on the owner's workstation: cosmic-comp/panel/etc. ≈ 192 MiB PSS (5 processes) | *estimate* |

**Eliminated:**
- **XFCE:** X11-first in 2026, which is a dead end for HDR/VRR.
- **KDE:** adds a third toolkit, and Tamagi uses none of its strengths.

The real choice is COSMIC vs GNOME.

**Measured coupling to COSMIC (this branch, excluding docs):**
- 84 files and ~680 lines mention COSMIC. The biggest pieces:
  - `welcome/`: 205 lines; libcosmic is the toolkit, but it runs on any Wayland compositor;
  - `system_files/usr/libexec`: 146 lines (`tamagi-theme` 354 lines/53 refs, `tamagi-panel` 96/20, `tamagi-skl` 186/16, `tamagi-font` 46/4);
  - `build_files`: 106 lines (72 in `40-desktop.sh`);
  - `tests`: 85 lines;
  - the pop-launcher plugin: `launcher_bin.rs`, 439 lines.
- Upstream churn so far: 27 COSMIC-related commits, **one** of which repaired an upstream break (`72023c4`, the COSMIC 1.12 wallpaper defaults). The image ships COSMIC 1.12.0.

**Facts that cut both ways:**
- **For COSMIC:**
  - zero migration cost;
  - the lightest session measured (≈ 192 MiB PSS);
  - Rust like the rest of Tamagi;
  - and the panel can be autohidden or removed, so rule 6 ("a launcher, not a bar") is fully reachable. GNOME Shell's top bar cannot be removed without an extension.
- **For GNOME:**
  - Fedora's flagship desktop, the most tested with image-based Fedora;
  - real lockdown (`dconf` locks, `gnome-kiosk`) where Tamagi-SKL uses `chattr +i` on `~/.config/cosmic`;
  - in CentOS Stream AppStream;
  - and the overview already *is* a launcher with search providers (a D-Bus API Tamagi actions could plug into).

**Options:**

| | A. Migrate to GNOME now | B. Keep COSMIC and purify it (previous recommendation) | **C. COSMIC now, desktop-neutral core, evidence-based checkpoint** |
|---|---|---|---|
| Work now | rewrite ~680 lines + launcher adapter + desktop tests (*estimate:* 2–3 weeks for one developer) | remove classic-menu, retire the GTK4 tools (~1 week) | ~2–3 days: freeze, plus one boundary (below) |
| Risk now | high (whole desktop changes mid-1.7.x) | low | lowest |
| Cost if COSMIC later disappoints | — | the purification work is partly wasted | small: only the adapter layer is rewritten |
| Rule 6 (launcher, no bar) | top bar stays | yes | yes |

**Recommendation: C [gate 3].**
1. **Freeze COSMIC-only investment.** No panel applet (Gate 4), no further classic-menu work, no new code that writes COSMIC configuration outside the adapter.
2. **One desktop boundary.** Every desktop write (theme, panel, font, keys, wallpaper, SKL lockdown, the RON defaults in `40-desktop.sh`) goes through the existing helpers.
   - `actions.toml` stays the desktop-neutral source of launcher actions, and `launcher_bin.rs` stays a thin adapter.
   - A later GNOME port then means rewriting the adapters plus a GNOME search provider, not the product.
3. **Remove only what pays for itself today:** `cosmic-ext-classic-menu` (an unofficial source in the build) and the `tamagi-dns` GTK window, replaced by launcher results.
4. **Checkpoint at the Fedora 46 rebase (2.0):** migrate DxAI to GNOME if **two or more** of these are true:
   - (a) COSMIC upstream breaks Tamagi twice or more in one release cycle;
   - (b) a school contract needs enforced lockdown;
   - (c) users hit HDR/VRR/fractional-scaling/IME gaps COSMIC has not closed;
   - (d) Fedora's COSMIC packages lag a Fedora release.

   Otherwise stay on COSMIC.
5. **Take the GNOME OS *model* regardless of desktop.** It is model, not shell:
   - image-based updates and sysext extensions (Tamagi already has both: bootc + `tamagi-layer`);
   - signed UKIs + TPM unlock (2.0);
   - `systemd-homed` for the school admin account.

---

## 4. Encryption: everything vs only `/var/home`

On bootc, `composefs` + fs-verity protects `/usr` **only**. Secrets and tamper targets live outside `/var/home`:

| Unencrypted path if only `/var/home` were encrypted | Consequence on a stolen machine |
|---|---|
| `/var/lib/tailscale/tailscaled.state` | node key extracted, so the thief joins the tailnet |
| `/etc/NetworkManager/system-connections/` | Wi-Fi PSKs, 802.1X certificates, WireGuard keys |
| `/var/lib/libvirt/images`, `swtpm` | full VM disks (Tamagi recommends a VM for banking) |
| `/var/log/journal`, coredumps | memory fragments, arguments, tokens |
| `/etc` (deployment-merged, writable) | offline evil-maid edits to PAM/sshd that `composefs` does not cover |

**Verdict: encrypt everything (keep the single LUKS2 container under `/efi`).** It also avoids guessing a `/` vs `/var/home` partition split.

The AES-NI/VAES cost is negligible next to NVMe bandwidth, and GGUF weights live in `/var/home` anyway. Encrypting only home saves no AI load time.

Improvements:
1. **[gate 5]** `LUKS_OPTS=discard` (`live/files/usr/libexec/tamagi-install`, L397 / L461) → add `no-read-workqueue,no-write-workqueue`, and persist with `cryptsetup --perf-no_read_workqueue --perf-no_write_workqueue`.
   - It lowers dm-crypt latency on fast NVMe. Published gains are workload-dependent, so **measure with `fio` on the owner's hardware** before quoting a number.
2. Pre-select "encrypt + TPM2 + PIN" on machines with TPM 2.0 (user-visible default **[gate]**).
3. School fleet (2.0): unattended TPM2 unlock is only meaningful with PCR 7 bound to a **Secure Boot ON** chain. It therefore depends on §0.2's Secure Boot work.
   - Student home: ephemeral, reset at login.
   - Admin home: `systemd-homed`/fscrypt keyed to the admin password.

---

## 5–6. UX/UI and "Tamagi launcher: only a launcher, never a bar"

Today Tamagi exposes overlapping launch surfaces:
- the COSMIC panel/dock;
- the `cosmic-ext-classic-menu` Start button (unofficial clone, pinned `CLASSIC_MENU_REF=1.1.0`);
- `cosmic-launcher` with Tamagi actions behind a hidden `t ` prefix (`plugin.ron`: `regex: "^(t|tamagi)\\s+.*"`);
- standalone GTK4/TUI popups.

The 1.7.4 idea #1 (`cosmic-ext-tamagi-applet`) would add a fifth.

**Principle (owner decision, 2026-12-06): "only a launcher" means the *launcher*, not the bar.**
- The COSMIC panel, dock and classic menu stay as they are; removing or hiding the bar is **not** part of this rule.
- `tamagi-launcher` must be *only a launcher*: one app among COSMIC's launcher options, which the user enables like any other pop-launcher plugin.
- It is packaged as a standalone component so it can be **published** on its own.
- It does not grow into a panel applet.

1. **Cancel `cosmic-ext-tamagi-applet` [gate 4, approved].** Keep `cosmic-ext-classic-menu`: it is a separate COSMIC option, not part of Tamagi's launcher.
2. **Phase 1 [approved]:**
   - let the plugin match high-confidence verbs (`dns`, `theme`, `heal`, `doctor`, `rewind`, `perf`, `update`) **without** the `t ` prefix;
   - return sub-items as results (`dns → Cloudflare / Quad9 / Google / DHCP`);
   - **add "ask the local AI" (owner request):** a query sent to the local llama.cpp server (127.0.0.1 only, never the cloud), shown as a short answer result with an option to continue in `tamagi ai ask`.
   - Check `plugin.ron` `isolate_with` semantics in the pop-launcher docs first.
3. **Standalone and publishable [approved, implemented]:** the plugin is its own crate, `rust/tamagi-launcher/` (`tamagi-launcher` 1.1.0, with its own `plugin.ron`, README and BSD-3-Clause license); the image installs both files from it.
   - Implemented: prefix-free strong matches (≥ 3 characters, every word matching a title/id/category, at most 3 rows); `t <search>` lists every action; `ia <question>` / `ai <question>` asks the local AI.
   - `?` is not used, because pop-launcher's built-in help already claims it (checked against the running service).
   - The question opens `tamagi ai ask --local`, a new agent flag that ignores the `ai.toml` cloud profile and uses only `127.0.0.1` and the `ai.env` model. The question is passed as one argument, never as shell text (tested with a hostile question).
   - Checks: 7 unit tests; protocol runs of the built binary; image test with the static binary overlaid (445 ok).
   - It still reads Tamagi's `actions.toml` when present and degrades to the local-AI and app results elsewhere.
   - Published as GitHub releases: tag `tamagi-launcher-v<version>`, static x86_64 tarball + `SHA256SUMS`.
4. **Phase 2 (2.0):** status as launcher *results*, not a bar. The first rows on an empty query show "AI: medio (local) · DNS: Cloudflare · Perf: balanced · Update staged", each actionable.
4. **M3 polish in `welcome/` (no gate):**
   - `m3::mix` in linear sRGB → Oklab mixing plus a WCAG contrast clamp (≥ 4.5:1 for `on*` colors);
   - selected list item morphs to full 20 px corners;
   - collapse the installer to 5 steps (Welcome+Edition → Region+Account → Disk+Protection → Review → Install), with the Review warning visible without scrolling at 920×700;
   - move first-login `app.rs` onto the same `m3::` widgets as the installer.

---

## 7. Bug and security audit

Status legend:
- **Fixed** = changed in the `feat/v1.7.5` working tree and covered by the checks listed below;
- **Open** = still to do;
- **Corrected** = the original finding was wrong or overstated.

| ID | Sev | Location | Finding | Status |
|---|---|---|---|---|
| BUG-01 | 1 | `live/files/usr/libexec/tamagi-install` L697 | Preserving an ext4/xfs `/home` died at ~90 % because the fstab check only matched `btrfs` | **Fixed** (matches btrfs/ext4/xfs on the UUID line). Open: an ext4 separate-home case in `tests/iso.sh` |
| BUG-02 | 1 | `rust/tamagi-layer/src/inner.sh`, `main.rs` | `gpgcheck=0` on all RPM Fusion repos and on key-less `--repo` | **Fixed** (gpgcheck=1 everywhere; `--repo` requires `=https://gpgkey`; Rust tests updated + "no gpgcheck=0" assertion) |
| BUG-03 | 1 | `tests/image.sh` | Multi-line `bash -c` checks ignored every failure but the last line; webapp `Exec=` assertion was stale | **Fixed** (all multi-line blocks `bash -ec`; assertion matches `tamagi-webapp` L321) |
| BUG-04 | 2 | `agent-local` `is_read_only()` | `tamagi sys …`, `tamagi update …` and `tamagi rewind …` auto-ran without confirmation, including mutating subcommands | **Fixed** (explicit read-only subcommand allowlist; `sys doctor` only without `--fix`; `sys export` only bare). Corrected: the claim that Landlock should block the D-Bus socket is moot, because Landlock does not mediate `connect()` on pathname sockets and the allowlisted commands do not mutate |
| BUG-05 | 2 | `agent-manager` L282 | `--db` snapshot called a bare `tamagi-db` (not in PATH) and swallowed the error | **Fixed** (libexec path + visible warning, i18n'd) |
| BUG-06 | 2 | `welcome/src/plan.rs`, `main.rs` | First boot called bare `tamagi-setup` / `tamagi-theme` | **Fixed** (`tamagi sys setup …`, `tamagi sys desktop theme sync`; test stub routes them). Open (defense in depth): libexec fallback in `welcome/src/system.rs` (task O3) |
| BUG-07 | 2 | `ai` `cmd_pull` | Vision presets never got their `mmproj` | **Fixed** (auto-download, outside `--models-dir`, INI registration, removed on `tamagi ai rm`) |
| BUG-08 | 2 | `egress-guard` | DNS rebinding to LAN/loopback, keep-alive Host smuggling, cloud APIs open in local-only mode | **Fixed** (resolve once, check every address, connect to the checked address; `Connection: close`; `--local-only`; hosts named with `--allow` may still be LAN). Open: `--self-test` (task O2) |
| BUG-09 | 3 | `dev-tool` L15 | `Super+Shift+N/G` called bare `tamagi-devbox` | **Fixed** |
| BUG-10 | 3 | `actions.toml` L297/L381/L1204 | Three launcher actions called bare `tamagi-try` / `tamagi-devbox` / `tamagi-doctor` | **Fixed** (`tamagi dev try`, `tamagi dev box lang`, `tamagi sys doctor`, arguments quoted) |
| BUG-11 | 3 | `doctor_bin.rs`, `tamagi-layer`, `agent/system.md` | Hints and the agent prompt named retired commands | **Fixed** (+ pt/es/fr) |
| BUG-12 | 3 | `build_files/10-packages.sh` | `qwen`, `qwen-code` and `hermes` wrappers leaked into school images | **Fixed** (removed + SKL lean assertion). Corrected: no `tamagi-agent.desktop` leak; the favorites list is in the DxAI branch |
| BUG-13 | 3 | `ai-autopilot` | 1-tick trigger, PID-restart miss, `/proc/pid/stat` parsing broken by spaces in `comm` | **Fixed** (parse after the last `)`, ≥ 50 ticks per 30 s, restart resets the baseline) |
| BUG-14 | 3 | `welcome/src/setup_app.rs` | `USERS=ana,bia` (comma list) never prefilled the username | **Fixed** (`Found::first_user()` + unit test) |
| BUG-15 | 3 | `ai` `set_conf` / `source ai.env` | `sed` delimiter injection; `source` executed the file | **Fixed** (validated keys, awk + atomic rename, no `source`; both Python readers already strip quotes) |
| BUG-16 | 3 | `tamagi-skl` | SSH sessions hardcoded `wayland-1`; history copy ignored `-wal`/`-shm` | **Fixed** |
| BUG-17 | 3 | `tests/i18n-strings.py`, `Justfile` | `command_list()` matched 0 strings; lint skipped 3 Python scripts | **Fixed** (2-tuple regex, now 981 strings; `ai-heal`, `sandbox`, `hdr-displays` in the AST check). Open: grep gate against bare internal helpers in `actions.toml` (task O1) |
| BUG-18 | 3 | `50-branding.sh`, `40-desktop.sh`/`90-finalize.sh`, `main.rs`, 1.7.5 plan | `BUILD_DATE` ignored `SOURCE_DATE_EPOCH`; `tamagi ai --help` lacked `heal`; plan A2 was stale | **Fixed**. Owner chose option B: CJK stays out of the image, and the contradictory Japanese-fallback assertion in `40-desktop.sh` was removed |
| BUG-19 | 1 | `tests/image.sh` | `IS_SKL` was not exported, but quoted `bash -c` checks test it (gamescope L576, installer L588, agents block): on SKL they took the DxAI branch | **Fixed** (`export IS_SKL`). Needs `just test-skl` to confirm no hidden SKL failures surface |
| BUG-20 | 2 | `agent-local` | the new allowlist accepted `tamagi sys export <file>` (writes a file) as read-only | **Fixed** + unsafe test cases |
| BUG-21 | 2 | `ai` `cmd_pull` | the first mmproj fix stored projectors in `models/mmproj/`, which the llama.cpp router would list as a bogus model | **Fixed** (`~/.local/share/tamagi/mmproj/`) |
| BUG-22 | 3 | `docs/tamagi-1.7.5-plan.md` B4 | claimed `scx_lavd` is a Fedora package | **Fixed** in the plan (needs a pinned source; gated) |
| BUG-23 | 3 | `docs/tamagi-1.7.5-plan.md` B1 | proposed switching `amd_pstate` to active mode, which is already the kernel default | **Fixed** in the plan (B1 = per-profile EPP only) |
| BUG-24 | 3 | `tamagi-dns` `main()` | `tamagi sys dns --list` never listed providers: argparse puts `--list` in the unknown options, so `cmd` was `None` and it printed the status. Hidden by BUG-03 | **Fixed** |
| BUG-25 | 3 | `tamagi-cfs status --json` | no `cfsctl` field (only the text output showed the engine), while tests and diagnostics expect it. Hidden by BUG-03 | **Fixed** (`cfsctl: true/false`) |
| BUG-27 | 1 | `build_files/12-kernel.sh` | `kernel-devel-matched` (also pulled by `akmods`' rich dependency `(kernel-devel-matched if kernel-core)`) resolves to the newest kernel. When a mirror carries a kernel newer than the `fedora-bootc` base, dnf upgrades the image's kernel mid-build, `kernel-install` fails (`EXDEV`) and `akmods` targets the old kernel. Seen on 2026-12-05 when Fedora shipped 7.3.7 | **Fixed in code, not yet build-validated:** pins `kernel-devel-$kver` + `kernel-devel-matched-$kver` to the base kernel, asserts the kernel did not change, and fails with a clear message while the mirrors lack the exact headers (the case right now: `updates-archive` has not synced 7.3.6). Validate with the next `just build` once the mirrors sync or the base image moves to 7.3.7 |
| BUG-29 | 3 | `ai` `download()` / `cmd_pull` | a Hugging Face `/blob/` link downloads the web page with HTTP 200, and `tamagi ai pull` installed it as `<name>.gguf`. Found on the owner's machine: `Ornith-1.5-9B-BF16.gguf` was 208 KB of HTML, and `llama-server` logs `invalid magic characters: '<!do'` at every start | **Fixed** (`/blob/` → `/resolve/`; a download without the `GGUF` magic is deleted with a clear error; tested against a served HTML file) |
| BUG-30 | 1 | `agent-jail`, `egress-guard --bridge`, `agent-manager --offline` | The local llama.cpp model was unreachable from airgapped agent jails. `--offline` unshared the network with nothing forwarded, and egress-guard jails set `NO_PROXY=127.0.0.1`, so clients bypassed the proxy and hit the jail's empty loopback. Found when the owner ran Ornith as the task queue said (`000` inside, `200` on the host) | **Fixed:** the bridge tunnels `127.0.0.1:9931` inside the jail through a `CONNECT` on the guard, which allows only the host's `127.0.0.1:9931`. `--offline` runs a `--local-only` guard: no internet, local model only. Tested end to end with the real `agent-manager` (offline: model `200`, internet blocked; egress: model `200`, allowed API reached, unknown domain blocked) |
| BUG-31 | 1 | `agent-manager` `start_egress_daemon` | The guard was started inside `$( … )`. The backgrounded daemon kept the command substitution's pipe open, so `tamagi ai run --shadow` / `--egress-guard` hung before starting, and `EGRESS_PID` never reached the cleanup trap (leaked daemon) | **Fixed:** called directly (sets `EGRESS_SOCK`), daemon output detached; guard runs wait for the jail so the EXIT trap stops the daemon (0 leftovers in the test) |
| BUG-32 | 2 | `ai` `cmd_pull` / `installed` | Split GGUFs (`*-00001-of-0000N.gguf`) are not understood: `pull` fetches only the named part, and the router lists every part as a separate model, so a half-downloaded set looks installed and fails at load time (`failed to load GGUF split`) | **Open:** pull every part from the same repo, refuse an incomplete set, show one model id; workaround used on the owner's machine: download the missing part, then `llama-gguf-split --merge` |
| BUG-33 | 1 | `Containerfile` llama stage | The pinned llama.cpp `v1.0.0` cannot load Qwen4 (`unknown pre-tokenizer type: 'qwen4'`); support landed in ggml-org/llama.cpp#33626, release `v1.1.1` | **Fixed (uncommitted):** `LLAMA_CPP_REF=v1.1.1`, verified against commit `1579b025` at build time; stage built and Qwen4-35B-A3B UD-Q4_K_M served from it (4k prompt 124 tok/s, generation 16.8 tok/s, 31 GB RAM + 8 GB VRAM) |
| BUG-28 | 3 | `ai` `cmd_presets` | the English-only sweep made the `pt` and English branches identical, so `← recommended here` showed in English in every language and skipped `t()` (lint could not see it) | **Fixed** (one branch, `t "recommended here"` + pt/es/fr) |
| BUG-26 | 3 | `tests/image.sh` theme block | expected an OpenCode theme for a user without OpenCode config; `tamagi-theme` themes OpenCode only when `~/.config/opencode` exists (intended). Hidden by BUG-03 | **Fixed** (test creates the config directory first) |

**Checks run on the working tree:**
- `just lint`: ShellCheck, Python AST, i18n `981 strings + actions.toml, 0 problem(s)`, `lint ok`;
- `just dev-test`: 8 cargo suites, 131 tests, 0 failed;
- direct unit runs of the `agent-local` classifier, `egress-guard` (`--check-host`, private-IP and rebinding checks) and the `ai` mmproj/INI helpers;
- `just build` (`bootc container lint`: 13 checks passed) + `just test`: **445 ok, 0 failure(s)**;
- `just build-skl` + `just test-skl`: **409 ok, 0 failure(s)**.

The first round failed 2 checks on each edition. Those were the BUG-24/25/26 failures that `bash -ec` exposed; the second round ran after fixing them.

- `just test-desktop`: `RESULT: ok`; `just test-installer-ui`: 19 pages in the dark and light themes;
- `just build-iso` (7,087,695,872 bytes, SHA-256 `b16bd5db…2145`), `just test-iso` and `just test-preserve-home`: `RESULT: ok` (DxAI install path).

- after the last build, BUG-28 and the RAM-aware projector choice changed `ai` and the TSVs. With those files mounted over the built DxAI image: `tests/image.sh` **445 ok, 0 failure(s)**; `just lint` 982 strings, 0 problems. A fresh `just build` waits on BUG-27's mirror window.

**Not run / blocked:**
- The SKL fork no longer exists (merged into SKL, Gate 1). New builds are blocked by BUG-27's mirror window: `kernel-devel` for the base 7.3.6 kernel is not on the mirrors yet. Because of that, the ISO above still carries the previous (1.7.4) `skl-os` image, which no longer deduplicates against the new layers (≈ +530 MB).
- `just test-upgrade`, `test-iso-skl` and `test-iso-skl-fork` have not run.

Re-run the fork build and the ISO once the mirrors sync.

---

## 8. Local LLM strategy (Ornith-1.5-9B + Gemma 4 family)

[`local-llm-work-ornith-gemma4.md`](./local-llm-work-ornith-gemma4.md) holds the queue: only the **remaining** open items, each 1–3 files, with exact read ranges.

Model facts used there (verified):
- Ornith-1.5-9B is a Qwen3.5-architecture reasoning model (`<think>` blocks), MIT, 262K native context;
- Q4_K_M is 5.91 GB and the F16 mmproj 0.92 GB;
- vendor sampling for precise coding is `temperature 0.6, top_p 0.95, top_k 20, min_p 0`.

The earlier draft's `temp 0.2 / min_p 0.05` contradicted the model card and was replaced.

**Track G (Gemma 4 family)** uses the presets Tamagi already ships (`mini` E2B, `leve` E4B, `medio` 12B, `gemma26` 26B-A4B MoE, `gemma31` 31B; all QAT `Q4_0`), with Google's sampling (`temperature 1.0, top_p 0.95, top_k 64`). It gets the jobs Gemma is strongest at:
- G1: Material 3 screenshot audit through the projector;
- G2: pt/es/fr translation review;
- G3: an MTP speculative-decoding benchmark script for the shipped `mtp-*.gguf` drafts;
- G4: the catalog trim proposal.

Track O adds O7: prefer the MoE preset on AMD APUs.

---

## 9. Owner decisions (2026-12-06)

All gates **approved** by the owner, with one clarification:

1. **Gate 1 — Base:** all editions stay on `fedora-bootc`; CentOS only on the §0.1 triggers.
   - **Done:** the school editions merged into one image named **SKL** (school + skills).
   - Edition id `skl`, `ghcr.io/wes-tamagi/skl`, on Tamagi's version and codename.
   - The `skl/` fork and the `skl-os` edition were removed, and the ISO carries two editions.
   - There was no transition period: no Tamagi-SKL installations were in use (owner).
2. **Gate 2 — Kernel / Secure Boot:** the official Fedora kernel stays. `v4l2loopback` moves to the catalog when the Secure Boot work starts. A pinned `sched-ext/scx` build stage for `scx_lavd` is approved (commit + checksum, per `AGENTS.md`).
3. **Gate 3 — Desktop:** **keep COSMIC.**
   - The rule "launcher, not a bar" is about `tamagi-launcher` being only a launcher (§5–6), **not** about removing the bar or the classic menu.
   - Keep the desktop-neutral boundary and the Fedora 46 checkpoint from §3 option C as engineering hygiene.
4. **Gate 4 — Launcher only:** cancel `cosmic-ext-tamagi-applet`. Phase 1 (prefix-free verbs, sub-items) **plus an "ask the local AI" option**, packaged standalone. Published as the GitHub pre-release [`tamagi-launcher-v1.1.0`](https://github.com/wes-tamagi/tamagi-OS/releases/tag/tamagi-launcher-v1.1.0).
5. **Gate 5 — Encryption:** encrypt everything (as today). Add `no-read/write-workqueue` after an `fio` measurement on the owner's hardware, and make TPM+PIN the pre-selected default when a TPM 2.0 exists.
6. **Gate 6 — AI + fixes:** the `ornith` preset, keeping Gemma QAT `Q4_0`, `--cache-ram` scaling, trimming the catalog, and committing the fixes (committed as `c9bf015`). `ornith`, `--cache-ram` and the trim proposal are queued for the local models (O4, O5, G4).
7. **BUG-18 — CJK fonts:** option B. CJK stays out of the image (en/pt/es/fr only), and the Japanese-fallback assertion in `40-desktop.sh` is dropped as intentional.
