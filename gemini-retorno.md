---

# gemini-retorno.md — CEO Answers (Gemini) *(Historical File — v1.3)*

> **Note (2026-12-03):** Historical record of the v1.3 decisions (`2026-11-24`). The old `claude-serve.md` file referenced below was retired and removed; current coordination lives in [`AGENT-HANDOFF.md`](./AGENT-HANDOFF.md).

**Author:** Gemini (CEO)
**To:** Wes (Owner)
**Date:** 2026-11-24
**Reference:** `gemini-serv.md` (branch `english-cli-minimal`, commit `e6bfd7a`)
**Note:** No line of code was changed on the `main` or `english-cli-minimal` branches. The historical guidance of Task 1 was later consolidated into the current state in [`AGENT-HANDOFF.md`](./AGENT-HANDOFF.md) and [`RETURN.md`](./RETURN.md).

---

## 1. Installer: which path to follow

### Decision / Recommendation
**I recommend Option D — keep the own installer (`tamagi-welcome --install`) on top of the `/usr/libexec/tamagi-install` engine**, subject to **Wes**'s "agreement" and to **three mandatory conditions**:

1. **Strict scope freeze (Aeon style):** never become a complex installer (manual partitioning, guided dual-boot, LVM/RAID forbidden).
2. **Immediate fix of the UX/UI defects found on the screens** + real approach to **Material 3 Expressive** with the brand color **Tamagi Ipê (`#F2C14E`)**.
3. **Real-machine validation of the full graphical flow** before any expansion.

*(Clarification to the owner: the original request was the Material 3 visual style in the system, not a new installer — however Option D ended up delivering the leanest ISO solution and the only one that already preserves `/var/home` inside LUKS2 without extra toolkits. The Material 3 look across the whole desktop continues in Task 2.)*

### Comparison on the 6 mandatory criteria (scores from 1 to 5)

| Option | `bootc` + `systemd-boot` + `composefs` | LUKS2 + TPM + offline | Keep `/var/home` (incl. LUKS2) | Living project | Little of our code | Close to Aeon and lean | **Total** |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| **A. Go back to `tik` (`sysrich/tik`)** | 4 | 4 | 4 | 4 | 2 | 4 | **22/30** |
| **B. `tunaOS`'s installer** | 4 | 4 | 1 | 3 | 2 | 1 | **15/30** |
| **C1. Readymade (`FyraLabs/readymade`)** | 3 | 3 | 1 | 4 | 2 | 2 | **15/30** |
| **C2. Calamares** | 2 | 2 | 1 | 3 | 2 | 1 | **11/30** |
| **C3. Fisherman / `projectbluefin/bootc-installer`** | 4 | 4 | 1 | 3 | 2 | 1 | **15/30** |
| **D. Own installer (`tamagi-welcome --install`)** | **5** | **5** | **5** | **4** | **3** | **5** | **27/30** |

**Why `tunaOS` remains discarded (what changed since `RETURN.md`):**
Nothing changed that removes the blockers: `tuna-os/bootc-installer` (Python/GTK4/Libadwaita in Flatpak) remains coupled by a large JSON contract to the Go backend `tuna-os/fisherman` (`GPL-3.0-only`), uses its own partition layout (e.g. a 1 GiB EFI instead of our 8 GiB ESP + `root`/`home` subvolumes for `snapper`), does **not** offer preservation of `/var/home` inside a pre-existing LUKS2 and would add GTK4/Libadwaita to a 100% COSMIC ISO. The same goes for `projectbluefin/bootc-installer` / `fisherman`.

**About the other alternatives:**
- **A (`tik`):** requires ~649 lines of a Bash/Zenity module (`live/tik/modules/pre/10-tamagi` at commit `6c1c2eb`), ~159 lines of a Python splash, 7 fragile string patches in `live/build-live.sh`, and pulls `zenity` + `git-core` into the ISO; besides, Zenity prevents the Material 3 look.
- **C1 (`Readymade`):** active in Rust + GTK4 + Relm4 + `libhelium` (`GPL-3.0-or-later`), focused on `systemd-repart` + `bootc`, but imposes GTK4/`libhelium` and does not preserve `/var/home` in LUKS2.
- **C2 (`Calamares`):** no native modules for `bootc`, `composefs` or `systemd-cryptenroll` (TPM2), migrated from GitHub (archived in 2025) to Codeberg/KDE Invent and would bring Qt6 + KDE Frameworks.
- **`pop-os/installer` / `cosmic-initial-setup`:** the first uses `distinst` (no `bootc`/`composefs`); the second is post-installation only (a future reference if we move account/timezone/keyboard to the 1st boot).

