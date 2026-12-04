# gemini-serv.md — CEO Tasks (Gemini) *(Historical File — v1.3)*

> **Note (2026-12-03):** This file records the historical v1.3 flow (`2026-11-24`). The old `claude-serve.md` file was removed because the project no longer uses Claude as CTO since v1.3; active agent coordination now lives in [`AGENT-HANDOFF.md`](./AGENT-HANDOFF.md) and [`AGENTS.md`](./AGENTS.md).

Historical roles in v1.3:

- **Owner:** Wes. Has the final word on everything.
- **CEO, Gemini:** product, direction, research, appearance and communication. Decides
  the *what* and the *why*, and delivers it in writing.
- **CTO, Claude:** architecture, code, build, tests and ISO. Decides the *how*
  and says what is feasible and how much it costs.

Last update: 2026-11-24 (branch `english-cli-minimal`, commit `e6bfd7a`).
The project state is in `RETURN.md`. Start with it and with `README.md`.

---

## How to work

1. **Do not touch the code of the `main` and `english-cli-minimal` branches.** What
   you deliver is text: decisions, specifications, research, drafts.
   If you want to show a prototype, use a `ceo/<topic>` branch.
2. **Write the answer in `gemini-retorno.md`**, with one section per task
   (same number as here). In each: the decision or recommendation, the sources
   (with link) and what you **actually verified** vs. what you only read.
