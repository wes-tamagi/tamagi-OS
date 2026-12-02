# Architecture Recommendations — Tamagi OS (v1.7.2+)

Technical consolidation document with the audit of the current state of v1.7.2 (`origin/feat/v1.7-composefs-opencode-ux`) and the recommended plan for evolving the base, the CLI, and native COSMIC integration.

---

## 1. Current Base Diagnosis

The Tamagi base image is already **100% `quay.io/fedora/fedora-bootc:45`**, with no remaining dependency on `ublue-os/base-main`. Even so, the build keeps external couplings that must be managed explicitly:

| Layer | State in v1.7.2 | Source |
|---|---|---|
| **OCI base** | `quay.io/fedora/fedora-bootc:45` | Official Fedora |
| **`bootc` package** | Updated via `updates-testing` (`build_files/05-latest.sh`) | Fedora `updates-testing` |
| **Kernel + kmods** | Official Fedora kernel (`main`, native Secure Boot) + `v4l2loopback` built via RPM Fusion Free (`akmod-v4l2loopback`, without `ublue-os/akmods`) | Fedora + RPM Fusion Free |
| **Codecs & Steam** | RPM Fusion Free (codecs) + Nonfree (`steam` + `i686` libs in DxAI), disabled at runtime | RPM Fusion |
| **Extras** | Tailscale (`pkgs.tailscale.com`, disabled at runtime), 100% Flathub, SHA-256-verified binaries (`starship`, `btm`, `mise`, `Roboto Flex`) and in-house builds (`llama.cpp`, `cosmic-ext-classic-menu`, `welcome/`, `rust/`) | Pinned sources |
| **OCI rechunking** | `rpm-ostree compose build-chunked-oci --bootc` (`rechunk.sh`) | bootc/OSTree toolchain |

---

## 2. Base Decision: Fedora `bootc` vs. CentOS Stream `bootc` vs. openSUSE MicroOS

### Main recommendation

**Keep `fedora-bootc` + `composefs` + signed OCI delivery (`cosign`) for `Tamagi-DxAI`.** Do not migrate `DxAI` to CentOS Stream `bootc` and do not rewrite the system on top of openSUSE MicroOS.

### Technical and AI-agent comparison

| Criterion | Fedora `bootc` (current) | CentOS Stream `bootc` | openSUSE MicroOS |
|---|---|---|---|
| **Atomic model** | OCI + OSTree/`composefs` | OCI + OSTree/`composefs` | Btrfs snapshots (`transactional-update`) |
| **Cycle / stability** | Semi-annual (higher churn) | ~5 years (stable ABI/API) | Tested rolling release (openQA) |
| **COSMIC + Gaming + New kernel** | Excellent (Fedora + `akmods`) | Weak (requires packaging COSMIC, Mesa, and kernel) | Very good (Tumbleweed + OBS) |
| **On-demand native packages** | `systemd-sysext` (`tamagi-layer`) | `systemd-sysext` | `transactional-update` (native and robust) |
| **AI agents (determinism)** | Good, with some churn between Fedora releases | Excellent (minimal drift, server parity) | Very good + unified Btrfs rollback for OS/`/home` |
| **Signed *bit-for-bit* delivery** | Yes (`ghcr.io` + `cosign` + `bootc switch`) | Yes (`ghcr.io` + `cosign` + `bootc switch`) | Not in the classic model (`zypper` per machine) |
| **Best fit in Tamagi** | **Current `Tamagi-DxAI`** | **Future `SKL` / corporate / headless** | Only if OCI image distribution is abandoned |

### Guidelines per edition

1. **`Tamagi-DxAI`:** stay on `fedora-bootc`. The gain from reproducible OCI delivery across editions, whole-image `cosign` signing, native COSMIC, and the Vulkan/gaming/`sched_ext` stack outweighs the cost of tracking the Fedora cycle.
2. **`Tamagi-SKL` / `SKL` fork:** keep in the same `Containerfile` while COSMIC lacks sustainable official packaging on CentOS Stream. Reevaluate `centos-bootc` only if the school/corporate focus demands a 5-year cycle without gaming or the OGC kernel.
3. **MicroOS:** ruled out as a migration target while image-based OCI delivery (`bootc`) remains a product pillar.

---

## 3. Base Hardening and Supply Chain Cleanup

1. **Remove the `updates-testing` dependency for `bootc`:** in `build_files/05-latest.sh`, return to the stable `updates` repository as soon as the required `bootc` version is promoted, avoiding coupling boot stability to testing packages.
2. **Formalize the `ublue-os/akmods` policy:**
   - **Pragmatic path (recommended today):** keep `ghcr.io/ublue-os/akmods` as an explicit, documented dependency for the OGC kernel + `v4l2loopback`.
   - **Full independence path (future):** only build/sign the OGC kernel and kmods in an in-house pipeline if the project requires its own MOK key and zero dependency on Universal Blue artifacts.
3. **Migrate legacy metadata:** replace `/usr/share/ublue-os/image-info.json` with `/usr/share/tamagi/image-info.json` in `build_files/50-branding.sh` and `tests/image.sh` *(pending owner approval)*.

---

## 4. `tamagi` CLI Consolidation