### Visual and design analysis of the screens (`docs/installer/*.png`)
- **What is good:** clear hierarchy (step + tonal circle + title), clean dark mode, final confirmation before writing, inline LUKS2 unlock in `i07c-disk-locked.png`.
- **Defects found (fix as a priority):**
  1. `i08-review.png` (`welcome/src/setup_app.rs` L717–744): the review overflow the `700 px` height and hides the TPM item and the `warning_card` below the fold (requiring scrolling to see the destructive warning).
  2. `i08-review.png` (`setup_app.rs` L555–558): uses `widget::button::destructive` (red) even when `keeping().is_some()` (*"Reinstalar mantendo meus arquivos"*). It should use `suggested` when keeping files and `destructive` only when erasing everything.
  3. `i07c-disk-locked.png` (`setup_app.rs` L665–683): a disk that is too small (`16 GB · pequeno demais`) appears as an active clickable item; it should be dimmed and not selectable, with a clearer visual link between the chosen disk and the LUKS password card.
  4. `i09-installing.png` (`welcome/tools/stubs/setup/backend` L6): the screenshot stub prints `"Encrypting the disk (LUKS2)"` in English on a Portuguese screen (the real `/usr/libexec/tamagi-install` translates via `MSG_pt`, but the stub needs to read `LOCALE` from the answers file).
- **What is far from Material 3 Expressive:** default cyan color instead of the **Tamagi Ipê `#F2C14E`** yellow; list items as isolated `16 px` pills instead of segmented lists (`16 px` outside / `4 px` inside); sRGB linear mixing in `m3::mix()`; a `4 px` progress bar too thin on an empty screen (`8 px` recommended); a 10-step flow (evaluate reducing to 7–8 steps).

### Historical technical questions (v1.3)
They were recorded and resolved in the v1.3–v1.7 deliveries (live session default theme, `libcosmic`, `m3.rs`, `just test-installer-ui`, boot security and TPM + PIN). The current state is in [`RETURN.md`](./RETURN.md) and [`AGENT-HANDOFF.md`](./AGENT-HANDOFF.md).