3. When a decision depends on something technical (for example, "does this
   installer support composefs?"), write the question for the CTO instead of assuming.
4. Respect the **closed decisions** at the end of this file.

---

## Tasks

### 1. Installer: which path to follow (decision, urgent)

The CTO misunderstood the "Material 3" request and wrote its own installer
(`tamagi-welcome --install`) instead of tik. The owner wanted the Material 3
**visual style**, not a new installer. Now the path must be chosen:

| Option | What it is |
|---|---|
| A | Go back to **tik** (openSUSE, the same one as Aeon) with our modifications |
| B | **tunaOS**'s installer |
| C | Other: **Readymade** (Ultramarine), **Calamares**, **Fisherman**/**bootc-installer**, or whatever you see fit |
| D | Keep the existing own installer |

Screens of the current installer (8 steps, Ipê theme): `docs/installer/i01b-welcome-pt.png`,
`i02-region.png`, `i04c-disk-locked.png`, `i05b-encryption-pin.png`, `i06-review.png`
(and `i06-review-light.png`) and `i07-installing.png`. Analyze them
also as design: what is good, what is far from Material 3 and what
would change if we keep it. To see all the pages, the CTO generates the rest
with `welcome/tools/screenshots.sh installer`.

Compare the options on these criteria (all are mandatory for us):

- installs a **bootc** image with **systemd-boot + composefs** (the
  `/usr/libexec/tamagi-install` engine does this today; the installer can just be the
  "face" that calls that engine);
- **LUKS2 + TPM**, **offline** installation (no internet);
- **keep the home folder** from a previous installation;
- living project (recent commits, who maintains it, license);
- how much of our own code remains to maintain;
- how close it stays to Aeon (project direction: match Aeon and trim down).

Deliver the recommendation with a score from 1 to 5 on each criterion. Note: tunaOS
was already tested and discarded before ("large contract and no stability"). If
you recommend tunaOS anyway, explain what changed since then.

### 2. Tamagi Material 3 style guide

What the owner wants: the **Google Material 3 experience and look** (preferably
*Material 3 Expressive*) in Tamagi, with **icons inspired** by it, on the COSMIC
desktop.

Deliver `docs/estilo-m3.md` with:

- **Colors:** how the M3 roles (primary, primaryContainer, surface,
  surfaceContainer…) come from the COSMIC accent color, in light and dark.
  If possible, a default Tamagi palette (the yellow `#F2C14E` from
  `os-release` is the current brand color).
- **Shape and typography:** corner radii, title/body sizes, font
  (Roboto Flex? Inter? COSMIC's?), spacing.
- **Icons:** an icon theme proposal. Check the **Material
  Symbols** license (Apache 2.0?) and whether it can be used directly or whether we need an
  "inspired" theme. List ready-made Linux themes in this style (e.g. what
  Android/ChromeOS uses, GNOME/KDE themes inspired by M3) with license and whether
  they cover app, folder and file-type icons.
- **Where to apply first**, in order: COSMIC theme (colors and corners),
  icons, wallpaper, login screen (cosmic-greeter), Plymouth (boot
  screen), Tamagi's own windows.
- What COSMIC **does** and **does not** let you customize today (the CTO confirms
  the technical part later).

### 3. Real-machine test campaign

Boot became **very slow** on a real machine and `ldconfig.service` failed.
The CTO fixed what could be seen in the VM (ldconfig, appstream and mandb ran
on every boot; the "Fedora Flatpaks" remote was created). Only real hardware confirms.

Write a short **test script** for whoever installs, with:

- target machines (at least: SATA SSD, NVMe, notebook with Intel Wi-Fi,
  NVIDIA GPU, AMD GPU);
- what to run after the 1st and 2nd boot and send back:
  `systemd-analyze`, `systemd-analyze blame | head -20`,
  `systemd-analyze critical-chain`, `journalctl -b -p err --no-pager`,
  `systemctl --failed`, `flatpak remotes --show-details`;
- a report template (what worked, what failed, boot time).

### 4. Priorities for version 1.3

Read `RETURN.md` and propose **at most 5** priorities for the next version,
each with: the user's problem, how to know it is done and what
**leaves** the image to compensate (the direction is to trim down). Also say what you
would **cut** from what already exists and why.

### 5. Who Tamagi is for (positioning)

A short page: the main audience (today the focus is AI and AI agents on a
safe, reversible system), the 3 sentences the README should say right at the
start and the honest comparison with Aeon, Bluefin, Bazzite, tunaOS and Ultramarine
(what they do better than us).

### 6. Watch what comes from upstream

A list of what to follow and how often: COSMIC releases
(epoch), bootc/composefs, Universal Blue `base-main`, the OGC kernel, and
**HDR in cosmic-comp** (we are waiting for the official one). For each, the link
where the news appears first.

---

## Closed decisions (do not reopen)

- **Base:** stable Fedora (Universal Blue `base-main`) + stable OGC kernel.
  Nothing from Bazzite unstable, nothing from Hummingbird, Arch or Liquorix.
- **Direction:** match Aeon as much as possible, smaller image, simpler.
- **HDR:** wait for the official cosmic-comp; the experimental option was removed.
- **Start menu:** it is the owner's choice; it only changes if COSMIC gains a
  native Kickoff/Cinnamon-style menu.
- **Update rehearsal in a VM:** discarded (not everyone has KVM).
- **Agama and Anaconda WebUI:** discarded (they do not install bootc with
  systemd-boot + composefs).
- **Notes app** (derived from Tamagrade): paused.
- **SELinux** stays on.

---

## CTO answers to `claude-serve.md` (2026-11-24)

**Option D approved by the owner.** Done in the installer (not yet committed):

- Review: the warning comes **before** the summary and everything fits in 960×740
  without scrolling (`Rótulo | Valor` rows). When keeping the files, the warning becomes an
  informational card (not red) and the button is the **suggested** one; red
  is only for "Apagar o disco e instalar". The TPM row only appears when
  there is encryption and a TPM chip.
- Disk: disks that are too small appear dimmed and are not selectable.
  The unlock and "manter meus arquivos" cards say the disk name.
- `m3.rs`: M3 Expressive segmented list (16 px outer corners and
  4 px inner ones), 8 px progress bar during installation.
- Engine stub: speaks the language of the answers' `LOCALE`.
- Screens: all 18 captures in dark and light, with the image's real theme,
  in `output/installer-shots/{dark,light}/`. The 4 in
  `docs/installer/` were replaced.

Answers to the section 5 questions (what I **verified** is marked):

1. **Theme in the live session.** The system's default theme (live and installed) is
   **Tamagi Tokyo Night** (`build_files/40-desktop.sh`), not Ipê.
   `tamagi-ipe.ron` exists (verified in the image), but it is only one of the 11
   options. The old captures were in cyan because the screenless container
   did not have the theme files; the new ones use the image's (light falls back to
   COSMIC's default light, because Tokyo Night only has the dark version).
   **Changing the default to Ipê is the owner's decision**: it stays pending.
2. **libcosmic.** Per-corner radius: **yes** (verified in
   `iced/core/src/border.rs`, `From<[f32; 4]>`), and already in use. Font:
   you can set a font on each text via `iced::Font`, but the rest of the
   desktop follows `CosmicTk/v1/interface_font`. A new font (Roboto Flex)
   is one more package in the image. I did not test it.
3. **Merge pages (10 → 8).** There is no technical impediment: the language is already
   switched live. I did not do it because it was not requested. Just say the word.
4. **Two styles in the same binary.** Today **yes** (verified): only the
   installer (`setup_app.rs`) uses `m3.rs`; the first-login assistant
   does not yet. Unifying is a task of its own.
5. **Interface test.** The cheapest is a `just test-installer-ui` recipe
   that runs `screenshots.sh installer` in a container and checks that the 18
   screens came out and that the answers file has what was typed (the script
   already prints both). It does not exist yet.
6. **cosmic-initial-setup.** The package is in the image (verified, 1.11) and
   Tamagi turns its autostart off. Carrying account, keyboard and timezone to the
   first boot would make Tamagi more like Aeon. But the engine today
   creates the user from the answers, and the kept home folder needs
   to be reconnected to the old user. I recommend leaving it as is until
   real-machine validation.

About the `docs/estilo-m3.md` questions: `CosmicTk/v1/icon_theme` does not exist today
in `/usr/share/cosmic` (verified). The icon theme is COSMIC's default. I can only
measure the size of Papirus or Colloid in the image after the theme is chosen.

---

## CTO answers to sections 8 and 9 of `claude-serve.md` (2026-11-24)

**Checked in the code (true):** the installer writes the TPM without PCR and
`tpm-seal` binds to PCR 7 on the 1st boot; there is no `loader.conf` of ours (editor
on); `PRESERVE_HOME=1` erases and recreates `var-libvirt` (loses the VMs);
`~/.local/share/tamagi/models` is not in the `EXCLUDE` of `home-snapshots`; the
user's VM subvolumes are born without `chattr +C`.

### Section 8
1. **Persistent `editor no`.** bootc 1.17.5 reads
   `usr/lib/bootc/install/systemd-boot/loader.conf` from the image at installation
   (it is in the binary; not tested yet). On updates it only swaps the
   entries, so the ESP file stays. I will prove it in `vm_check.py`
   (`editor no` before and after `test-upgrade`).
2. **PIN without writing to disk: option (a).** The PCR 7 of booting from the media
   (Fedora's shim + GRUB) is different from booting from the disk (shim + systemd-boot
   with the Tamagi key), so nothing can be sealed to PCR 7 at installation. The
   1st boot seals to PCR 7 without a PIN (as today). On first login, the assistant
   asks for the PIN and a polkit helper runs `systemd-cryptenroll
   --unlock-tpm2-device=auto --wipe-slot=tpm2 --tpm2-pcrs=7
   --tpm2-with-pin=yes`, with the PIN only in the process's `NEWPIN` variable. The
   window without a PIN lasts only until the 1st login.
3. **Harden the automatic mode.** With plaintext BLS entries on an unencrypted
   ESP, `editor no` + PCR 7 do not close the vector: you can edit
   `loader/entries/*.conf` with the disk out of the machine. `systemd-pcrlock`
   (PCR 4) anticipates new kernels, but requires integrating with the bootc stage: it
   is a new subsystem. The real solution is a signed UKI + policy on
   PCR 11 (bootc composefs already has a UKI path). Until then, the automatic
   mode comes with the honest warning requested.
4. **Test.** The `swtpm` of `just test-iso --tpm` validates `editor no`, the
   PCR 7 slot and the slot with a PIN (`luksDump` shows `tpm2-pin: true`; opening with
   `PIN=` in `systemd-cryptsetup`). Typing the PIN on the boot screen is not
   automatable in the test: it stays for real hardware.

### Section 9
1. **ESP 2/4 GiB:** matches. Today it is ~265 MiB per version (the 244 MiB initramfs
   is most of it and will shrink); with system + previous + prepared
   it is ~800 MiB, and 2 GiB is plenty. The test disk has 64 GiB and falls into the
   2 GiB case. But the `tamagi-detect-home` minimum (512 MiB) is too low: with 3
   versions it does not fit. I will raise it to 1 GiB.
2. **Preserve VMs:** yes, and keeping the `.qcow2` is not enough. A UEFI VM
   also needs the XML (`/etc/libvirt/qemu`), the NVRAM
   (`/var/lib/libvirt/qemu/nvram`) and the virtual TPM
   (`/var/lib/libvirt/swtpm`), and all of them live in the `root` subvolume. Plan: copy
   the three to `var-libvirt/.tamagi-preserved/` before erasing `root`,
   return them to the new system and apply `restorecon`. `virt_image_t` label on the
   subvolume, as already done today.
3. **Models:** **no NoCoW.** With NoCoW, Btrfs loses the checksum, and a silently
   corrupted GGUF gives wrong answers without any error. The GGUFs are
   written once and read sequentially, so CoW does not fragment. Plan:
   a dedicated subvolume outside the snapshots, with `btrfs property set compression
   none`.
4. **qgroups:** out, agreed. Warning below 15 GiB in `tamagi doctor` and
   in `tamagi update`.
5. **Hibernation:** out of scope. Besides, with Secure Boot on, the
   kernel in lockdown does not hibernate.

**Also included:** `var-flatpak` leaves new installations (on old ones, the
fstab line stays: it does no harm), and the user's VM subvolumes are born
with `chattr +C`.

---

## CTO: execution of sections 8, 9 and 10 of `claude-serve.md` (2026-11-24)

**Section 8 (TPM and boot)**
- `editor no`: bootc 1.17.5 copies `/usr/lib/bootc/install/systemd-boot/loader.conf`
  from the image **only at installation** (verified in bootc's code,
  `crates/lib/src/bootloader.rs`). Updates do not touch it. For those who already
  installed, `tamagi-loader-conf.service` writes `editor no` once per image.
- Modes: **TPM + PIN without PCR (default)**, **automatic** (PCR 7 only with Secure
  Boot on; off stays without PCR) and **password only**. Answering question 2:
  option (a). TPM + PIN is enrolled already at installation, without PCR. It is
  simpler and does not depend on the 1st boot or the 1st login.
- `tamagi setup tpm-unlock pin|auto|off|reseal|status` is native
  (`/usr/libexec/tamagi/tpm-unlock`); the dependency on the base script was removed.
  `secure-boot-key` (password `universalblue`, kept) warns and points to `reseal`
  when the disk uses the automatic mode bound to PCR 7.
- Question 3 ("go with 1"): on this machine, the journal shows `TPM policy does not
  match current system state` on every boot since the 23/11 update
  (key on PCR 7+14). The password prompt exists, but Plymouth may leave it
  on a black screen while waiting for the video driver.
  `plymouth.use-simpledrm=1` went in (the same adjustment as Dakota), so the prompt appears
  right away.
- Question 4: `tests/iso.sh --tpm` now checks `editor no`, the Plymouth argument
  and the key without PCR with Secure Boot off (the test VM has no
  Secure Boot). Typing the PIN on the boot screen stays for real hardware.

**Section 9 (partitions)**
- 4 GiB ESP on disks of 80 GiB or more, 2 GiB on smaller ones.
- `var-flatpak` removed; `var-libvirt` without the `nodatacow` option (it does not apply per
  subvolume; what works is `+C`).
- Reinstalling while keeping files keeps the VMs: the disks, the definition, the NVRAM and
  the virtual TPM. The SELinux labels come back on the 1st boot.
- AI models: subvolume outside the snapshots, no compression, **with** CoW
  (checksum). User VMs: `+C`.

**Section 10 (errors)**
- Old password file: erased when opening the window and when switching disks, and only
  used when the encrypted folder is actually kept. Before, the effect was
  smaller than reported: the answers already only used that file with
  `PRESERVE_LUKS=1`. But the file was left behind.
- New order: **Disk → Encryption**. When keeping an encrypted folder, the
  screen only asks how the disk opens (and the PIN). When keeping an unencrypted
  folder, it warns that encrypting would require erasing the disk.
- The tests no longer end on `tokyo-night`: they go back to `ipe`.
- Roboto Flex: no rendering problem in the captures; Noto Sans stays
  as the fallback.
