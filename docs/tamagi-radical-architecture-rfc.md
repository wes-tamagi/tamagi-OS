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
| 0 | Kernel | **Official Fedora kernel, always the newest one** (owner decision 2026-12-07): the build moves the image to the newest kernel in Fedora updates when the base lags. No CachyOS/XanMod/custom builds | — |
| 1 | Rust in the kernel | Use what Fedora already ships (Rust `drm_panic` QR, Rust binder, `sched_ext`); invest in Rust **userspace that drives kernel interfaces** (sched_ext, eBPF), never a forked `vmlinuz` | Gate 2 for new sources |
| 2 | AI models | Add `ornith` (coding, 8 GB VRAM), keep Gemma 4 on the QAT `Q4_0` builds, auto-download `mmproj` (done), right-size `--cache-ram`; NVIDIA: signed `tamagi-nvidia` image with CUDA (§2.3, implemented) | Gate 6 ✔ |
| 3 | Desktop | **KDE Plasma from 1.7.5** (owner decision, 2026-12-06, replaces "keep COSMIC"). Base for 1.7.5: `fedora-bootc` + curated Plasma (§3.5); KDE Linux stays the long-term "Dakota for KDE" track (§3.4); GNOME and XFCE: no | Gate 3b ✔ |
| 4 | Encryption | **Encrypt everything** (single LUKS2 under `/efi`, as today) + `no-read/write-workqueue` (measured: +12–46 % random IOPS, §4) | Gate 5 ✔ |
| 5 | UX/UI | M3 polish in `welcome/` (Oklab mixing, selected-shape morph, shorter installer) | — |
| 6 | Launcher | **`tamagi-launcher` is only a launcher:** a standalone, publishable launcher plugin (pop-launcher protocol; a KRunner D-Bus runner in the 1.7.5 Plasma image) with prefix-free verbs and an "ask the local AI" option. The bar and classic menu stay. Cancel the panel applet | Gate 4 ✔ |
| 7 | Bugs | 47 findings (BUG-01–47): 18 from the audit, the rest found while verifying them and during the Plasma port; details in §7 | Gate 6 |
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

### 0.3 Is Secure Boot worth the work? (owner question, 2026-12-06)

**No public dataset compares successful attacks on PCs with Secure Boot on versus off.** Vendors publish case reports, not rates, so any "x % fewer infections" figure would be invented. What the record shows:

| Evidence | What it says about Secure Boot |
|---|---|
| In-the-wild UEFI bootkits are rare and targeted: ESET counted **four** real-world UEFI malware cases when it published ESPecter in 2021 ([ESET](https://www.eset.com/int/about/newsroom/press-releases/research/eset-research-discovers-especter-a-uefi-bootkit-for-cyberespionage-2/)); the later ones (BlackLotus 2023, BlackX 2026) are Windows-only, and BlackX hit diplomatic agencies in Central Asia, attributed to APT41 ([Kaspersky](https://www.kaspersky.com/about/press-releases/beneath-the-operating-system-kaspersky-discovers-blackx-bootkit-targeting-diplomatic-organizations-in-central-asia)) | Home and school users are almost never the target |
| Secure Boot is bypassed in practice: BlackLotus ([ESET](https://www.welivesecurity.com/2023/03/01/blacklotus-uefi-bootkit-myth-confirmed/)) and BlackX ([BleepingComputer](https://www.bleepingcomputer.com/news/security/blackx-uefi-bootkit-exploits-baton-drop-flaw-to-bypass-secure-boot/)) use Baton Drop (CVE-2022-21894) on fully patched machines whose admins did not apply the extra revocations; 11 old Microsoft-signed Linux shims allowed a bypass on any OS until the June 2026 dbx update ([ESET](https://www.welivesecurity.com/en/eset-research/forgotten-uefi-shims-undermining-secure-boot/), CVE-2026-8863, CVE-2026-10797) | It only helps where the dbx revocations are applied (`fwupd`/LVFS on Linux) |
| Linux: Bootkitty (2024) is the first UEFI bootkit for Linux and a **proof of concept**, not seen in attacks ([ESET](https://www.eset.com/int/about/newsroom/press-releases/research/eset-research-discovers-the-first-uefi-bootkit-for-linux/)) | No measured Linux-desktop threat today |
| Firmware implants (SPI flash) sit below Secure Boot | Secure Boot does not stop them |
| The Microsoft UEFI CA 2011 expired on 2026-06-27; existing systems keep booting, new shims are signed with the 2023 CA ([Red Hat](https://developers.redhat.com/articles/2026/02/04/secure-boot-certificate-changes-2026-guidance-rhel-environments)) | Fedora carries this; one more reason to use Fedora's signed chain rather than an own key |

**Verdict: low direct security impact for Tamagi's users, high compatibility and UX impact.** The reasons to make it work are practical, not threat-driven:
1. **"Turn Secure Boot off" is the hardest installer step** for a non-technical user (firmware menus differ per vendor), and on PCs with a locked firmware (managed school or office machines) it is impossible.
2. **Dual boot:** turning Secure Boot off for Tamagi also turns it off for the Windows on the same disk, and anti-cheat systems that require it on Windows (e.g. Valorant, Battlefield 6) then refuse to run.
3. **TPM unlock (gate 5) is only meaningful with Secure Boot on:** PCR 7 records the Secure Boot policy; sealed to an "off" state, anyone can boot their own loader and the chip still releases the key.
4. **Lockdown:** with Secure Boot on, the Fedora kernel enforces module signatures and kernel lockdown, which closes root → kernel persistence.

**Recommendation:** use Fedora's signed chain (shim → GRUB/kernel signed by Fedora, as `bootc install` sets up) instead of unsigned systemd-boot; no Tamagi key, no MOK for the base image; `v4l2loopback` to the catalog (option (a) above); `fwupd` dbx updates on. This is a bounded task, independent of the desktop switch **[gate 2 already approved for the kernel side; the boot-loader change needs the owner's go]**.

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

### 2.3 NVIDIA for AI: `tamagi pkg nvidia` (option A, approved and implemented 2026-12-06)

The old `nvidia-setup` layered only the driver userspace, with no kernel module. Its VA-API package name (`nvidia-vaapi-driver`) did not even exist on Fedora 45 (BUG-46). It is gone.

**Option A:** a separate image, `tamagi-nvidia`, built and signed in CI. The scope was cross-checked with Kimi.
- **Build** (`build_files/12-kernel.sh`, `TAMAGI_VARIANT=nvidia`, Tamagi-DxAI only):
  - RPM Fusion Nonfree `akmod-nvidia` (620.73.04 at the time of writing) is built for the image's exact kernel, the same path as `v4l2loopback`, without ublue akmods.
  - The open kernel modules only (`%_with_kmod_nvidia_open`): Turing, RTX 20 / GTX 16 and newer. Older GPUs stay on nouveau in the standard image.
  - Userspace: driver, 32-bit libraries, CUDA, `libva-nvidia-driver`, `nvidia-persistenced`.
  - `kargs.d` blacklists nouveau and sets `nvidia-drm.modeset=1`.
- **Signing:**
  - A Tamagi MOK (RSA 2048, module-signing EKU, valid to 2036). The public certificate is `system_files/usr/share/tamagi/mok/tamagi-mok.der`.
  - The private key is the CI secret `MOK_PRIVATE_KEY`; locally it lives in `~/.local/share/tamagi-signing/`, outside the repository.
  - It reaches the build only as an optional secret mount, readable by the `akmods` group, and is deleted before the `RUN` ends.
  - The build checks that the key matches the certificate and that every out-of-tree module carries the Tamagi signature. Every image is now signed this way, so `v4l2loopback` loads with Secure Boot too once the key is enrolled.
  - CI refuses to publish an unsigned NVIDIA image.
- **User flow** (`tamagi pkg nvidia`, short form `tamagi nvidia`; catalog entry `nvidia`):
  - The tool checks the GPU and removes the old userspace layers.
  - With Secure Boot on, it queues the key with `mokutil --import`, using an 8-digit password because the firmware screen has a US layout. The blue MokManager confirmation at the next boot needs a person; it cannot be automated.
  - It then runs `bootc switch` to `…/tamagi-nvidia`. `tamagi pkg nvidia remove` switches back.
- **Checked** (`just build-nvidia` + `just test-nvidia`, 444/0; DxAI 442/0; SKL 410/0):
  - `modinfo` signer "Tamagi OS kernel module signing 2026" and license `Dual MIT/GPL`.
  - No private key in any image.
  - GPU classification with Turing, Pascal and no-GPU fixtures; SKL refuses.
  - **Not tested on NVIDIA hardware:** the owner's GPU is AMD.

Out of scope until NVIDIA's own repository is approved as a source: CUDA `llama.cpp` and `nvidia-container-toolkit`.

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
- ~~**KDE:** adds a third toolkit, and Tamagi uses none of its strengths.~~ **Withdrawn in §3.1:** SKL needs exactly KDE's built-in Kiosk lockdown, and KDE scores best on the owner's openness criteria.

The first pass narrowed the choice to COSMIC vs GNOME; §3.1 re-scores all three on the owner's criteria.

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

### 3.1 Re-review: innovation, project security, open-source guarantees, honest openness (2026-12-06)

The owner asked for a second pass that weighs **innovation, project security, the guarantee that the code stays open, and honest access to it**, plus the distribution bases (Arch, Fedora, Gentoo, openSUSE, Slackware). Everything below was measured on 2026-12-06 from the projects' own forges (GitHub API for `pop-os`, the GitLab APIs of `gitlab.gnome.org` and `invent.kde.org`) or from primary pages; press articles only supply user experience.

**Project health, last 365 days (measured):**

| | COSMIC | GNOME | KDE Plasma |
|---|---|---|---|
| Compositor commits | `cosmic-comp` 536 | `mutter` 1579 | `kwin` 2278 |
| Shell/toolkit commits | `libcosmic` 472 | `gnome-shell` 896 | `plasma-workspace` 1725 |
| Who writes it | `cosmic-comp` 63 authors, **61 %** of commits from the System76 core team (pop-os org members + System76 developers); `libcosmic` 41 authors, **67 %** | `mutter`: `redhat.com` 33 %, `gmail.com` 34 %, `gnome.org` 16 %, Canonical 2 %, AMD 1 % | `kwin`: `kde.org` addresses 76 %, the rest individuals and vendors (e.g. KylinOS) |
| Open issues (compositor) | 1135 | not comparable (GitLab, different triage) | not comparable |
| Forge | GitHub (proprietary, Microsoft; account needed to contribute) | self-hosted GitLab (free software) | self-hosted GitLab (free software) |
| Licences | `cosmic-comp`/`-settings`/`-files` GPL-3.0; `libcosmic` **MPL-2.0** | GPL-2.0+ / LGPL | GPL / LGPL (`kwin`, `plasma-workspace` carry no SPDX tag in GitLab; licensed per file) |
| Security process | **no `SECURITY.md`** in `cosmic-comp`, `libcosmic`, `cosmic-epoch`; no GitHub security advisories | GNOME security team, published advisories | `security@kde.org`, published KDE security advisories |
| Memory safety | **Rust** (structural advantage) | C | C++ |
| Legal guarantee beyond the licence | none; the **trademark** and the `cosmic-`/`com.system76.` namespaces are reserved by System76 ([`TRADEMARK.md`](https://github.com/pop-os/cosmic-epoch/blob/master/TRADEMARK.md)) | GNOME Foundation (non-profit) | KDE e.V. (non-profit) + the **[KDE Free Qt Foundation](https://kde.org/community/whatiskde/kdefreeqtfoundation)** contract since 1998: Qt must stay free, or the last free Qt is released under BSD |

No CLA was found in any of the three: copyright stays with the many contributors, so none of them can be quietly relicensed. Tamagi complies with the COSMIC trademark policy today (no `cosmic-*` binaries or `com.system76.*` app IDs of its own; `cosmic-ext-classic-menu` uses the sanctioned third-party prefix).

**User experience reported by the owner's sources:**
- COSMIC: Hayden (Pop!_OS, Oct 2025) and Baty (Fedora COSMIC spin, Dec 2025) praise fast keyboard/tiling setup and stability vs Hyprland; Baty hit **no SMB mounting in any file manager**, glitches and a dock that jumps workspaces. XDA (Jun 2026) found GTK apps "don't fully inherit COSMIC's settings" and the app ecosystem immature, and moved to KDE. COSMIC 1.12 (1 Dec 2026) adds Constellations theme bundles, cursor sizes, JPEG-XL backgrounds and compositor fixes ([Phoronix](https://phoronix.com/news/COSMIC-Epoch-1.12), [Linuxiac](https://linuxiac.com/?p=224144)).
- GNOME: HowToGeek (Dec 2026) recommends GNOME 51 to Windows leavers for polish; MakeUseOf (Feb 2026) left GNOME over missing window rules and extensions breaking on updates. "Liquid Glass"/"Aura Glass" are **third-party extensions/bundles**, not GNOME ([OMG! Ubuntu](https://www.omgubuntu.co.uk/2026/09/liquid-glass-gnome-shell), [Linuxiac](https://linuxiac.com/aura-glass-gives-the-gnome-desktop-a-complete-frosted-glass-makeover/)): the extension-churn problem in one example.
- KDE: HowToGeek (Dec 2026, Plasma 6.8 on Fedora 45) reports a Windows-only user "leaned toward Plasma almost immediately"; Plasma ships window rules, per-monitor panels and KRunner without extensions. Fedora's Games Lab moved from Xfce to **KDE Plasma** for Fedora 44 ([Fedora Change](https://fedoraproject.org/wiki/Changes/Rework_Games_Lab)).

**Image cost (measured, Fedora 45, `dnf5 --assumeno`, no weak deps; full environment groups, so an upper bound):** `@cosmic-desktop-environment` 1254 packages / +5 GiB; `@workstation-product-environment` (GNOME) 1531 / +5 GiB; `@kde-desktop-environment` 1770 / **+7 GiB**. Tamagi curates far below these groups; the real delta needs a build.

**Scoring on the owner's criteria (pragmatism = what Tamagi actually uses):**

| Criterion | COSMIC | GNOME | KDE Plasma |
|---|---|---|---|
| Innovation | **best** (new Rust compositor and toolkit, per-workspace tiling, Constellations) | GNOME OS model (sysupdate, TPM-encrypted data), accessibility | HDR/colour management lead, KDE Linux (Arch-based image OS, ~85 % to beta in Nov 2026) |
| Project security | Rust, but no published security process and a large bug backlog | mature process, C | mature process, C++ |
| Guarantee of staying open | GPL + many contributors, but one company owns direction and trademark | non-profit + GPL; one-third of compositor work from one vendor | **strongest**: non-profit + Free Qt contract + broad contributor base |
| Honest openness / access | public, but on a proprietary forge | self-hosted free forge | self-hosted free forge |
| SKL lockdown | `chattr +i` workaround | `dconf` locks, `gnome-kiosk` | **Kiosk `[$i]` immutable keys, built in** |
| Rule 6 (launcher only) | pop-launcher plugin (shipped) | search provider (D-Bus); top bar stays | **KRunner D-Bus runner** (`org.kde.krunner1`); panel removable |
| Fedora status | Spin + Atomic spin | flagship Workstation | official **KDE Plasma Desktop Edition** + Kinoite (atomic) |
| Cost now | zero | rewrite ~680 lines + tests | rewrite ~680 lines + tests + Qt; `welcome/` stays libcosmic |

**Bases (the desktop does not change this):**

| Base | Verdict | Why |
|---|---|---|
| **Fedora** | **keep** | only base with official bootc images **and** all three desktops as first-class deliverables; RPM Fusion; 6-month cadence |
| CentOS Stream | SKL only, on the §0.1 triggers | GNOME in AppStream; KDE via EPEL; older desktop versions |
| openSUSE | no | MicroOS/transactional-update, not bootc; Aeon (GNOME) is solid, **Kalpa (KDE) is still "Experimental"** on software.opensuse.org |
| Arch | no | rolling, no upstream bootc, conflicts with deterministic builds; KDE Linux builds on it but is pre-beta |
| Gentoo | no | source builds make CI image builds hours long; no bootc |
| Slackware | no | no systemd: bootc, composefs, sysext and `systemd-homed` are all unavailable |

**Recommendation (gate 3b, owner decision):**
1. **1.7.5 ships COSMIC unchanged.** No desktop work in this release.
2. **KDE Plasma becomes the target desktop for 2.0** (the Fedora 46 rebase), replacing the GNOME checkpoint in §3 option C. It wins three of the owner's four criteria, it is the only candidate whose openness is backed by a contract, and it turns SKL's lockdown and the launcher into supported features instead of workarounds. COSMIC wins only innovation and language-level memory safety, and its governance is one company.
3. **Before committing, a 2-week spike on a branch** with pass/fail criteria: Plasma image size ≤ +1.5 GiB over today; idle session PSS measured vs COSMIC's ≈ 192 MiB; SKL lockdown via Kiosk passes `test-skl`; `tamagi-launcher` as a KRunner runner (published like today); `test-desktop` and the installer chain green. Failing two criteria keeps COSMIC.
4. GNOME stays out: it scores between the two everywhere, and Tamagi would fight its top bar and extension churn.

### 3.2 A KDE core for Tamagi: what to take from KDE Linux, Fedora KDE, Kinoite, Parch and Zenned (2026-12-06)

The owner asked whether a core based on KDE Linux combined with a Fedora KDE / Kinoite bootc base, RPM Fusion extras and Tamagi's own stack could take the best of each. Facts gathered from each project's own site (and, for the images, `skopeo inspect` and `dnf5 --assumeno` on 2026-12-06):

| Project | What it is | Worth taking | Not taking, and why |
|---|---|---|---|
| [KDE Linux](https://linux.kde.org/) | KDE's own image OS: Arch packages + `kde-builder`, built with `mkosi`; read-only EROFS `/usr`, `systemd-sysupdate`/`updatectl`, 3–4 cached images + UKIs, Btrfs `/` and `/home`, Flathub-only apps, sysext for `/usr`. **Alpha**, no Secure Boot yet, whole disk only | **Ideas, not packages:** (1) KDE apps from Flathub (KDE maintains them), only the shell in the image; (2) `/etc` rebuilt from factory defaults with automatic `/etc` snapshots; (3) UKIs per deployment (already planned for 2.0) | Arch packages (cannot mix with Fedora RPMs), `sysupdate` instead of bootc (Tamagi already has image updates, composefs and rollback), no Secure Boot |
| [Fedora KDE](https://fedoraproject.org/kde/) | Fedora's official KDE Plasma Desktop **Edition**, ~13 months of updates per release | Release-blocking QA of Plasma in Fedora; the edition's package set as the reference for curation | — |
| [Fedora Kinoite](https://fedoraproject.org/atomic-desktops/kinoite/) | Fedora's atomic KDE. Published as a **bootc image**: `quay.io/fedora/fedora-kinoite:45` carries `containers.bootc=1`, built today (45.20261206.0) | A tested reference composition to diff against | Using it as `FROM`: **3180 MiB compressed** vs **1019 MiB** for `fedora-bootc:45`; ships apps Tamagi would remove (breaks "the image gets smaller") |
| [Parch](https://parchlinux.com/en) | Arch-based, traditional Plasma/GNOME/XFCE editions; `parch-bootc` immutable edition in **alpha** (Sep 2026) | Confirms the bootc direction beyond Fedora; ideas for SKL/a11y: local PAM TOTP 2FA, an offline speech-driven installer (in development) | **Never as a source:** its repos declare `SigLevel = Optional TrustAll` (unsigned packages accepted) |
| [Zenned](https://zenned.gitlab.io/) | Arch-derived (package names), traditional, hourly auto-updates; rejects atomic updates, Flatpak and Secure Boot | Nothing concrete | Its premises contradict Tamagi's invariants (atomic images, Secure Boot, signed sources) |

**Measured base cost (Fedora 45, `fedora-bootc:45`, no weak deps, per-package installed sizes):**

| Desktop set | Packages | Installed |
|---|---|---|
| COSMIC as Tamagi installs it today (`@cosmic-desktop` + greeter, portals, `gtk4`, `libadwaita`) | 278 | 1367 MiB |
| Curated Plasma 6.8.4 (shell, KWin, `plasma-login-manager`, network, audio, power, Bluetooth, KScreen, System Settings, KDE + GTK portals, Dolphin, Konsole, Breeze GTK) | 512 | 1384 MiB (**+17 MiB**) |
| Curated Plasma + `gtk4`/`libadwaita` (Tamagi's two GTK tools) | 514 | 1416 MiB (**+49 MiB**) |

So the size criterion of the §3.1 spike is already met on paper; the build will confirm it.

**Proposed "Tamagi KDE core" for 2.0 (spike scope, gate 3b):**
1. **Base:** `FROM quay.io/fedora/fedora-bootc:46` (unchanged pipeline), **not** `fedora-kinoite`. Plasma is curated in `build_files/packages.txt`, using the KDE Edition / Kinoite manifests only as a checklist.
2. **RPM Fusion:** unchanged role (Free for `v4l2loopback` and codecs), pinned as today.
3. **From KDE Linux:** the shell in the image, KDE apps (Kate, Okular, Gwenview, Ark…) as Flathub entries in Tamagi's catalog; `/etc` drift tooling built on bootc's 3-way merge (`tamagi sys etc diff/reset`) plus snapshots; UKIs with the 2.0 TPM work.
4. **Tamagi's own stack stays:** bootc + composefs, `tamagi-layer` sysext, `tamagi ai` + agent jail, `welcome/` (libcosmic runs on any Wayland compositor), the SKL edition. Changes: `tamagi-launcher` becomes a KRunner D-Bus runner; SKL lockdown moves to KDE Kiosk `[$i]` keys; `tamagi-theme`/`-panel`/`-keys` write Plasma config instead of COSMIC RON.
5. **From Parch:** evaluate local TOTP 2FA for the SKL teacher account; nothing from its repositories.

### 3.3 "A Dakota for Plasma": Dakota's idea, not its base (2026-12-06)

[Dakota](https://github.com/projectbluefin/dakota) (MIT, branch `testing`) is "Bluefin built on GNOME OS, assembled entirely from source": a **bootc OCI image** built with BuildStream 2 from the desktop's own reference OS, with `:stable` (weekly promotion) / `:testing` (daily, **boot-check gated**) / `:next` streams, cosign-verified promotion, systemd-boot with full Secure Boot (own key, `ujust enroll-secure-boot-key`), a gaming session, a graphical Control Center, and a **no-telemetry feedback loop**: `ujust report` (user reviews, then files the issue), `ujust confirm <issue>` (adds a hardware fingerprint), `ujust verify <issue>` (confirms a nightly fix).

The owner asked for that idea, Plasma-focused, "using Arch + bootc Fedora KDE". Checked on 2026-12-06:
- **Arch adds no freshness for Plasma today:** Arch `extra` ships `plasma-desktop` **6.8.4**, the same version as Fedora 45.
- **bootc is not in Arch's repositories**, only in the AUR (`bootc` 1.17.5, 3 votes): the core update tool would come from an unsigned user PKGBUILD or a self-maintained build.
- Arch has no signed kernel/shim chain (Dakota has to sign with its own key). Fedora ships a signed shim + kernel, which makes Tamagi's own Secure Boot work (2.0) shorter, but Tamagi does not boot with Secure Boot on today.
- Arch is rolling; deterministic, reproducible image builds would need Arch Linux Archive date pinning, against the build invariant.
- **One image cannot combine Arch and Fedora packages** (different ABIs, package databases and update chains).
- `AGENTS.md` lists "no Arch" as an architecture invariant; changing it is an owner decision.

**Recommendation: the Dakota idea on Fedora bootc + Plasma (the §3.2 core), not on Arch.** What Tamagi takes from Dakota, mapped onto what it already has:

| Dakota idea | Tamagi Plasma | Already there |
|---|---|---|
| Desktop's own reference OS as the composition source (GNOME OS) | KDE's own choices as the reference: KDE Linux's package set and Flathub KDE apps, Fedora KDE Edition as the RPM source; KDE Linux's openQA distribution (`kde-linux/os-autoinst-distri-kdelinux`) as a test reference | curated `packages.txt`, catalog |
| `:stable` / `:testing` / `:next`, boot-check gated promotion | `:testing` daily, `:stable` weekly promotion only after `test` + `test-upgrade` + VM boot pass; cosign digest promotion | CI on `main`, `test-upgrade`, `vm_check.py`, rechunk |
| Feedback loop (`report` / `confirm` / `verify`), no telemetry | `tamagi sys report|confirm|verify <issue>`: build on `tamagi sys doctor --report` and the read-only MCP diagnostics; the user reviews every report; filed with the user's own `gh` login | doctor `--report`, `mcp-tamagi-os` |
| Full Secure Boot | Fedora's signed shim + kernel are a head start, but **today the installed system boots unsigned systemd-boot and the installer requires Secure Boot off** (`setup_app.rs` warning). Making it work is the §0.2 / 2.0 Secure Boot work (signed boot chain, UKIs, then TPM PCR 7) | no: Secure Boot must be off |
| Gaming session (gaming kernel) | Plasma + Steam/Gamescope session on the **official Fedora kernel** (invariant) | Steam, Gamescope, MangoHud in DxAI |
| Control Center | Plasma System Settings + a Tamagi KCM page later | `welcome/`, `tamagi` CLI |
| x86-64-v3 builds | not for the whole OS (Fedora is x86-64-v2); llama.cpp already dispatches per CPU (`GGML_CPU_ALL_VARIANTS`) | yes |
| From KDE Linux's tools | evaluate `etc-factory` / `etc-mstack` for `/etc` drift and `kapsule` (Incus + Plasma) next to distrobox; pinned per `AGENTS.md` if adopted | `tamagi-layer`, devbox |

If the owner still wants Arch, the honest shape is a **separate experimental image** with its own pinned bootc build and Secure Boot key, after amending the invariant; it must not share the Fedora image or block 2.0.

### 3.4 Owner's clarified intent: Tamagi on KDE Linux, as Dakota is on GNOME OS (2026-12-06)

The owner's intent, step by step: innovate even if it means a rewrite; Dakota is built on GNOME OS, Tamagi would be built on **KDE Linux**; weigh KDE's AI stance (the owner builds with AI and is not a programmer) and the EU AI Act; recommend as a technical analyst.

**KDE Linux can be a Dakota-style base (checked 2026-12-06):** `invent.kde.org/kde-linux/kde-linux` has a `buildstream` branch (last commit 2026-11-23) with `project.conf` `min-version: 2.5`, junctioned to `kde-linux-packages.bst → kde-buildstream.bst → freedesktop-sdk.bst`. That is Dakota's architecture (GNOME OS is also built on freedesktop-sdk), and that edition does **not** use Arch packages; `master` is still the Arch + mkosi alpha. Not yet ready: the BuildStream edition is a branch "ready for testing", KDE Linux overall is pre-beta (~85 % to beta, Nov 2026), and it has no Secure Boot.

**KDE and AI (sources: [wiki guideline](https://community.kde.org/Guidelines_and_HOWTOs/Maintainers_and_Contributions), [forum thread](https://discuss.kde.org/t/sorry-to-bring-up-a-contentious-topic-kde-ai-llm-policy/46333), [Nate Graham, 2026-09-23](https://pointieststick.com/2026/09/23/kde-and-ai-and-you-and-me/)):** no ban and no adopted KDE-wide policy. The working standard is the wiki guideline: "You're responsible for what you commit", be able to answer every question about the change, check licence compatibility, maintainers may close "thrown over the wall" LLM patches, copyright is yours (not the tool's), and **no `Co-authored-by:`/`Assisted-by:` trailers for AI tools in KDE commits**. A stricter draft (against "AI slop" MRs) was proposed and withdrawn. These rules bind contributions *to KDE repositories*, not a downstream distribution's own repository.

**EU AI Act and models ([artificialintelligenceact.eu](https://artificialintelligenceact.eu/introduction-to-code-of-practice/)):** the pages checked name no model (no Qwen, Gemma, GLM, Claude); obligations fall on GPAI *providers* (training compute > 10²³ FLOP; systemic risk > 10²⁵). The GPAI Code of Practice signatories (Aug 2025 list) include Anthropic, Google, Mistral AI, OpenAI, Amazon, Microsoft, IBM, Cohere, Aleph Alpha, "with the notable exceptions of META and companies based in China" (so not Alibaba/Qwen, Zhipu/GLM, DeepSeek). Running open-weight models is not prohibited; a distro that ships a runner and lets the user pick a model does not train models. Mistral itself hosts Z.ai's GLM (GLM-5.2 from Aug 2026, [GLM-5.4 on 2026-12-02](https://mistral.ai/news/glm-5-4/)). **EU enforcement so far targets services, not weights:** EU data protection authorities acted against **DeepSeek's app and cloud service** under the GDPR (Italy's Garante ban, Jan 2025; proceedings by several national DPAs over the missing EU representative under Art. 27; Berlin asking Apple/Google to delist the app), not against running its open weights locally. No EU action against Qwen or GLM was found. This is technical reading, not legal advice.

**Recommendation (owner decision):**
1. **Adopt the vision as the 2.x target: "Tamagi = Dakota for KDE".** A BuildStream project that junctions KDE Linux's BuildStream edition (as Dakota junctions GNOME OS), adds Tamagi's layer (Rust tools, `tamagi ai` with llama.cpp built as an element, agent jail, SKL), and publishes a bootc OCI image with `:testing`/`:stable` streams, boot-check gating and the report/confirm/verify loop (§3.3). This is the rewrite: `Containerfile` + `dnf` become BST elements; Tamagi's own code is reused.
2. **Start it now as an experimental repository, ship nothing from it yet.** Release gates: KDE Linux's BuildStream edition merged to `master`, KDE Linux at beta, Secure Boot working, Tamagi's boot/upgrade tests green on it.
3. **Keep users on the Fedora line until then:** 1.7.5 (COSMIC) and 2.0 (Fedora bootc + Plasma, §3.2). Most Tamagi work carries over (Plasma integration, KRunner launcher, Kiosk SKL, Flathub KDE apps).
4. **Models:** default presets from Code of Practice signatories (Gemma 4 / Google, Mistral); Qwen, GLM, DeepSeek stay one command away with a "provider is not a Code signatory" note in `tamagi ai presets`. Confirm Ornith's provider before it becomes a default.
5. **AI-assisted contribution:** keep Tamagi's own repository as is (AI trailers allowed there). For KDE: small MRs the owner can explain line by line, no AI trailers, plus high-value non-code work (bug reports with reproductions, testing the BuildStream edition, pt-BR translation, user research).

### 3.5 Which base for a Plasma Tamagi in 1.7.5 (owner decision: Plasma in 1.7.5, 2026-12-06)

Candidates named by the owner, checked on 2026-12-06:

| Base | Update model | Plasma | Secure Boot | RPM Fusion / codecs | Status | Cost for Tamagi |
|---|---|---|---|---|---|---|
| **`fedora-bootc:45` + curated Plasma** | bootc (as today) | 6.8.4, Fedora KDE Edition QA | Fedora-signed shim + kernel | yes, as today | stable | Lowest: same pipeline, tests, ISO, SKL; **+17 MiB** vs COSMIC (§3.2) |
| `fedora-kinoite:45` bootc + modifications | bootc | 6.8.4, Fedora's own atomic KDE composition | same as above | yes | stable | Same pipeline; removing Kinoite's apps in a derived image fights the base, and the base is 3180 MiB compressed vs 1019 MiB (rechunk would recover part of it, unmeasured) |
| KDE Linux | `systemd-sysupdate`, not bootc | KDE's own, newest | **no** (install guide: turn it off) | no (Arch / BuildStream) | **alpha**, BuildStream edition on a branch | Rewrite of build, update, installer and tests |
| openSUSE MicroOS / Kalpa (Plasma) | `transactional-update` (Btrfs snapshots), not bootc | Tumbleweed's | openSUSE-signed shim | no (Packman instead) | Kalpa still labelled **alpha** on its portal ([wiki](https://en.opensuse.org/Portal:Kalpa)) | Rewrite (KIWI/OBS or Elemental), new package names, new update tool |
| openSUSE Slowroll | traditional `zypper dup`, **not atomic** | Tumbleweed's, delayed | openSUSE-signed shim | no (Packman) | active, regular snapshots | Contradicts the atomic-image invariant; no official openSUSE bootc base image found (only community Bootcrew images and the Elemental toolkit) |

**Recommendation for 1.7.5: `fedora-bootc` + curated Plasma**, using the Kinoite manifest only as a checklist. It is the only candidate that changes the desktop without also changing the base, the updater, the installer and the signing chain at once. KDE Linux stays the long-term track of §3.4; MicroOS/Kalpa and Slowroll: no.

**Measured: Kinoite bootc vs fedora-bootc (2026-12-06).** Owner rule: **a minimal Plasma in the image; KDE apps only from Flathub; no Fedora Flatpak remote** (Tamagi already deletes `fedora*.flatpakrepo` and removes the desktop's own store). Each row was built in a container from the named image; sizes are the sum of RPM installed sizes and a `zstd -3` tarball of `/usr` + `/etc`, which is what rechunk ships (removed packages leave no trace after rechunk, so the comparison is fair).

| Variant | Packages | Installed | zstd `/usr`+`/etc` |
|---|---|---|---|
| Tamagi 1.7.4 DxAI today (COSMIC) | 1493 | 5423 MiB | 2495 MiB |
| **Tamagi, COSMIC → minimal Plasma + Dolphin + Konsole** | 1695 | 5463 MiB | **2486 MiB** (−9) |
| … + Kinoite integration checklist (15 packages, below) | 1742 | 5830 MiB | 2636 MiB |
| … + Discover, Flatpak backend + notifier | 1750 | 5841 MiB | 2639 MiB |
| `fedora-kinoite:45` stock (no Tamagi stack) | 1736 | 6186 MiB | 2961 MiB |
| `fedora-kinoite:45` minus its KDE apps (no Tamagi stack) | 1688 | 5727 MiB | 2768 MiB |

- **Swapping COSMIC for a minimal Plasma costs nothing:** −9 MiB compressed.
- **`FROM fedora-kinoite` would add 573 packages / 2473 MiB installed** on top of a Plasma Tamagi even after removing its apps: `plasma-workspace-wallpapers` 294, `qt6-qtwebengine` 276, `glibc-all-langpacks` 227, `ibus` + input methods 147+, `python3-botocore` 121, emoji/CJK fonts, `mariadb-server` 81 (Akonadi), `buildah`, `gdb`, printer drivers. Most are things Tamagi excludes on purpose (BUG-18 CJK, "the image gets smaller"), so the derived image would be a long list of removals.
- **Kinoite resists removal:** `kmenuedit` and `kaccounts-integration-qt6` are hard dependencies of `plasma-workspace`, `keditbookmarks` of `konsole`; removing them takes the shell out.
- Kinoite ships no Flatpak remote in `remotes.d` (the Fedora remote is added at install time), Plasma **6.8.4** (same as `fedora-bootc` + RPMs), `plasma-login-manager` (no SDDM), `plasma-setup`, and `plasma-discover-rpm-ostree`.

**Verdict:** `fedora-bootc` + curated Plasma. Kinoite stays a checklist.

**Confirmed with two full Tamagi builds (2026-12-06):** the same `Containerfile`, once `FROM fedora-bootc:45` and once `FROM fedora-kinoite:45` (`just build --build-arg BASE_IMAGE=quay.io/fedora/fedora-kinoite`, with Kinoite's rpm-ostree Discover backend, notifier and Konsole removed):

| Tamagi built on | Packages | Installed | zstd `/usr`+`/etc` | Image | Idle session RAM¹ | `just test` |
|---|---|---|---|---|---|---|
| `fedora-bootc:45` | 1740 | 5859 MiB | 2587 MiB | 6.8 GB | 975 MiB | 437/437 |
| `fedora-kinoite:45` | 2223 (+483) | 7466 MiB (+1.6 GiB) | 3255 MiB (**+26 %**) | 8.5 GB | 1692 MiB on first login (`plasma-welcome` 601 MiB), ~1090 MiB after (`kdeconnectd` and friends) | 436/437 (Plasma's own welcome wizard competes with Tamagi's) |

¹ Headless KWin + plasmashell with software rendering in a container: absolute numbers are inflated, the difference is what counts.

**Updates are the same process on both:** Tamagi rebuilds from the base, rechunks and signs; `tamagi-update` → `bootc upgrade` stages it and the next boot switches atomically, with automatic rollback. Both bases are built from the same Fedora 45 RPMs and carry the same Plasma (6.8.4); the only difference is the package set, so Kinoite means about a quarter more to download on install and on every update that touches its extra packages.

**Worth taking from Kinoite into the curated set:** accessibility for schools (Orca, speech-dispatcher), printer drivers (hplip, gutenprint) as catalog entries, and the `ibus` input methods only if the languages are widened (BUG-18).

**Aurora (`ublue-os/aurora`) as an alternative base: no.** It starts from the unofficial `quay.io/fedora-ostree-desktops/kinoite`, swaps in Universal Blue's kernel and pre-signed akmods (NVIDIA open), ships Homebrew and `ujust`. That solves NVIDIA, but it breaks three Tamagi rules at once (official Fedora kernel, no Universal Blue akmods, mise instead of Homebrew, `tamagi` as the only command) and makes Tamagi a derivative of a derivative. NVIDIA comes from Terra instead.


**Image set (P1):**
- Shell: `plasma-workspace plasma-desktop kwin plasma-login-manager plasma-nm plasma-pa powerdevil bluedevil kscreen plasma-systemsettings xdg-desktop-portal-kde xdg-desktop-portal-gtk krunner kde-gtk-config breeze-gtk polkit-kde`.
- **Three app exceptions, Dolphin, Spectacle and Konsole:** the file manager needs host mounts and `kio-admin` (its Flathub build is sandboxed), and Spectacle is not on Flathub at all while the Print key and KWin's screenshot interface need it. Konsole replaced Ptyxis as the system terminal (owner decision 2026-12-07): a terminal in a Flatpak sandbox cannot reach the host. foot stays for the instant popups.
- **Fonts:** `kde-settings-plasma` and `plasma-integration` require the *static* `google-noto-sans-fonts`, while the langpacks require the variable one; both stay installed and a fontconfig rule (`09-tamagi-one-noto-sans.conf`) hides the static files, so only one Noto Sans family is visible (two copies made text vanish).
- From the Kinoite checklist, cheap (2–12 packages each): `kdegraphics-thumbnailers kde-settings-plasmalogin kde-settings-pulseaudio kinfocenter plasma-disks plasma-nm-openvpn plasma-print-manager plasma-thunderbolt plasma-vault ksshaskpass kdenetwork-filesharing kdialog pipewire-gstreamer`.
- `kdeplasma-addons` and `plasma-nm-openconnect` pull **QtWebEngine** (276 MiB installed): add them only if Discover is in (it pulls QtWebEngine too, so the cost is shared).
- Everything else (Okular, Gwenview, Ark, Kate, Spectacle, KCalc, Elisa…) as Flathub entries in `flatpaks.list`; check that the Flathub Spectacle still answers the Print key and the screenshot portal before dropping the RPM.

**Is Discover a good choice?** Yes for DxAI, with conditions:
- **For:** Plasma's native store, same release as the shell (6.8.4); Flathub browse, install and update in one place; `flatpak-kcm` (per-app permissions in System Settings, can replace Flatseal); Tamagi has **no** graphical store today (`cosmic-store` is removed), and a non-technical user expects one.
- **Conditions:**
  1. **Flatpak backend only.** Never install `plasma-discover-rpm-ostree` or the PackageKit backend: system updates belong to `tamagi-update`/bootc, and two updaters would fight.
  2. **One update notifier.** `tamagi-update` already updates Flatpaks; either drop `plasma-discover-notifier` or let Discover own Flatpak updates, not both.
  3. **SKL:** not installed, or locked with Kiosk `[$i]` (students should not install from all of Flathub).
  4. **Cost:** +3 MiB compressed when QtWebEngine is already present (row above); about +140 MiB when it is not.
- **Later:** `plasma-discover-fwupd` could also deliver the dbx revocations that §0.3 depends on; measure before adding.

### 3.6 Cross-check with other AIs (2026-12-06)

The owner asked seven AI systems the same neutral question (base for a Plasma Tamagi). Six of seven: stay on Fedora; all seven reject KDE Linux, Kalpa and Slowroll for now. Several stated **Plasma 6.7** for Fedora 45, which is wrong (6.8.4, measured), and one called Kinoite "the smallest image", which the table above disproves. The most careful answer (Qwen4) is adopted with these changes:

| Qwen4 recommendation | Decision |
|---|---|
| Stay on Fedora; reject KDE Linux and Kalpa (alpha, "not for non-technical users"), Slowroll (not atomic) | **Adopt** (§3.5) |
| Derive from Kinoite bootc | **Replaced by measurement:** `fedora-bootc` + curated Plasma, Kinoite as checklist (§3.5) |
| Pin the base by digest; sign what you ship with cosign and a default-reject `policy.json` | **Adopt.** Tamagi already signs with cosign; pin `FROM` by digest (neither `fedora-bootc` nor `fedora-kinoite` on quay.io is signed today) |
| School edition via KDE Kiosk `[$i]` keys in `/etc/xdg` | **Adopt** (workstream P5) |
| Look at `plasma-setup` (KDE's OEM first-boot setup) | **Evaluate** as the user-creation step under `tamagi-firstrun` |
| AMD first, Vulkan/RADV for llama.cpp, RPM Fusion `mesa-va-drivers-freeworld` | **Already done** in Tamagi; keep |
| Describe recipes with BlueBuild | **Reject:** the `Containerfile` + `build_files/` + tests already work; one more third-party tool in the supply chain buys nothing |
| NVIDIA via Universal Blue pre-signed akmods | **Reject:** `AGENTS.md` forbids Universal Blue akmods. NVIDIA stays best effort through RPM Fusion, documented |
| TPM-LUKS: "Fedora sealed images are tests, use a password now" | **Partly.** Sealed UKI images are still a test in Fedora, but Tamagi's TPM unlock (`tpm-seal`/`tpm-unlock`, systemd-cryptenroll) does not depend on them; it is only meaningful with Secure Boot on (§0.3) |
| "Universal Blue `kinoite-nvidia` retired on 2026-11-07"; "KDE Linux is not on the EAC v2 key list" | **Unverified;** not used for decisions |

**Second cross-check (GLM 5.4 through the Qwen Code API, 2026-12-06):** same plan (1.7.5 on `fedora-bootc` + curated Plasma with the Kinoite manifest as a checklist; 2.0 on Fedora 46 with Fedora's signed shim + kernel, UKI and TPM PCR 7). It also advised "switch to Kinoite once a Kinoite bootc image exists": that image already exists (`quay.io/fedora/fedora-kinoite:45`, `containers.bootc=1`) and was measured above, so the condition is met and the answer stays `fedora-bootc` on size (+2.4 GiB installed for Kinoite).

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
   - **Measurement tool:** `sudo tools/luks-workqueue-bench.sh` builds a throwaway LUKS2 volume (random key) on a RAM disk and on a 2 GiB file in `/var/tmp`, inside a disposable rootful container (nothing installed on the host, no real disk touched), and prints 4k random read/write IOPS + latency and 1 MiB sequential read, default queues vs both workqueues bypassed.
   - **Owner's run (2026-12-06, Ryzen 7 5700, NVMe; the `file` rows sit on top of the already-encrypted `/var`):**

     | Target | Job | Default queues | No read/write workqueue | Change |
     |---|---|---|---|---|
     | RAM disk | 4k random read | 91 673 IOPS / 10.6 µs | 116 056 IOPS / 8.2 µs | **+27 %** |
     | RAM disk | 4k random write | 68 834 IOPS / 14.2 µs | 100 774 IOPS / 9.5 µs | **+46 %** |
     | RAM disk | 1 MiB sequential read | 4752 MiB/s | 3619 MiB/s | −24 % |
     | NVMe file | 4k random read | 53 825 IOPS / 18.2 µs | 60 553 IOPS / 16.1 µs | **+12 %** |
     | NVMe file | 4k random write | 12 141 IOPS / 81.8 µs | 16 728 IOPS / 59.2 µs | **+38 %** |
     | NVMe file | 1 MiB sequential read | 1542 MiB/s | 1549 MiB/s | equal |

   - **Decision (gate 5): on by default.** Desktop I/O is dominated by small random reads and writes, where latency drops 12–28 %. The sequential loss appears only on the RAM disk (no device limit, the queue then parallelises decryption); on the real NVMe it vanishes. The installer now writes `rd.luks.options=discard,no-read-workqueue,no-write-workqueue` (fresh install and preserved encrypted home). Kernel arguments, not the LUKS2 header: one `rpm-ostree kargs`/`bootc` edit reverts it, and preserved headers are never rewritten. `tests/vm_check.py` asserts both flags in `dmsetup table` on encrypted installs. Existing installs are unchanged.
2. Pre-select "encrypt + TPM2 + PIN" on machines with TPM 2.0 (user-visible default **[gate]**).
3. School fleet (2.0): unattended TPM2 unlock is only meaningful with PCR 7 bound to a **Secure Boot ON** chain. It therefore depends on §0.2's Secure Boot work.
   - Student home: ephemeral, reset at login.
   - Admin home: `systemd-homed`/fscrypt keyed to the admin password.

---

## 5b. tamagi-welcome on Kirigami (owner decision 2026-12-07)

The first-login window, the live installer and the sudo password dialog moved
from libcosmic to Kirigami, so they look and behave like the rest of Plasma.

- **Stack:** Rust with `cxx-qt` 0.10 (KDAB, the stack KDE documents for Rust
  apps) and `cxx-kde-frameworks` pinned to commit `092cf13` (KIconTheme,
  KStyleManager, KCrash, KI18n). Both were approved by the owner. Qt, Kirigami,
  Kirigami Addons and the KDE QML style are already in the image, so it does
  not grow; the libcosmic git dependency and the COSMIC theme build stage are
  gone.
- **Shape:** the logic is two state machines with no toolkit in them
  (`welcome/src/firstrun.rs`, `welcome/src/installer.rs`, with unit tests);
  `*_qobject.rs` hand their state to QML as JSON and take actions back. The
  windows are `welcome/qml/*.qml`, drawn with FormCard and the Plasma colour
  scheme (Ipê dark or light).
- **Translations:** our texts stay in the TSV catalogs (`i18n`); KI18n only
  serves the KDE components' own texts.
- **Tests:** `tools/screenshots.sh` runs the image's own binary inside the
  image with Qt offscreen; each scenario is a script the window runs itself
  (`act`, `type`, `click`, `shot`, `state`), so no pointer coordinates are
  left to recalibrate when the layout changes.

## 5c. KDE-first pass (owner decisions 2026-12-07, from newpropos.md)

- **Konsole is the system terminal** (Super+Enter, menu, panel, xdg-terminal-exec),
  in place of Ptyxis, in both editions. It starts on a "Tamagi" profile whose
  colour scheme and font `tamagi-theme` keeps in step; the image ships the Ipê
  one in `/usr/share/konsole`. foot stays for the instant popups. Ptyxis's
  podman/distrobox tabs are lost; `tamagi dev` and the distrobox wrappers cover
  that flow.
- **Plasma System Monitor** in both editions; Mission Center left the catalog and
  `Super+Shift+M` opens the Plasma one.
- **Tamagi Status** (`tamagi-status/`, `org.tamagi.Status`): a read-only Kirigami
  window with os-release and the bootc deployments (running, waiting for the
  next boot, rollback), read from the status copy the system publishes in
  `/run/tamagi/bootc-status.json` (no root needed). Built in the image next to
  tamagi-welcome, sharing its i18n and JSON modules; also a Flatpak manifest
  (`tamagi-status/flatpak/`).
- **Local AI widget** (`org.tamagi.aistatus`) on the DxAI panel: server state,
  loaded model, performance profile and the AI autopilot, from
  `tamagi ai status --json`. It changes only what is clicked (start the
  server, the autopilot through pkexec, the AI popup, the chat).
- **Tamagi theme** (yellow, black and salmon, by Qwen Code) and `gocryptfs` for
  Plasma Vault. The default theme stays Ipê.
- **KDE Partition Manager — evaluated, not adopted.** It is a KDE Gear app; as a
  Flatpak it cannot touch disks, so it would be a fourth RPM exception after
  Dolphin, Spectacle and Konsole (plus `kpmcore`). gnome-disk-utility does more
  of what Tamagi users need from a disk tool (format a USB stick, restore an
  image, SMART data, benchmark) and SMART alerts already come from
  plasma-disks. Revisit only if `gtk4`/libadwaita can leave the image, which
  gnome-disks also keeps.

## 5–6. UX/UI and "Tamagi launcher: only a launcher, never a bar"

**From 1.7.5 (Plasma):** the bar is Plasma's bottom panel (Kickoff with the Tamagi icon, pinned apps, tray, clock), built by the `org.tamagi.desktop` look-and-feel `layout.js`. The launcher is `tamagi-launcher-plugin` behind a KRunner D-Bus runner (`/usr/libexec/tamagi/krunner-tamagi`, `org.tamagi.launcher`), opened with `Meta+A` / `Alt+Space`. `tamagi panel` is retired, and `tamagi menu` opens KRunner. The plugin's pop-launcher protocol and its `plugin.ron` stay in the crate, so the published launcher still works on COSMIC. The text below records the 1.7.4 (COSMIC) analysis that led to the rule.

In 1.7.4 Tamagi exposed overlapping launch surfaces:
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
   - **Done (2026-12-06):** `m3::mix` now interpolates in Oklab; new `m3::contrast` (WCAG 2.x) and `m3::readable`, which keeps the theme hue/chroma and moves only Oklab lightness until text reaches 4.5:1 and icons 3:1 on their surface. Applied to the step label, error text and the hero/notice icons, so a light accent (e.g. the Ipê gold on the light theme) stays legible. Checks: 4 new unit tests (Oklab round trip, perceptual midpoint, WCAG reference ratios, readable keeps good colours and fixes light accents on light and dark surfaces), `just dev-test` all suites green, `just test-installer-ui` 19 pages in both themes. First-login window (`app.rs`): every page heading is now the installer's `m3::hero` (tonal circle + page icon), and the browser choice is the M3 segmented list with a tonal selected item and the size as trailing text. New `just test-firstrun-ui` renders its 10 pages in both themes (same harness as `test-installer-ui`, which now also installs Tamagi's own icons so the `tamagi-menu` hero is no longer blank in the shots). Browser *method* list kept as is (its badges teach the install methods). **5-step installer: done in 1.7.5** (Welcome → Account and region → Disk and encryption → Review → Install). The merged pages put their two halves side by side, each column scrolling on its own, under a one-line subtitle instead of the hero; the TPM PIN fields sit in view at 920×700. `test-installer-ui`: 17 pages in both themes, answers complete. The live media boots into a KWin session with only the installer; closing it opens Plasma. Original note: **deferred after reading the code.** Merging Disk + Encryption puts the TPM PIN fields below the fold at 920×700 (they follow the disk list, the unlock card and the other-disks choice), which breaks this item's own acceptance criterion; merging Region + Account needs the full-height time-zone list capped. Both also need the screenshot walk to scroll the page. Revisit with a layout that keeps every field above the fold (e.g. encryption as a side panel at ≥ 920 px), not as a rushed change to the most critical user path.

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
| BUG-47 | 2 | `build_files/12-kernel.sh` | BUG-27's fix still stalled the build: on 2026-12-07 the base shipped 7.3.7 while updates had 7.3.8 and `kernel-devel-7.3.7` had left the mirrors (not yet in updates-archive) | **Fixed by the newest-kernel policy:** the build swaps the base kernel for the newest Fedora one (packages without scriptlets, then `depmod`), whose headers are published together with it. 50-branding.sh compares the new initramfs against the base's dracut module list, saved in `/run`, since the base initramfs no longer exists |
| BUG-29 | 3 | `ai` `download()` / `cmd_pull` | a Hugging Face `/blob/` link downloads the web page with HTTP 200, and `tamagi ai pull` installed it as `<name>.gguf`. Found on the owner's machine: `Ornith-1.5-9B-BF16.gguf` was 208 KB of HTML, and `llama-server` logs `invalid magic characters: '<!do'` at every start | **Fixed** (`/blob/` → `/resolve/`; a download without the `GGUF` magic is deleted with a clear error; tested against a served HTML file) |
| BUG-30 | 1 | `agent-jail`, `egress-guard --bridge`, `agent-manager --offline` | The local llama.cpp model was unreachable from airgapped agent jails. `--offline` unshared the network with nothing forwarded, and egress-guard jails set `NO_PROXY=127.0.0.1`, so clients bypassed the proxy and hit the jail's empty loopback. Found when the owner ran Ornith as the task queue said (`000` inside, `200` on the host) | **Fixed:** the bridge tunnels `127.0.0.1:9931` inside the jail through a `CONNECT` on the guard, which allows only the host's `127.0.0.1:9931`. `--offline` runs a `--local-only` guard: no internet, local model only. Tested end to end with the real `agent-manager` (offline: model `200`, internet blocked; egress: model `200`, allowed API reached, unknown domain blocked) |
| BUG-31 | 1 | `agent-manager` `start_egress_daemon` | The guard was started inside `$( … )`. The backgrounded daemon kept the command substitution's pipe open, so `tamagi ai run --shadow` / `--egress-guard` hung before starting, and `EGRESS_PID` never reached the cleanup trap (leaked daemon) | **Fixed:** called directly (sets `EGRESS_SOCK`), daemon output detached; guard runs wait for the jail so the EXIT trap stops the daemon (0 leftovers in the test) |
| BUG-32 | 2 | `ai` `cmd_pull` / `resolve_hf` | Split GGUFs (`*-00001-of-0000N.gguf`) were not understood: `pull` fetched only the named part, `resolve_hf` skipped models that exist only split, and the router listed every part as a separate model, so a half-downloaded set looked installed and failed at load time (`failed to load GGUF split`) | **Fixed:** naming any part fetches the whole set into `~/.local/share/tamagi/model-parts` (outside `--models-dir`), checks free space, merges with `llama-gguf-split --merge` into one `<stem>.gguf` and deletes the parts; `resolve_hf` prefers single files and accepts part 1 of a split. Tested end to end with a 3-part GGUF over local HTTP (pull by part 2 → one merged model, 3 tensors; second pull idempotent) |
| BUG-33 | 1 | `Containerfile` llama stage | The pinned llama.cpp `v1.0.0` cannot load Qwen4 (`unknown pre-tokenizer type: 'qwen4'`); support landed in ggml-org/llama.cpp#33626, release `v1.1.1` | **Fixed (`bb339e3`):** `LLAMA_CPP_REF=v1.1.1`, verified against commit `1579b025` at build time; stage built and Qwen4-35B-A3B UD-Q4_K_M served from it (4k prompt 124 tok/s, generation 16.8 tok/s, 31 GB RAM + 8 GB VRAM) |
| BUG-34 | 1 | `system-update`, `secureboot-guard`, `tamagi-boot-report` | `notify-send` blocks on D-Bus activation when no notification daemon answers (seen under Plasma in the upgrade VM). `system-update --now` never returned, so the automatic update service could hang | **Fixed:** every notification is wrapped in `timeout 10`. `test-upgrade` and the COSMIC 1.7.4 → Plasma upgrade: `RESULT: ok` |
| BUG-35 | 2 | `build_files/50-branding.sh` | `lsinitrd … \| grep -q` under `pipefail`: `grep -q` exits at the first match, `lsinitrd` gets SIGPIPE, and the check reports "missing" for a present file | **Fixed** (listing read into a variable first) |
| BUG-36 | 2 | `build_files/packages-skl.txt` | `fd` came only as a dependency of `pop-launcher`; dropping COSMIC silently removed it from SKL (`test-skl` 403/1) | **Fixed** (`fd-find` listed explicitly; `test-skl` 405/0) |
| BUG-37 | 3 | `tests/image.sh` | `$K` / `$LNF` were not exported, so quoted `bash -c` checks read them empty (same class as BUG-19) | **Fixed** (exported) |
| BUG-38 | 3 | `tamagi-gaming` | the `›` separator in a user string matched `ú` in the C-locale accent check (false positive) | **Fixed** (string uses "(Display)") |
| BUG-39 | 2 | `plasma-pin`, `cosmic-to-plasma` | On the first Plasma login after the COSMIC update, the migration runs from autostart while plasmashell may still be loading its layout (it waits for the activity manager). `plasma-pin` counted any successful `evaluateScript` as applied, even with no task manager yet, and the migration then set its once-only stamp, so the old dock's apps could be lost for good. No test exercised the dock step in a live session | **Fixed:** the script reports how many task managers it changed and 0 is a failure; new `plasma-pin wait`; the migration waits up to 90 s for the panel and, if it never appears, retries at the next login. New `tests/desktop.sh` check runs the dock migration in a live session (COSMIC ids mapped, unknown apps skipped, no duplicates). Full build: `test` 438/0, `test-desktop` ok with the new check |
| BUG-40 | 2 | `firstboot` (SKL autologin) | The Plasma Login port set `Relogin=true`: every time the student logged out, Plasma logged the student straight back in. The admin never reached the login screen, and switching user is locked for the student by the Kiosk. COSMIC's greetd `initial_session` logged in once per boot | **Fixed:** `Relogin=false`; asserted in `tests/image.sh` (SKL firstboot) and `tests/vm_check.py`. Full build: `test-skl` 405/0, `test-iso-skl` ok |
| BUG-41 | 3 | `tamagi-skl panel-lock` | The Kiosk file was immutable, but its directory `~/.config/environment.d` was not. The student owns `~/.config` and could rename the directory away (a rename needs no write access to the file), escaping the panel lock at the next login | **Fixed:**
  - The directory is immutable too.
  - `panel-lock` installs a `user@<student uid>.service` drop-in, `ExecStartPre=-+tamagi-skl panel-repair`. It re-applies the lock as root before every student login, before the user manager reads `environment.d`. Renaming or replacing `~/.config` therefore lasts only until the next login. It also removes any other file the student put in `environment.d`, and moves symlinks aside instead of following them. The `-` keeps a failed repair from blocking the login.
  - `panel-unlock` removes the drop-in.
  - Checked by `tests/image.sh` (SKL): symlink to another directory, stray override file, unlock and relock. Checked by `tests/vm_check.py`: rename `~/.config`, restart `user@`, file immutable again and `XDG_CONFIG_DIRS` in the user manager.
  - **Accepted residual:** Kiosk is a deterrent, not a security boundary. A student with a terminal can still start `plasmashell --replace` with another `XDG_CONFIG_DIRS` for that session. That gains no privilege: there is no sudo, and the next login restores the lock. |
| BUG-42 | 1 | `welcome/src/setup_system.rs` `apply_keyboard` | The installer still wrote the chosen keyboard to COSMIC's `xkb_config`. Under Plasma the live session kept the US layout, so a user who picked, say, `br` typed the disk and account passwords with the wrong layout and would type them differently at the first boot | **Fixed:** `kwriteconfig6 --notify` on `kxkbrc` (KWin 6 ignores the old `org.kde.keyboard.reloadConfig` signal and a hand-made KConfig notify; both tried in a live session). `tests/desktop.sh` switches br → us intl → back to us and reads KWin's layout over D-Bus; unit test for the fallback file |
| BUG-43 | 3 | `welcome` (`write_clock`), `catalog.rs` test, strings | Leftovers of COSMIC: the 12/24 h choice went to the COSMIC clock applet (dead: Plasma's clock follows the region with `use24hFormat=1`); two user-facing hints named COSMIC Settings and COSMIC Files; a stale unit test still required Flatseal to be an essential | **Fixed:** writer removed; hints name System Settings and Dolphin (pt/es/fr); `flatpak-kcm` (Flatpak permissions in System Settings) listed explicitly in the DxAI packages and checked in `tests/image.sh`, so Flatseal stays optional |
| BUG-44 | 3 | `welcome/tools/stubs` | The first-login screenshot harness has no `foot`, so the TPM step (`foot -- tamagi sys setup tpm-unlock pin`) failed there, and the "happy path" shot `8-done` showed "Finished, but not everything was installed" (since the TPM step moved into foot in 1.3). Not a product bug, but it hid the success page from review | **Fixed:** a `foot` stub runs the command after `--`; `test-firstrun-ui` now shows "Your apps are ready" |
| BUG-45 | 2 | `agent-local` `is_read_only` | The allowlist matches by prefix, and `("sys", "diff")` accepts a source argument that may be a URL: `tamagi sys diff https://…` runs `curl` without asking. An agent could reach any HTTPS host (and put data in the URL) through a command classified as read-only. Found while preparing task O6 for Ornith; also, the retired `sys desktop panel` entries were still listed | **Fixed:** `sys diff` with any `://` argument needs approval (bare and local-file diffs stay read-only); the panel entries removed; 2 unsafe + 2 safe cases added to the classifier test. `tests/image.sh` with the file mounted: 438/0 |
| BUG-46 | 2 | `nvidia-setup` | The NVIDIA catalog entry layered `nvidia-vaapi-driver`, a package that does not exist on Fedora 45 (the name is `libva-nvidia-driver`), so the install failed; it also had no kernel module | **Fixed:** replaced by the `tamagi-nvidia` image flow (§2.3) |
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

**Full chain on `bb339e3` (2026-12-06, base kernel `7.3.7-300.fc45`, first real build after BUG-27's mirror window):**
- `just lint` → `build` (24 min; `bootc container lint` 13 passed) → `test` **445 ok, 0 failure(s)** → `build-skl` → `test-skl` **409 ok, 0 failure(s)** → `build-iso` (5.9 GiB, SHA-256 `6b3ed884…a089`; two editions, no `skl-os`) → `test-iso` → `test-iso-skl`: all `OK`.
- This validates in a real build: BUG-27 (exact `kernel-devel` pin, kernel unchanged mid-build), the single SKL image and its branding, the BUG-30/31 jail tunnel files, and llama.cpp `v1.1.1` (BUG-33).
- Benign, pre-existing: `dracut-install: ERROR: installing '/root'` during the `50-branding.sh` initramfs rebuild (`/root` is a symlink to `/var/roothome` in bootc images); the initramfs is produced and the installed VM boots.
- `test-upgrade` (update staged, atomic switch, automatic rollback of a bad image) and `test-preserve-home` on this ISO: `RESULT: ok`.

**Full chain on the Plasma working tree (2026-12-06, after BUG-34–38; BUG-39 validated separately, see its row):**

| Step | Result |
|---|---|
| `just lint` | ok |
| `build` + `test` | 438 ok, 0 failure(s) |
| `test-desktop` | KWin + plasmashell, Tamagi menu icon and pins |
| `build-skl` + `test-skl` | 405 ok, 0 failure(s) |
| `test-installer-ui`, `test-firstrun-ui` | ok |
| `build-iso`; `test-iso --luks`, `test-iso-skl`, `test-preserve-home` | ok |
| `test-upgrade` (Plasma → Plasma) | 35 checks ok |
| Upgrade from the 1.7.4 COSMIC ISO to the Plasma image | 35 checks ok: Plasma Login active, `/var/home` preserved, bad image quarantined and rolled back |

Not run: `just vm` (bcvk) has not booted an image yet.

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
- G3: an MTP speculative-decoding benchmark script for the shipped `mtp-*.gguf` drafts — **script written** (`tools/ai-spec-bench.sh`, ShellCheck-clean); owner decision 2026-12-06: **MTP stays disabled by default** (enable per-user via the presets INI only).
- G4: the catalog trim proposal.

Track O adds O7: prefer the MoE preset on AMD APUs. **Done:** on an AMD GPU with under 4 GiB of VRAM, `tamagi ai recommend` picks the largest general MoE that fits (32 GB: `gemma26`, 48 GB: `grande`, 24 GB: `gpt-oss`); machines with a dedicated GPU keep the old pick. Ornith's output was lost before review, so it was written by hand.

**Runs on the owner's machine (2026-12-06).** Each ran on a second `llama-server` (CPU only, port 9941), so the shared server and the agents using it were left alone. A Ryzen 7 5700 manages about 2.5 tok/s for a 9B model.
- **O6 (allowlist review), Ornith-1.5-9B Q4_K_M:**
  - Without `--reasoning-budget`, all 6,000 tokens went to `<think>` and no answer came out. With `--reasoning-budget 2048` it answered in 28 min.
  - It flagged `sys diff`, the right entry for the wrong reason: it said `apply` writes, but `diff` returns first. The real risk is the URL download, found by review as BUG-45.
  - False positive: `update quarantine`, which only lists.
  - It missed the retired `panel` entries and invented a `tamagi-theme panel` command for them.
  - Verdict: useful triage, not a substitute for review. Keep the reasoning budget on agent runs.
- **G2 (translation review, input 1: the strings changed on this branch), Gemma 4 12B UD-Q5_K_XL:**
  - 18 min on CPU, 1,127 tokens, one finding. It was real: an older duplicate of the "Themes and wallpapers" hint ("Colours and Wallpaper", used by `tamagi-firstrun`) translated `fondos` instead of `fondos de pantalla`.
  - Fixed by unifying both hints on Plasma 6's "Colors & Themes" name and removing the duplicate from the TSVs.
  - No false positives. The 100-line slices of G2 remain in the queue.
- **O4 (`--cache-ram` scaled to RAM), Ornith-1.5-9B:**
  - 24 min on CPU. The logic was right: it validates the override and falls back to 1024 / 2048 / 4096 MiB for ≤ 16 / ≤ 32 / more GB.
  - The diff headers were malformed, so the change was applied by hand.
  - Checked with fake `MemTotal` values (8, 16, 32, 64 GB) and the overrides `512`, `-1` and `abc`.
- **G4 (preset catalog trim), Gemma 4 12B:**
  - 49 min on CPU. It proposed 16 of 30 rows, with `ornith` added and every Gemma QAT entry and `qwen3-emb` kept.
  - Not applied (Gate 6, owner decision). Its "removed" list contradicts its table (`mistral-24b` is both), some size labels are odd ("(24B)" on the 26B MoE), and it drops `qwen35-9b`, the model the owner's agents use today.
- Also done: O1, the lint gate written by Ornith (`bb339e3`), and G3, `tools/ai-spec-bench.sh`. O7 is done too. Open: O2, O3, O5 and G1, the G2 slices and G4 (owner decision).

---

## 9. Owner decisions (2026-12-06)

All gates **approved** by the owner, with one clarification:

1. **Gate 1 — Base:** all editions stay on `fedora-bootc`; CentOS only on the §0.1 triggers.
   - **Done:** the school editions merged into one image named **SKL** (school + skills).
   - Edition id `skl`, `ghcr.io/wes-tamagi/skl`, on Tamagi's version and codename.
   - The `skl/` fork and the `skl-os` edition were removed, and the ISO carries two editions.
   - There was no transition period: no Tamagi-SKL installations were in use (owner).
2. **Gate 2 — Kernel / Secure Boot:** the official Fedora kernel stays. `v4l2loopback` moves to the catalog when the Secure Boot work starts. A pinned `sched-ext/scx` build stage for `scx_lavd` is approved (commit + checksum, per `AGENTS.md`).
3. **Gate 3 — Desktop:** ~~keep COSMIC~~ **superseded on 2026-12-06: KDE Plasma from 1.7.5** (gate 3b, §3.5). The points below still apply.
   - The rule "launcher, not a bar" is about `tamagi-launcher` being only a launcher (§5–6), **not** about removing the bar or the classic menu.
   - Keep the desktop-neutral boundary and the Fedora 46 checkpoint from §3 option C as engineering hygiene.
4. **Gate 4 — Launcher only:** cancel `cosmic-ext-tamagi-applet`. Phase 1 (prefix-free verbs, sub-items) **plus an "ask the local AI" option**, packaged standalone. Published as the GitHub pre-release [`tamagi-launcher-v1.1.0`](https://github.com/wes-tamagi/tamagi-OS/releases/tag/tamagi-launcher-v1.1.0).
5. **Gate 5 — Encryption:** encrypt everything (as today). Add `no-read/write-workqueue` after an `fio` measurement on the owner's hardware, and make TPM+PIN the pre-selected default when a TPM 2.0 exists.
6. **Gate 6 — AI + fixes:** the `ornith` preset, keeping Gemma QAT `Q4_0`, `--cache-ram` scaling, trimming the catalog, and committing the fixes (committed as `c9bf015`). `ornith`, `--cache-ram` and the trim proposal are queued for the local models (O4, O5, G4).
7. **BUG-18 — CJK fonts:** option B. CJK stays out of the image (en/pt/es/fr only), and the Japanese-fallback assertion in `40-desktop.sh` is dropped as intentional.