The unification into 5 top-level commands (`update`, `pkg`, `ai`, `dev`, `sys`) is already complete (`tamagi-install`, `tamagi-remove`, `tamagi-ai`, and `tamagi-agent` have already been removed from `/usr/bin/`).

### Recommended pending item *(pending owner approval)*

- **Move the 34 `tamagi-*` scripts from `system_files/usr/bin/` to `system_files/usr/libexec/tamagi/`** (following the pattern already adopted by `/usr/libexec/tamagi/ai` and `/usr/libexec/tamagi/tamagi-boot`).
- Update `exec_helper` in `rust/tamagi/src/main.rs`, systemd units, `.desktop` files, and `tests/image.sh`.
- **Benefit:** clean `$PATH`, shell autocomplete without 34 duplicate commands, and a truly unified public surface under `tamagi`.

---

## 5. Replace `tamagi-menu` (GTK4/Python) with `cosmic-launcher` + COSMIC Applet

Today the desktop runs **3 simultaneous menus** (`cosmic-ext-classic-menu`, resident `cosmic-launcher`, and resident `tamagi-menu --service` in Python/GTK4). `tamagi-menu` is 945 lines of Python + GTK4 + libadwaita, uses ~50–70 MB of idle RAM from login, and requires `pkill`/`setsid` in `tamagi-lang` plus a tiling exception.

The central asset is `/usr/share/tamagi/actions.toml` (also consumed by `tamagi ai ask`), which must be **kept intact**.

### Phase 1 — Native `pop-launcher` plugin in Rust (high ROI)

- Create a small static Rust binary (`rust/tamagi-launcher-plugin/`, ~150–200 lines) built in the `tamagitools` stage of the `Containerfile`.
- Install it in `/usr/lib/pop-launcher/plugins/tamagi/` with `plugin.ron` (e.g., `t ` prefix or integrated search), speaking JSON-lines over `stdin`/`stdout` with `cosmic-launcher`.
- Read `/usr/share/tamagi/actions.toml` and the `pt/en/es/fr` translations directly.
- Destructive actions use confirmation in a `foot` popup (`gum confirm`), eliminating the embedded GTK4 dialog.
- Once validated in real use: remove `system_files/usr/bin/tamagi-menu`, `tamagi-menu-service.desktop`, `org.tamagi.Menu.desktop`, and the daemon reload in `tamagi-lang`.
- **Immediate gains:** zero extra daemon in RAM (~50–70 MB freed), -945 lines of Python/GTK4 UI, 100% native COSMIC look (Ipê theme, Wayland layer-shell, keyboard focus).

### Phase 2 — Native `libcosmic` panel applet (optional, when live status in the bar is wanted)

- Create a single COSMIC panel applet (`cosmic-ext-tamagi-applet`, in Rust/`libcosmic`, built in the same `rustdesk` stage as `tamagi-welcome`) for:
  - Live status indicators (update ready for reboot, local AI active, boot alert).
  - **2-click DNS selector** (replacing the GTK4 GUI in `system_files/usr/bin/tamagi-dns`).
  - Quick system shortcuts (power, privacy, theme).
- **Architectural bonus:** with `tamagi-menu` in `cosmic-launcher` and the `tamagi-dns` GUI migrated to the `libcosmic` applet, it becomes possible to **remove `gtk4` and `libadwaita`** (and shrink the Python GUI stack) from the base image, leaving the desktop **100% Rust + native COSMIC**.

*Note:* `cosmic-ext-classic-menu` (Start button in the bar, `Super+Space`) is independent of this migration and can be kept for users who prefer the classic Start menu.

---

## 6. Prioritized Execution Checklist

### Completed
- [x] Update headers and docs from `ublue-os/base-main` to `fedora-bootc` (`Containerfile`, `skl/Containerfile`, `AGENTS.md`, `skl/README.md`, `README.md`).
- [x] Remove dead steps inherited from Universal Blue (`ublue-os-just` in `build_files/10-packages.sh`, `luks-enable-tpm2-autounlock` in `build_files/90-finalize.sh`).
- [x] Fix outdated comments (`build_files/packages.txt`, `rust/tamagi/src/main.rs`) and the `unused_mut` warning in `rust/tamagi/src/pkg.rs`.
- [x] Migrate `/usr/share/ublue-os/image-info.json` → `/usr/share/tamagi/image-info.json` (`build_files/50-branding.sh`).
- [x] Move internal `tamagi-*` helpers (33 scripts + `tamagi-doctor` + `tamagi-why`) from `/usr/bin/` to `/usr/libexec/tamagi/`, unify `tamagi ai antigravity`, and enable immediate single-Tab completion (`show-all-if-ambiguous`).
- [x] Implement Phase 1 of the `pop-launcher` plugin in Rust (`rust/tamagi/src/launcher_bin.rs`, `/usr/lib/pop-launcher/plugins/tamagi/plugin.ron`) and remove the resident Python/GTK4 `tamagi-menu` daemon while keeping the COSMIC panel + `cosmic-ext-classic-menu` Start menu.

### Remaining future steps (pending owner approval)
1. [ ] Evaluate Phase 2: `libcosmic` panel applet absorbing live status + DNS selector to eliminate `gtk4`/`libadwaita` from the image.
2. [ ] Revisit removal of `--enablerepo=updates-testing` for `bootc` in `build_files/05-latest.sh` once the stable version reaches parity.