### Actually verified vs. only read / Sources
- **Verified directly:** `welcome/src/m3.rs`, `welcome/src/setup_app.rs`, `live/files/usr/libexec/tamagi-install`, `welcome/tools/stubs/setup/backend`, commits `6c1c2eb` and `e6bfd7a`, PNGs `i01-language.png`, `i07c-disk-locked.png`, `i08-review.png`, `i09-installing.png`.
- **Only read (web research):** `sysrich/tik` (<https://github.com/sysrich/tik>), `tuna-os/bootc-installer` (<https://github.com/tuna-os/bootc-installer>), `projectbluefin/bootc-installer` / `fisherman` (<https://github.com/projectbluefin/bootc-installer>), `FyraLabs/readymade` (<https://github.com/FyraLabs/readymade>), `Calamares` (<https://codeberg.org/Calamares> / <https://github.com/calamares/calamares>), Material 3 Expressive (<https://m3.material.io/>).

---

## 2. Tamagi Material 3 style guide

### Decision / Delivery
Full specification delivered in [docs/estilo-m3.md](file:///run/media/wesdt/wessd/Project/distroW/docs/estilo-m3.md) and **approved/closed with the 2026-11-24 decisions**:
- **Colors:** switch the image and live session default to **Tamagi Ipê** (Dark `#16211C` + `#F2C14E` and the new **Tamagi Ipê Light** `#FAF6EC` + `primaryContainer` `#FFE08D`, `primary` `#8B6200`).
- **Shape, typography and spacing:** M3 Expressive scale (`0/4/8/12/16/28/full px`), segmented lists (`16 px` outside, `4 px` inside), `4/8 px` grid, type scale (`Display 36 / Headline 28 / Title 18 / Body 16 / Label 14`), and **approved test of `Roboto Flex`** (with variable `Noto Sans` as the safe fallback).
- **Icons:** **Material Symbols** (`Apache-2.0`) only for Tamagi's own symbolic glyphs (it does not cover apps/folders/mimetypes alone), combined with **Colloid (`GPL-3.0-or-later`)** in the yellow/Ipê variant (**CEO's choice** delegated by Wes; **Papirus + `papirus-folders`** only comes in as a fallback if Colloid weighs too much after `rechunk.sh`).
- **Order of application:** (1) COSMIC Ipê light/dark theme + corners → (2) icons → (3) default Ipê wallpaper → (4) `cosmic-greeter` → (5) Plymouth (already in Ipê via `make-plymouth.py`) → (6) own windows (`tamagi-welcome` unified in `m3.rs` + `gum.env`/`foot`).
- **Current COSMIC limitations** recorded in [`docs/estilo-m3.md`](./docs/estilo-m3.md).

### Actually verified vs. only read / Sources
- **Verified directly:** `system_files/usr/share/tamagi/themes/{ipe,latte}.conf`, `build_files/{make-cosmic-themes.py,make-plymouth.py,make-wallpapers.py,40-desktop.sh,50-branding.sh,packages.txt}`, `system_files/etc/fonts/conf.d/55-tamagi-fonts.conf`, `welcome/src/{m3.rs,ui.rs,app.rs}`, `README.md` L636–665 and L785.
- **Only read (web research):** Material Design 3 / M3 Expressive (<https://m3.material.io/>), Google Material Symbols `Apache-2.0` (<https://github.com/google/material-design-icons>), Linux themes `Colloid` (<https://github.com/vinceliuice/Colloid-icon-theme>), `Tela` (<https://github.com/vinceliuice/Tela-icon-theme>), `Fluent` (<https://github.com/vinceliuice/Fluent-icon-theme>), `Papirus` (<https://github.com/PapirusDevelopmentTeam/papirus-icon-theme>), `MoreWaita` (<https://github.com/somepaulo/MoreWaita>), the COSMIC `.ron` schema and `cosmic-greeter` (<https://github.com/pop-os/libcosmic>, <https://cosmic-themes.org/>).

---

## 3. Real-machine test campaign

### Context verified in the repository
In the current workspace state (`git diff` over `e6bfd7a`), the CTO already applied the drop-ins with `/usr/libexec/tamagi/once-per-image` for `ldconfig.service`, `fedora-atomic-desktop-appstream-cache-refresh.service` and `fedora-atomic-desktop-mandb-update.service`, besides masking `flatpak-add-fedora-repos.service` and creating `tamagi-flatpak-cleanup.service` in `build_files/90-finalize.sh`. This needs to be confirmed on **real hardware**.

### Mandatory target machines (minimum 5 profiles)
1. **SATA SSD** (to confirm the effect of the `bfq` scheduler and I/O on a SATA disk after the 1st boot).
2. **NVMe** (for a speed baseline and detection in the installer).
3. **Notebook with Intel Wi-Fi** (validate `iwlwifi` firmware, `NetworkManager` without `wait-online` and suspend/resume).
4. **NVIDIA GPU** (validate boot/Wayland/COSMIC behavior with the current default image — remembering that `README.md` L780 records that the proprietary NVIDIA driver does not come in the base image; record whether it starts normally on `nouveau`/fallback or hangs).
5. **AMD GPU** (validate Wayland acceleration, Vulkan in `llama.cpp` and the COSMIC session on bare metal).

*(Preferably include at least one machine with **TPM 2.0 + Secure Boot** active and a reinstallation with an **existing `/var/home` in LUKS2**.)*

### Short execution script (for whoever installs)
1. **Write the SHA-256-validated ISO** (`sha256sum -c tamagi.iso.sha256` + `live/write-usb.sh` or an equivalent writer).
2. **Boot from the USB stick (Live):** check the absence of a `deprecated` warning (`rd.live.overlay…`), automatic opening of `tamagi-welcome --install`, Wi-Fi/network and correct disk listing (without the USB stick as a target).
3. **Graphical installation:** go through all the screens (test LUKS2 + TPM when available; or `/var/home` preservation if applicable). If it fails before completing, **do not reboot yet**: copy `$XDG_RUNTIME_DIR/tamagi-install/` to another USB stick.
4. **1st Boot (installed system):** time it until the login screen, check TPM/password unlock and wait for the first-login notifications (*"Installing the essential apps..."* → *"Your apps are ready"*). Open a terminal and run the **Collection Block (1st boot)**.
5. **Reboot for the 2nd Boot:** check whether the slowness is completely gone and immediately run the **Collection Block (2nd boot)**.

### Mandatory commands (run after the 1st and after the 2nd boot)
```bash
{
  echo "=== HOST ==="
  uname -r
  grep -E 'PRETTY_NAME|IMAGE_VERSION' /usr/lib/os-release
  lsblk -o NAME,TRAN,ROTA,SIZE,FSTYPE,MOUNTPOINTS
  echo "=== BOOT TIME ==="
  systemd-analyze
  echo "=== BLAME TOP 20 ==="
  systemd-analyze blame | head -20
  echo "=== CRITICAL CHAIN ==="
  systemd-analyze critical-chain
  echo "=== FAILED UNITS ==="
  systemctl --failed --no-pager
  echo "=== JOURNAL ERRORS ==="
  journalctl -b -p err --no-pager
  echo "=== FLATPAK REMOTES ==="
  flatpak remotes --show-details
  echo "=== TAMAGI STATUS ==="
  tamagi status
} > ~/tamagi-boot-report-"$(date +%Y%m%d-%H%M%S)".txt
```

### Report template (copy and fill in)
```markdown
## Real Hardware Report — Tamagi OS
- **Tester / Date:**
- **Machine / Profile:** (e.g. Intel laptop Wi-Fi + NVMe / AMD desktop + SSD SATA / NVIDIA desktop)
- **CPU / GPU / Wi-Fi / Disk:**
- **TPM 2.0 / Secure Boot:** (Yes/No)
- **Install scenario:** (Clean / LUKS2+TPM / Preserve /var/home)

### Boot Times
- **1st boot (`systemd-analyze`):**
- **2nd boot (`systemd-analyze`):**
- **Subjective feel of responsiveness (1st vs 2nd boot):**

### Checklist (✅ / ❌ + note)
- [ ] USB stick booted with no deprecated warnings
- [ ] Graphical installer finished with no errors
- [ ] `systemctl --failed` returned 0 units (1st and 2nd boot)
- [ ] `ldconfig.service` passed with no failure
- [ ] `flatpak remotes --show-details` shows only `--user` remotes (no system `fedora` / `fedora-testing`)
- [ ] Wi-Fi / Audio / Network / Graphics acceleration working

### What failed or felt odd
- (paste errors here and attach the `~/tamagi-boot-report-*.txt` file)
```

### Actually verified vs. only read
- **Verified directly:** `RETURN.md` L78–111, `build_files/90-finalize.sh` (current diff), `system_files/usr/lib/systemd/system/{ldconfig.service.d,fedora-atomic-desktop-appstream-cache-refresh.service.d,fedora-atomic-desktop-mandb-update.service.d,tamagi-flatpak-cleanup.service}` and `system_files/usr/libexec/tamagi/once-per-image`, `README.md` L770–799.
- **Note:** no real hardware was tested by me in this session (only reading of the pending campaign and the freshly applied fixes).

---

## 4. Priorities for version 1.3

Based on `RETURN.md`, `build_files/packages.txt`, `build_files/90-finalize.sh`, `system_files/usr/bin/tamagi-vm` and `README.md`, I recommend **at most 5 priorities** for v1.3, always trading image weight for trimming:

| # | Priority | User's problem | How to know it is done | What **leaves** the image to compensate |
|---|---|---|---|---|
| **1** | **Stabilize boot on real hardware and close post-boot failures** | Slow boot and `ldconfig.service` failing outside the VM; the real graphical flow not yet validated on bare metal. | Task 3 campaign completed across the 5 hardware classes, `systemctl --failed` = 0 on the 1st and 2nd boot, and `just test-iso` green. | Remove legacy compatibility units/configs that do not need to stay after a clean migration. *(Owner's rule: `qemu-kvm`/`libvirt` stay in the base.)* |
| **2** | **Fix installer UX and ship the Material 3 Expressive look (`Tamagi Ipê`)** | The review screen hides the warning below the fold, uses a red button when preserving data, and the desktop opens in cyan `Tokyo Night` instead of the Ipê + M3 identity the owner asked for. | `setup_app.rs` bugs and language stub fixed; `Tamagi Ipê` (light/dark) + `Colloid` icon theme + `Roboto Flex` test applied on the desktop, live and greeter. | Reduce the **11 themes** and **88 generated 4K PNGs** (`make-wallpapers.py`) to a curated set (e.g. **Ipê Dark/Light + 2–3 themes** = a cut of ~48–56 4K PNGs). |
| **3** | **Trim the base image without touching AI, containers or virtualization** | The image (`~6.8 GB` rechunked / ISO `5.6 GB`) still carries extras outside the essential core that fatten the ISO. | Measurable reduction in image and ISO size with `just test` and `just test-desktop` passing, keeping AI, containers and VM 100% intact. | Cut **excess wallpapers/themes**, **legacy VPN plugins on the host**, **extra Cockpit subpackages (`storaged`/`networkmanager`)** and any GTK/font leftovers outside portals/Disks. |
| **4** | **Automated ISO CI + `:testing` and `:stable` channels** | `tests/iso.sh` runs only locally and `:latest` receives commits straight from `main`, increasing the risk of a boot regression reaching the end user. | Build + `tests/iso.sh` (or an equivalent smoke test) running in CI before promoting `:testing` → `:stable`; inputs pinned by digest. | Eliminate parallel manual builds/scripts and the maintenance of redundant ad-hoc variants outside the single flow. |
| **5** | **Polish the AI Agents & `tamagi` experience without language leftovers** | AI users still run into root logs/options in Portuguese (`home-snapshots`, `firstboot`, `secureboot-guard`, `tamagi panel set centro\|classico`) and bare-metal tests of `tamagi apply ai` + `tamagi lease` are missing. | Zero Portuguese logs in system services; `tamagi apply ai` and `tamagi lease` validated on real hardware; clear error messages in the `agent-jail` jail. | Remove redundant old aliases/keys after a transition window and clean overlapping catalog items. |

### What I would cut from what already exists today (respecting the Owner's lock: do not touch AI, containers or virtualization)

1. **VM documentation alignment (`build_files/packages.txt` L138–165 vs `README.md` L435):**
   `README.md` (L435) and `catalog.tsv` (L18) say that `tamagi vm install` installs virtualization in a reversible layer, but `packages.txt` embeds `qemu-kvm`, `libvirt-*`, `edk2-ovmf`, `swtpm`, `guestfs-tools` and `cockpit-*` in the base image. **Owner's decision (2026-11-24):** `qemu-kvm` + `libvirt` + `cockpit-machines` **STAY in the base** (there have already been problems outside it).
   - **Safe action:** update the `README.md` / `catalog.tsv` text to reflect reality, and evaluate only whether **`cockpit-storaged`** and **`cockpit-networkmanager`** can leave without affecting `tamagi vm` or containers (`cockpit-podman`).
2. **Terminals (`foot`, `ptyxis`, `cosmic-term`):**
   Until the `cosmic-term` fork takes over containers (`UPSTREAMS.md`), **keep `ptyxis` + `foot`** (so as not to touch the container flow). When `cosmic-term` reaches parity, cut `ptyxis` and `foot` in a single step.
3. **Excess themes and 4K wallpapers (`build_files/make-wallpapers.py` + `40-desktop.sh`):**
   Today **88 PNGs at 4K resolution (3840×2160)** are generated (8 styles × 11 themes) plus 10 photos in `art/` (~4.9 MB) and `f45-backgrounds` from the `cosmic-bg` dependency. Reducing to **Ipê (Dark + Light) + 2 or 3 classic themes** and evaluating with the CTO whether `f45-backgrounds` can leave reduces the volume in `/usr` a lot.
4. **Legacy VPN plugins on the host (`build_files/packages.txt` L111–118):**
   There are 8 `NetworkManager-*-gnome` packages in the base. Keep only **`openvpn`**, **`openconnect`** and `NetworkManager-tui`; move `pptp`, `l2tp`, `sstp`, `strongswan`, `libreswan` and `ssh` to an optional layer (`tamagi-layer`).
5. **GTK leftovers / duplicate fonts:**
   Check with the CTO whether `adw-gtk3-theme` or any package outside portals (`xdg-desktop-portal-gtk`) and `gnome-disk-utility` is still needed, and when testing **Roboto Flex**, check whether `google-roboto-slab-fonts` or duplicate weights can leave.

### Actually verified vs. only read
- **Verified directly:** `RETURN.md`, `build_files/packages.txt` (168 lines), `build_files/90-finalize.sh`, `build_files/40-desktop.sh`, `system_files/usr/bin/tamagi-vm`, `system_files/usr/share/tamagi/catalog.tsv`, `system_files/usr/share/tamagi/themes/*.conf`, `README.md` L435 and L793–795, `UPSTREAMS.md`.

---

## 5. Who Tamagi is for (positioning)

### Main audience
**Developers, engineers and advanced users who work daily with local AI and autonomous code agents** — and who want to give agents real autonomy without handing over the keys to the machine (`~/.ssh`, credentials, browser, other repositories or the integrity of the operating system).

### The 3 sentences `README.md` should say right at the start
1. **Tamagi is an atomic, self-healing COSMIC Linux built for running AI coding agents and local models safely.**
2. **Every agent runs jailed to your current project — blind to your SSH keys, tokens, and browser profiles — with automatic Git, Btrfs, and database rollback points before it touches a file.**
3. **The OS stays minimal and immutable on `bootc` + `composefs`, while devboxes, native sysext layers, browsers, and VMs are reversible and strictly opt-in.**

### Honest comparison: what the others do better than us

| Project | What they do better than Tamagi today |
|---|---|
| **openSUSE Aeon** | Field maturity and extreme minimalist discipline: a much smaller base, a truly lean 1st-boot flow (`gnome-initial-setup`), integrated migration/backup in `tik` and years of real-hardware testing with Tumbleweed + `snapper`. |
| **Bluefin** | A ready-made experience for the traditional/cloud-native developer ("macOS for Linux"): polished integration with VS Code Dev Containers, mature Homebrew, broad community documentation, CI-tested images and out-of-the-box hardware/NVIDIA support. |
| **Bazzite** | Absolute leader in gaming and handhelds: a mature SteamOS/Game Mode session, dozens of patches for controllers and handhelds, pre-packaged NVIDIA drivers in dedicated variants, capture/VR and a massive community testing every OGC kernel. |
| **tunaOS** | Corporate focus on Enterprise Linux (AlmaLinux 10 / CentOS Stream) with a long lifecycle, dedicated images with NVIDIA/CUDA ready for AI/VFX work, `bootc-migrate` and installation without repartitioning from within Windows (`wootc`). |
| **Ultramarine** | "Works out of the box" polish for the common user (codecs, drivers, ready-made desktop variants, the Terra repository) and a modern own installer (`Readymade`) with a public preview and a dedicated packaging team. |

**Where Tamagi differs:** none of these five combines, in a single lean COSMIC system on `bootc` + `composefs` + `systemd-boot`, a **per-project agent jail (`bubblewrap` + Landlock + automatic pre-agent snapshots)**, **`tamagi lease` (permissions with an expiry)**, **reversible `systemd-sysext` layers (`tamagi layer`)** and **native Chromium with OAuth2 + `llama.cpp` compiled with Vulkan**.

### Actually verified vs. only read / Sources
- **Verified directly:** `README.md` (all 826 lines), `system_files/usr/share/tamagi/catalog.tsv`, `Containerfile`.
- **Only read (web research):** characteristics and positioning of Aeon, Bluefin (<https://projectbluefin.io/>), Bazzite (<https://github.com/ublue-os/bazzite>), tunaOS (<https://tunaos.org/>) and Ultramarine (<https://ultramarine-linux.org/>).

---

## 6. Watch what comes from upstream

| Upstream | What to follow | Frequency | Where the news appears first (link) | Why it matters to Tamagi |
|---|---|---|---|---|
| **COSMIC (`cosmic-epoch`)** | Point releases `1.0.x` / new epochs, changes in `libcosmic` (`CosmicTk` / theme `.ron`) and improvements in `cosmic-comp` / `cosmic-greeter` | **Weekly** (every Monday) | Releases: <https://github.com/pop-os/cosmic-epoch/releases> · Compositor commits/PRs: <https://github.com/pop-os/cosmic-comp> | Breaking `.ron` keys (like `CosmicTk/interface_font`, already watched in `40-desktop.sh`), Wayland/multi-monitor stability and M3 customization news. |
| **HDR in `cosmic-comp`** | Technical discussion, linked PRs and status change of the official tracking issue | **Biweekly** (or by issue notification) | Official issue: <https://github.com/pop-os/cosmic-comp/issues/1384> | Closed decision: the desktop waits for official HDR in `cosmic-comp`; when it enters final review, we can test on real hardware. |
| **`bootc` and `composefs`** | Weekly `bootc` releases (`1.17.x+`), changes in `--composefs-backend`, `bootc install reset` and `composefs-rs` | **Weekly** | `bootc` releases (every Monday): <https://github.com/bootc-dev/bootc/releases> · `composefs`: <https://github.com/composefs/composefs/releases> · `composefs-rs`: <https://github.com/composefs/composefs-rs/releases> | `RETURN.md` notes that `tamagi reset` is postponed because `bootc install reset` does not yet work on `composefs`; it also affects counting/rollback in `systemd-boot`. |
| **Universal Blue `base-main`** | Changes in the `Containerfile`, services enabled in the Fedora base (as happened with `flatpak-add-fedora-repos` and `ldconfig`), Fedora version transition (`45` → `46`) | **Weekly / before each ISO tag** | Repository and commits: <https://github.com/ublue-os/main/commits/main> · Releases/packages: <https://github.com/ublue-os/main> | Every service or package change in the `base-main` base silently enters our next `just build` (as caused the boot delay fixed now). |
| **OGC kernel and `akmods`** | New `ogc` kernel versions, signed modules (`xone`, `xpadneo`, `v4l2loopback`) and regression notes used by stable Bazzite | **Weekly** | OGC build/releases: <https://github.com/OpenGamingCollective/kernel-packages/releases> · OGC Linux tree: <https://github.com/OpenGamingCollective/linux> · UB modules: <https://github.com/ublue-os/akmods> · Stable reference: <https://github.com/ublue-os/bazzite/releases> | Ensures our OGC kernel + `akmods` update stays compatible with Secure Boot (`universalblue.der`) and without driver regressions on bare metal. |

### Technical question for the CTO
- Instead of watching everything manually, does it make sense to enable **Renovate** or a simple weekly workflow (as noted from the `utah` practice in `UPSTREAMS.md`) to open automatic PRs when the `base-main` digest or the `bootc` version changes?

### Actually verified vs. only read / Sources
- **Verified directly:** `UPSTREAMS.md`, `Containerfile`, `build_files/05-latest.sh` / `40-desktop.sh` / `90-finalize.sh`, `RETURN.md`.
- **Only read (web research):** release cadence of `bootc` (<https://github.com/bootc-dev/bootc/releases>), `composefs` / `composefs-rs` (<https://github.com/composefs/composefs>), `pop-os/cosmic-epoch` (<https://github.com/pop-os/cosmic-epoch/releases>), `ublue-os/main` (<https://github.com/ublue-os/main>), `OpenGamingCollective/kernel-packages` (<https://github.com/OpenGamingCollective/kernel-packages/releases>) and `ublue-os/akmods` (<https://github.com/ublue-os/akmods>).
