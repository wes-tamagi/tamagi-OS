# Tamagi

**Tamagi 1.7.6 "Kazunobu M"** is an atomic, immutable Linux distribution designed
for AI workflows and coding agents.

Coding agents (Claude Code, Codex, CLIO, opencode, Qwen Code, Gemini CLI,
OpenClaw) and local models run in isolated, reversible workspaces: each agent
is jailed to the current project directory, blocked from reading credentials,
and every filesystem or database change can be rolled back.

The host is a [bootc](https://github.com/bootc-dev/bootc) OCI image built on
Fedora bootc (`quay.io/fedora/fedora-bootc`) with a minimal KDE Plasma
desktop (KDE apps come from Flathub) and the official Fedora kernel. Native
Chromium and ChromeDriver ship out of the box with Google Account OAuth2
sign-in and Wayland/PipeWire integration, while games, virtual machines, extra
browsers, AI agents and development runtimes stay opt-in through Flatpak,
reversible native layers or distrobox containers. Local inference uses
llama.cpp, compiled into the image.

The whole OS is an OCI container: `podman build` builds the image, updates
switch atomically, and the previous deployment stays on disk for rollback.

> **Clean install required (Tamagi installed before 2026-11-23).** Tamagi now
> boots with systemd-boot on bootc's composefs backend: a 2–4 GiB EFI partition
> at `/efi`, one Btrfs with subvolumes, no `/boot` partition and no GRUB. bootc
> cannot convert an existing GRUB installation in place. A machine installed
> from an older ISO keeps booting and keeps receiving updates, but it stays on
> the old layout and misses `tamagi harden strict`, `tamagi update changes` and
> the Secure Boot guard. To get the full system: back up important files and
> install from the new ISO — the installer automatically detects existing
> `/var/home` (including LUKS2 and previous GRUB/ostree layouts) and offers to
> preserve your personal files Aeon-style while upgrading the OS layout.
>
> See the visual guides:
> - [Tamagi OS 1.7.1 Architecture & Features infographic](docs/infografico-tamagi-1.7.1.png)
> - [Tamagi OS Beginners infographic](docs/infografico-tamagi-iniciantes.png)
> - [Tamagi OS 1.7.1 PDF Guide (PT-BR)](docs/tamagi-v1.7.1-guide.pdf)

## Contents

- [Quick start](#quick-start)
- [Tamagi CLI (`tamagi-cli`)](#tamagi-cli-tamagi-cli)
- [AI agents: project-jailed and reversible](#ai-agents-project-jailed-and-reversible)
- [First login and ready-made profiles](#first-login-and-ready-made-profiles)
- [Three core ideas](#three-core-ideas)
- [Install](#install)
- [Updates and signed images](#updates-and-signed-images)
- [Software](#software): [browsers](#browsers-flatpak-native-or-box) ·
  [layers](#layers-fedora-packages-on-top-of-the-image) ·
  [devboxes](#devboxes-and-workspaces) · [virtual machines](#virtual-machines) ·
  [Windows applications](#windows-applications) · [gaming](#gaming)
- [AI](#ai)
- [System tools](#system-tools)
- [Security](#security)
- [Desktop](#desktop)
- [Build and test](#build-and-test)
- [Kernel, modules and signing](#kernel-modules-and-signing)
- [Repository structure](#repository-structure)
- [Why another distro?](#why-another-distro)
- [Known limits](#known-limits)
- [Acknowledgments](#acknowledgments) · [License](#license)

Related documents: [tamagiguide.md](tamagiguide.md) (install, migrate, update),
[UPSTREAMS.md](UPSTREAMS.md) (forks and contribution plan),
[CONTRIBUTORS.md](CONTRIBUTORS.md).

---

## Quick start

```bash
tamagi                                       # list all commands
tamagi update                                # update system, Flatpaks, boxes, and agents
tamagi sys doctor                            # run system & network diagnostics (--report)
tamagi pkg                                   # open the optional software catalog
tamagi pkg browser install firefox --flatpak # or --native, or --box
tamagi ai agents install claude codex qwen   # install AI coding agents
tamagi ai mcp add memory git playwright      # sandboxed MCP servers in Podman Quadlets
tamagi dev box create ubuntu                 # create a dev container
tamagi dev db add postgres                   # start a local development database
```

## Tamagi CLI (`tamagi-cli`)

The static Rust CLI suite (`tamagi`, `tamagi-doctor`, `tamagi-why`, `tamagi-layer`, `tamagi-boot`, `agent-jail`) lives in its own standalone workspace and repository:

- **Standalone repository:** [github.com/wes-tamagi/tamagi-cli](https://github.com/wes-tamagi/tamagi-cli) (source tree in [`rust/`](rust/README.md))
- **Tamagi OS:** [github.com/wes-tamagi/tamagi-OS](https://github.com/wes-tamagi/tamagi-OS)

`tamagi` puts all system administration behind one modern 5-command CLI (with `dnf5`-style transaction tables, `pacman`-style `::` phase headers, and TTY animations).

- **Subcommands are always in English.** Output messages are English (the
  source language), Brazilian Portuguese, Spanish and French, from
  `/usr/share/tamagi/i18n`; other locales get English.
- **Unified AI & agents:** `tamagi ai` unifies the local `llama.cpp` server & system agent (`ask`, `setup`, `presets`, `status`), `opencode` (`code`), coding agents (`agents`, `run`, `shadow`, `flights`), and MCP Quadlets (`mcp`).
- **Languages used:** the entry point (`tamagi`), native layering
  (`tamagi pkg layer`) and the agent jail are static Rust binaries (`rust/`, unit
  tested during the image build). Commands that only chain other commands are
  Bash; a few are Python.
- **System maintenance tasks** live in `tamagi update` and `tamagi sys setup` (Secure
  Boot key, TPM unlock, firmware, cleanup, LazyVim, image switching).

## AI agents: project-jailed and reversible

```bash
tamagi ai agents install claude codex opencode qwen-code hermes  # or: tamagi sys apply ai
cd ~/Projects/my-app
tamagi ai run claude                             # run the agent jailed to this directory
tamagi ai run --shadow claude                    # run on an instant Btrfs CoW clone + Egress Guard
tamagi ai shadow diff <id>                       # inspect speculative changes before applying
tamagi ai shadow apply <id>                      # atomically promote shadow changes to live tree
tamagi ai jail                                   # open a shell inside the same jail
```

Inside the bubblewrap sandbox (the isolation layer Flatpak uses), an agent can
read and write only the project directory (or its isolated Copy-on-Write shadow
workspace) and its own configuration.

| | |
|---|---|
| **Hidden** | `~/.ssh`, `~/.gnupg`, API tokens, browser profiles, other repositories, removable drives |
| **Read-only** | the operating system; the project's `.git/hooks` and `.git/config` |
| **Shadow CoW (`--shadow`)** | clones the project (including `target/`, `node_modules/`, `.venv/`) via Btrfs `cp --reflink=auto` in milliseconds and mounts it over the canonical project path; parallel agents never touch your live working tree until `tamagi agents shadow apply` |
| **Network & Egress Guard** | `--egress-guard` (default with `--shadow`) airgaps `--unshare-net` and bridges only allowlisted AI APIs, open-source package registries and local `llama.cpp` (`127.0.0.1:9931`), blocking code exfiltration; `--offline` cuts all network |
| **Compilers** | if a devbox exists (`tamagi devbox`), the jail is built inside it (Node, Python, Rust, git, database clients); otherwise on the host (`--host` forces it) |
| **Rollback point** | before launch Tamagi records a git ref (`refs/tamagi/before-agent/<timestamp>`) and takes a home snapshot when snapshots are on; `--db` also snapshots running `tamagi db` instances |
| **Authentication** | log in once outside the jail (`claude`, `codex`…): there is no browser or desktop session inside |
| **Publishing** | without SSH keys in the jail, an agent cannot `git push` |

## First login and ready-made profiles

On first login a native KDE window (`tamagi-welcome`, Rust + Kirigami)
walks through starter apps (`/usr/share/tamagi/basics.list`: KDE apps from Flathub,
LibreOffice, Okular, GE-Proton, OpenCode, Calligra, Kdenlive, Krita, Sniffnet
and WhatsApp), a hardware-aware **GPU & drivers** page (`/usr/share/tamagi/drivers.list`:
NVIDIA GeForce/RTX, CUDA, AMD ROCm, Intel Arc/Core Ultra oneAPI compute, LACT,
Vulkan diagnostics and extra codecs), and optional extra browsers (native
Chromium ships pre-installed with ChromeDriver and Google Account sign-in;
Opera GX, Chrome, Firefox and Vivaldi can be added on demand). Everything else
stays one command away in `tamagi pkg`. **Every item shows how it is installed:**

| Badge | Meaning |
|---|---|
| **Native** | RPM in a reversible layer over the image; asks for the password |
| **Flatpak** | sandboxed app from Flathub |
| **Box** | inside a distrobox |
| **Container** | its own Podman container (Windows) |
| **In your user** | in your home folder (AI agents, small tools) |

A review page lists everything grouped by install method, with the
approximate download and what will ask for the password, before anything is
installed. The shared Flatpak runtime starts downloading in the background
while you choose. The same choices stay available later:

```bash
tamagi pkg                                        # the catalog
tamagi pkg wesnoth                                # not in the catalog? found on Flathub and installed
tamagi pkg search strategy                        # what Flathub has for a text
tamagi profiles                                   # ai, dev, gamer, office
tamagi apply ai                                   # AI agents + devbox (suggested)
tamagi apply gamer                                # native Steam, gamescope HDR, MangoHud, Heroic
tamagi apply https://example.org/my-machine.toml  # apply a shared configuration
```

Profiles are `tamagi.toml` files in `/usr/share/tamagi/profiles`. They are
strictly additive and never remove packages or settings. Remote files
(`https://` only) are always printed for review before execution, even with `-y`.

## Three core ideas

### 1. Declarative machine state

`~/.config/tamagi/tamagi.toml` declares themes, browsers, Flatpaks, languages
(mise inside devboxes), AI agents, boxes, layers, web apps and services. Keys
are in English (`[appearance]`, `[browsers]`, `[boxes]`); older Portuguese keys
are still accepted.

```bash
tamagi init      # generate tamagi.toml from the current machine
tamagi diff      # show what differs between the machine and the file
tamagi apply     # apply only what is missing (prompts when sudo is needed)
```

### 2. Non-destructive system layers

`tamagi layer add <name> <package>` overlays Fedora RPMs onto `/usr` as
read-only systemd-sysext images. The base image stays unmodified, rollback
stays intact, and removing the layer restores the upstream image.

### 3. Self-healing boot

On every boot, `tamagi-boot-check.service` runs the checks in
`/usr/lib/tamagi/boot-check`. bootc with systemd-boot does not count boot
attempts, so Tamagi does it: a new image that fails is retried once with the
native layers off, then `bootc rollback` brings the previous image back and
the failed one is quarantined so automatic updates do not download it again.
This covers boots that reach the system; a boot that stops in the kernel or
the initramfs needs the previous entry picked by hand in the boot menu. On the
next login, `tamagi boot-report` lists what failed and, if a local LLM is
configured, summarizes it in the user's language.

## Install

Tamagi has its own installer: a native window (`tamagi-welcome
--install`, the same Kirigami program as the first-login choices) in front of
a shell back end that calls `bootc install`. The flow follows openSUSE Aeon's
installer in five steps — welcome with the language and the edition; account
and region (keyboard, time zone); disk and encryption (with how the disk
unlocks: TPM + PIN, automatic or password); review; installing — and nothing
is written before the review is confirmed. Until 1.1 Tamagi used
[tik](https://github.com/sysrich/tik), Aeon's installer, with a module of its
own. The ISO builds rootless:

```bash
just build-iso      # output/imagens_iso/tamagi.iso (+ .sha256)
just test-iso       # unattended VM install + post-install verification
just test-upgrade   # end-to-end: local registry, automatic update, reboot, then a bad image that must roll back by itself
just run-iso        # launch the ISO in a windowed VM
sudo bash live/write-usb.sh /dev/disk/by-id/usb-... --yes
```

The UEFI-only ISO boots a dedicated live Plasma session (with pre-built linker/hwdb caches and host-only services masked so USB drives never stall on `ldconfig.service`), blocks installation early if UEFI Secure Boot is still enabled, and launches the installer.

- **Languages:** English is the default; Brazilian Portuguese is second, then
  Spanish and French. The chosen language applies to the installer, the OS and
  the CLI. Only one image is published (`latest`); a variant with
  Brazilian Portuguese as the default can be built locally from the same
  source (`TAMAGI_DEFAULT_LANG=pt just build`).
- **Offline:** installation copies the image embedded in the ISO.
- **Atomic installation:** before wiping the disk, the installer checks disk
  capacity and the SHA-256 digest of every embedded layer, and aborts on
  corrupted media before writing. The digest check starts when the installer
  window opens and runs while the questions are answered, so it adds no wait
  after the disk is chosen. The EFI partition is created with the GPT
  `NoBlockIOProtocol` flag so firmware ignores it during copying or a power
  loss; the flag is cleared in one final partition-table write after full
  verification. Failed installs clean up the partitions they created.
- **Secondary HDDs/SSDs:** when additional internal drives are detected during
  installation, the Disk step asks whether to keep them on demand in
  `/run/media` (Dolphin) or mount existing partitions automatically in
  `/mnt/<label-or-disk>` (`/etc/fstab` with `nofail`, never erasing their data).
- **Editions (`Tamagi-DxAI` and `SKL`):** the multi-edition ISO embeds `:dxai`
  and `:skl` (SKL = school + skills, the school edition, on Tamagi's version)
  deduplicated in `tamagi-oci/`.
- **TPM 2.0 disk encryption:** with a TPM 2.0 chip the installer asks how
  the disk opens at startup:
  - **TPM + PIN (recommended, default):** a short PIN, bound to no PCR. The
    chip's lockout stops guessing, so it is safe against a stolen computer,
    and firmware, shim or MOK updates never lock the disk.
  - **TPM, automatic:** no PIN. Sealed to PCR 7 on first boot only while
    Secure Boot is on (with it off, PCR 7 protects nothing and would only lock
    the disk after updates). It protects a disk taken out of the computer, not
    a stolen computer.
  - **Disk password only.**

  The disk password always stays as the recovery key. Change it later with
  `tamagi setup tpm-unlock pin|auto|off`; `reseal` seals the automatic mode
  again after a Secure Boot or MOK change. The boot menu's kernel-line editor
  is off (`editor no`), and a minimal Plymouth (the firmware logo, theme `bgrt`)
  draws on simpledrm, so the password or PIN box shows at once. Tested with `just test-iso --tpm`.

<details>
<summary>Internal installer flow</summary>

1. `live/Containerfile` layers the back end (`live/files`), a live initramfs
   and the live user onto the base image. The window (`welcome/src/setup_app.rs`)
   asks the questions and writes an answers file (`KEY=value`, see
   `welcome/src/setup.rs`); `tamagi-autoinstall` writes the same file from the
   kernel command line for unattended installs (`tamagi.autoinstall=/dev/vda`).
   An existing home folder is found by `tamagi-detect-home` (also inside an
   encrypted partition, once its password is typed) and can be kept.
2. `/usr/libexec/tamagi-install` partitions the disk and runs
   `bootc install to-filesystem --source-imgref oci:...`. The layout follows
   openSUSE Aeon: an ESP mounted at `/efi` (4 GiB on disks of 80 GiB or more,
   2 GiB on smaller ones; UEFI only), booted by systemd-boot, and one
   zstd-compressed Btrfs (optional LUKS2 + TPM) with the subvolumes `root`
   (the system), `home` (`/var/home`) and `var-containers`, `var-cache`,
   `var-log`, `var-libvirt` (VM disks, no copy-on-write). Reinstalling while
   keeping the files also keeps the VMs: their disks, definitions, UEFI NVRAM
   and virtual TPM. There is no
   `/boot` partition and no GRUB: kernels and initramfs live on the ESP
   (about 265 MiB per image). systemd-boot needs bootc's composefs backend
   (`--composefs-backend --bootloader systemd`), where `rpm-ostree` does not
   work: Tamagi's tools talk to `bootc`. A machine installed with the older
   GRUB layout cannot be converted in place; it has to be reinstalled.
3. `tamagi-firstboot.service` creates the user account on first boot; the
   home folder is a Btrfs subvolume with snapper snapshots on from the start.
   `tamagi-combustion.service` then looks, on that first boot only, for a
   drive labelled `combustion` (or `ignition`) holding `combustion/script`
   and runs it as root: the provisioning format of openSUSE
   [Combustion](https://github.com/openSUSE/combustion), run from the booted
   system instead of the initrd. CoreOS Ignition files are not interpreted.
4. `tamagi.autoinstall=/dev/sdX` on the kernel command line runs an unattended
   installation (used by `just test-iso`).

</details>

Migrating from Bluefin or Aurora, and the step-by-step for a fresh install:
see [tamagiguide.md](tamagiguide.md).

## Updates and signed images

| Component | Mechanism |
|---|---|
| OS image | `tamagi-system-update.timer`, every six hours: `bootc` prepares the new image beside the running one; it takes effect on the next reboot (never reboots by itself). Skipped on battery and on metered connections (`/etc/tamagi/update.conf`) |
| Flatpaks | system and user systemd timers |
| Devboxes and subsystems | `tamagi-autoupdate.timer` (skipped on battery) |

```bash
tamagi update                # everything now: image, layers, Flatpaks, boxes, agents
tamagi update --reboot       # update everything and reboot if a new system image is staged
tamagi update --soft-reboot  # fast userspace swap when kernel did not change (fallback to reboot)
tamagi update check          # check if a newer system image is available without downloading
tamagi update status         # timers, running/rollback images, free space, pending reboot
tamagi update changes        # what the staged image changes (with an optional local-LLM summary)
tamagi update drop           # discard a staged system update before rebooting
tamagi update rollback       # select the previous system image for the next boot
tamagi update history        # audit log of staged updates, drops, rollbacks and holds
tamagi update auto off       # or: on
```

**Signed images.** An installed system only accepts images from
`ghcr.io/wes-tamagi` signed with one of the project's two cosign keys
(`cosign.pub`, `cosign-2.pub`). An update without a valid signature is refused
and the system stays on the current image. Verify by hand with:

```bash
cosign verify --key cosign.pub ghcr.io/wes-tamagi/tamagi:latest
```

**Your own image.** Publish it to a registry (`.github/workflows/build.yml`
pushes to GHCR), then build the ISO with
`TAMAGI_TARGET_IMGREF=ghcr.io/YOUR_USER/tamagi:latest just build-iso`. On an
installed Tamagi: `tamagi setup switch-image ghcr.io/YOUR_USER/tamagi:latest`.

> **Publish before building an ISO.** Installed systems follow
> `TAMAGI_TARGET_IMGREF`. An ISO built from a local image newer than the
> registry makes the first automatic update go *back* to the registry image.
> Push (and let CI publish) before `just build-iso`.

## Software

### Browsers, Google Account Sign-In & WebApps

Native **Chromium** and **ChromeDriver** come pre-installed in the base image
with Omarchy-style Google Account OAuth2 credentials, Wayland IME, PipeWire
WebRTC screen sharing, touchpad swipe navigation, and `~/.config/chromium-flags.conf`
support. Toggle Google Account OAuth2 anytime via `tamagi browser google-account [on|off|status]`.
Chrome, Firefox, Vivaldi and Opera GX remain available on demand:

```bash
tamagi browser google-account [on|off|status]  # Google Account sign-in & sync in Chromium
tamagi browser install                        # interactive selector for additional browsers
tamagi browser install firefox                # Flatpak (default, Flathub)
tamagi browser install chrome --box           # Fedora distrobox with hardware video acceleration
tamagi browser list                           # available and installed browsers
tamagi browser default chromium               # set the default browser
```

- **Panel button:** "Web Browser" opens Chromium (or whichever default browser
  you pick).
- **Opera GX:** exists for Linux only as a Flatpak (`com.opera.opera-gx`).
- **ChromeOS-style WebApps (`tamagi webapp`):** fetches PWA manifest/high-res
  icons, shares your signed-in Chromium profile by default (or isolates data with
  `--isolated` / `--profile <name>`), pins to the Plasma panel (`pin` / `unpin`),
  and includes 16 curated presets (`tamagi webapp presets`, `tamagi webapp install --preset gmail --pin`).
- **Web apps** (`tamagi webapp`) use Chromium or whichever Chromium-based browser is installed.
- **Isolated profiles:** each has its own data directory and launcher entry.

  ```bash
  tamagi browser profile add work
  tamagi browser chrome --profile work
  tamagi browser profile list | remove <name>
  ```

- **FIDO2 / passkeys:** plug the key in before opening a boxed browser (see
  [Known limits](#known-limits)); diagnose with `tamagi browser fido`.
- **Internet banking:** Tamagi does not bundle Brazilian banking modules
  (Warsaw). Use a VM (`tamagi vm install`).

Measured on development hardware (Ryzen 7 5700, RX 7600, browser box):
`vainfo` reports H.264, HEVC, VP9 and AV1 decode and H.264, HEVC and AV1
encode; Chrome 158 used `VaapiVideoDecoder` for H.264, VP9 and AV1 with WebGL,
WebGPU and the Chrome sandbox on.

### Layers: Fedora packages on top of the image

For drivers, services or low-level tools that must live in `/usr` without
rebuilding the image:

```bash
tamagi layer add tools strace ltrace   # build and activate an erofs layer (asks for the password)
tamagi layer list                      # layers, packages and state
tamagi layer remove tools              # back to the pure base image
tamagi layer off | on                  # disable / enable all layers
tamagi layer temp                      # writable /usr until the next reboot
```

Each layer is a read-only erofs image in `/var/lib/extensions`, merged by
systemd-sysext. Dependencies are resolved rootless with dnf against the host
RPM database, so only missing packages go in. `--copr owner/project` adds a
COPR repository.

**Constraints:** package scriptlets do not run (packages that create system
users or change the boot need an image rebuild); upgrades of base packages are
refused unless `--allow-upgrade`; stale layers are rebuilt by `tamagi update`;
layers are turned off before a rollback when boot health checks fail. Declare
layers under `[layers]` in `tamagi.toml`.

### Devboxes and workspaces

Compilers and toolchains live in containers. The default box (`dev`) is
Fedora 45; Ubuntu, openSUSE Tumbleweed and Arch are also supported. Each box
has gcc/g++/cmake/ninja, git, SQLite, Rust/Cargo, Node.js/npm, Python, mise,
database clients (psql, mariadb, valkey-cli/redis-cli, reaching `tamagi db` on
127.0.0.1), GPU access and host browser delegation (`BROWSER`).

```bash
tamagi devbox                           # interactive menu (default: fedora)
tamagi devbox create                    # create 'dev' (Fedora 45)
tamagi devbox create ubuntu             # also: opensuse, arch
tamagi devbox create fedora --extra go,zig,clang,browser
tamagi devbox enter | lang | browser | distros | list | update | remove <name>
```

**mise inside the box.** Language runtimes stay off the host:

```bash
tamagi devbox lang                      # web, bun, deno, python, ruby, go, rust, java, dotnet, zig
tamagi devbox lang node@lts python@3.13
tamagi devbox enter                     # inside: mise use, mise run, mise ls
```

Each box keeps its own binaries (`~/.local/share/mise-<box>`) and shares
`~/.config/mise/config.toml`. For automated tests, `tamagi devbox browser`
installs Chromium in the box and sets `CHROME_BIN`,
`PUPPETEER_EXECUTABLE_PATH` and `PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH`.

**Terminal tools live in the box.** Neovim, lazygit, gh, uv, glow, hyperfine,
direnv, yq and ShellCheck are not in the image: `tamagi devbox create`
installs them in the box and exports a launcher for each to `~/.local/bin`,
so `nvim` or `gh` typed on the host runs the one of the box. `Super+Shift+N`
and `Super+Shift+G` offer to create the box when it does not exist yet.
rclone is an optional native layer (`tamagi pkg rclone`).

**Containers:** Podman is the engine. Docker CE (`tamagi pkg docker`, a
native layer) and lazydocker (`tamagi pkg lazydocker`) are optional.

**Local databases, reversible:**

```bash
tamagi db add postgres             # rootless Podman Quadlet on 127.0.0.1:5432
tamagi db url postgres | env       # connection string / export DATABASE_URL=...
tamagi db shell postgres           # psql, mysql, redis-cli, mongosh
tamagi db snapshot postgres        # save state before a migration
tamagi db restore postgres         # bring it back
```

**Disposable:** `tamagi try htop` starts a throwaway container with the package
and deletes it on exit (`--distro arch|ubuntu|opensuse`, `--here` mounts the
current folder at `/work`, `--gui`, `--gpu`).

**Workspaces:** `tamagi workspace` detects a repository's stack (`Cargo.toml`,
`package.json`, `pyproject.toml`, `go.mod`, SQLite, `docker-compose.yml`),
writes `tamagi-workspace.toml` and coordinates devboxes, layers, local
databases and tasks (`tamagi workspace init | status | up | enter | run <task>`).

### Virtual machines

Virtualization is built into the image and starts on demand by socket
(`tamagi vm` opens Cockpit Machines; `tamagi vm install` only checks and
enables the sockets): QEMU/KVM, UEFI + Secure Boot (edk2-ovmf), virtual TPM (swtpm), virgl 3D,
SPICE (clipboard, audio, USB passthrough), virtiofs, NAT and rootless
networking (passt), libvirt-nss, virt-viewer, virt-install, virsh, virt-top and
guestfs-tools. Libvirt daemons are socket-activated.

```bash
tamagi vm                              # open Cockpit Machines (built in)
tamagi vm install | status             # check and turn on the virtualization sockets
tamagi vm access full                  # let VMs use USB drives and external disks
```

### Windows applications

- **Bottles (Wine):** in the catalog; runs `.exe` and `.msi` with GPU
  acceleration (DXVK/VKD3D) and no Windows license. Good for Win32 apps and
  games; not for Office 365 or Adobe Creative Cloud.
- **Windows 11 VM, on demand:** `tamagi windows` runs
  [dockur/windows](https://github.com/dockur/windows) (rootless Podman Quadlet
  + QEMU/KVM) through FreeRDP, for Office 365, Adobe, banking and smartcard
  software and Windows-only USB devices.

```bash
tamagi windows            # launch (downloads about 6 GB from Microsoft on first run)
tamagi windows stop       # shut down and free RAM
tamagi windows web        # follow the installation in the browser
tamagi windows status | remove
```

Needs 12 GB of RAM (4–8 GB while running), 40 GB of free disk and a valid
Microsoft license. `~/Windows` is shared with the VM. No GPU passthrough;
kernel-level anti-cheat is unsupported on both paths.

### Gaming

In `Tamagi-DxAI`, **native Steam**, `steam-devices`, `gamescope` (including the
**Tamagi Gaming** login session), **MangoHud**, **GameMode**, 32-bit Mesa/Vulkan,
the OGC kernel and `scx_rusty` ship built in for zero-friction compatibility with
**GE-Proton**, `gamescope` and MangoHud. Lutris, Wine, Winetricks, GOverlay,
vkBasalt and Protontricks install on demand as a reversible native layer or
through Flatpak:

```bash
tamagi pkg gaming                                          # interactive menu
tamagi pkg gaming ge-proton install                        # SHA-512 verified GloriousEggroll Proton for native Steam
tamagi pkg gaming mangohud preset                          # FPS, frametime & GPU/CPU telemetry (Right_Shift+F12)
tamagi pkg gaming native lutris wine overlay protontricks  # extra native tools in a reversible layer
tamagi pkg gaming flatpak                                  # Heroic (Epic/GOG), ProtonUp-Qt, Bottles
tamagi pkg gaming latency                                  # tuned + scx_rusty low-latency profile
tamagi pkg gaming status | remove
```

**gamescope with HDR.** HDR runs on DRM through gamescope, outside Plasma (as
on Bazzite and SteamOS). After `tamagi gaming native`, pick the **Tamagi
Gaming** session at login for Steam Big Picture with HDR and VRR; leaving
Steam returns to the login screen. Inside Plasma, enable HDR for the display
in System Settings › Display.

```bash
tamagi gaming hdr                  # gamescope, HDR displays and configuration
tamagi gaming hdr on | off         # session HDR (default: on)
tamagi gaming hdr nits 300         # SDR brightness inside HDR (default: 400)
tamagi gaming hdr itm on           # inverse tone mapping for SDR games
tamagi gaming hdr vrr on | off     # adaptive sync
tamagi gaming run -- %command%     # Steam launch option
```

Settings: `~/.config/tamagi/gamescope.conf` (`WIDTH`, `HEIGHT`, `REFRESH`, `CLIENT`).

## AI

```bash
tamagi ai setup                         # recommend a model for the hardware, download, start the server
tamagi ai ask "why is my boot slow?"    # 100% local system agent
tamagi ai chat | code                   # llama.cpp web UI | opencode on the local model
tamagi ai agents                        # coding agent catalog (none preinstalled)
tamagi ai agents install claude antigravity codex clio qwen-code opencode gemini openclaw hermes
```

| Agent | How it is installed |
|---|---|
| Claude Code (`claude`) | official Anthropic installer, checksum-verified, in `~/.local/bin` |
| Codex CLI (`codex`), opencode | official GitHub binary, SHA-256 verified, in `~/.local/bin` |
| CLIO (`clio`) | pure Perl (GPL-3.0), GitHub release digest-verified; runs in the devbox against local llama.cpp |
| Antigravity CLI (`agy`) | Google's installer (SHA-512 checked by it), one binary in `~/.local/bin`; the desktop IDE is separate: `tamagi-antigravity` |
| Qwen Code (`qwen` / `qwen-code`), Gemini CLI, OpenClaw | npm packages (native via host `mise` or devbox), with on-demand launchers in `~/.local/bin` |
| Hermes Agent (`hermes`) | official Nous Research installer (`--non-interactive --skip-browser --skip-computer-use`), on-demand launcher in `~/.local/bin` |
| Local AI | `tamagi ai ask` backed by local llama.cpp (`tamagi ai setup`) |

- **llama.cpp v1.0.0:** compiled with Vulkan and runtime CPU dispatch; serves
  OpenAI- and Anthropic-compatible APIs on `127.0.0.1:9931`. Loads on demand
  and unloads after 15 idle minutes.
- **`tamagi agent`** (alias `agent`): local system agent using the declarative
  actions in `/usr/share/tamagi/actions.toml`.
- **`tamagi mcp`:** sandboxed Model Context Protocol servers (`fetch`, `memory`,
  `git`, `postgres`, `playwright`, `filesystem`) managed via rootless Podman
  Quadlet `.image` units (`AutoUpdate=registry`) and invoked over stdio with
  `--cap-drop=ALL --security-opt=no-new-privileges` (0 MB idle RAM, blind to
  `$HOME`), automatically synced into Claude Code, Antigravity, Gemini CLI,
  Codex and opencode.
- **llm-scripts** (`tamagi pkg llm-scripts`): GPL-3.0 toolkit that reads
  model metadata and VRAM to compute context and KV-cache profiles
  (`llm doctor`, `llm models`, `llm profile --model <model>`, `llm serve`),
  wired to Tamagi's llama.cpp.

| Tier | Preset (`tamagi ai pull`) | Profile | Model | GGUF Size | Notes |
|---|---|---|---|---:|---|
| ≤ 2B | `qwen35-0.8b` | vision | Qwen 3.5 0.8B | 0.5 GB | multimodal (text, image) |
| ≤ 2B | `qwen3-1.7b` | reasoning | Qwen 3 1.7B | 1.0 GB | text & reasoning |
| ≤ 2B | `qwen35-2b` | vision | Qwen 3.5 2B | 1.2 GB | multimodal (text, image) |
| ≤ 2B | `mini` | general | Gemma 4 E2B | 2.6 GB | multimodal (text, image, audio) |
| 4B | `ministral-3b` / `ministral-3r` | vision / reasoning | Ministral 3 3B Instruct / Reasoning | 2.0 GB | 3.4B multimodal (vision) |
| 4B | `qwen35-4b` | vision | Qwen 3.5 4B | 2.6 GB | multimodal (text, image) |
| 4B | `leve` | general | Gemma 4 E4B | 4.3 GB | multimodal (text, image, audio) |
| 8B | `deepseek-r1` | reasoning | DeepSeek-R1 0528 Qwen3 8B | 4.7 GB | step-by-step reasoning |
| 8B | `mistral` | vision | Ministral 3 8B Instruct | 4.8 GB | 8.4B multimodal (vision) |
| 8B | `qwen35-9b` | vision | Qwen 3.5 9B | 5.3 GB | 9B multimodal (text, image) |
| 12B | `medio` | general | Gemma 4 12B | 6.7 GB | unified multimodal (text, image, audio) |
| 12B | `mistral-14b` | vision | Ministral 3 14B Instruct | 7.7 GB | 14B multimodal (vision) |
| 16B | `phi4` | reasoning | Microsoft Phi-4 14B | 8.3 GB | dense logic & math |
| 16B | `qwen3-14b` | code | Qwen 3 14B | 8.4 GB | dense code & general |
| 16B | `gpt-oss` | general | OpenAI GPT-OSS 20B | 10.8 GB | 21B MoE (3.6B active) |
| 24B | `devstral` | agent | Devstral Small 2 24B | 13.3 GB | software engineering & agents |
| 24B | `mistral-24b` | vision | Mistral Small 3.2 24B | 13.3 GB | 24B dense with vision |
| 24B | `gemma26` | general | Gemma 4 26B-A4B | 13.6 GB | 25.2B MoE (3.8B active) with vision |
| 32B | `qwen38` | general | Qwen 3.8 27B | 15.4 GB | dense multimodal & tool use (successor to Qwen3.6-27B) |
| 32B | `gemma31` | vision | Gemma 4 31B | 16.8 GB | 30.7B dense multimodal |
| 32B | `grande` | general | Qwen 3.6 35B-A3B | 19.1 GB | 35B MoE (3B active) multimodal |
| 64B | `workstation` | workstation | Mistral Small 4 119B | 30.1 GB | granular MoE multimodal (instruct, reasoning, agents) |
| 64B | `llama70` | workstation | Llama 3.3 70B Instruct | 39.6 GB | 70B dense general |
| 64B | `qwen3-80b` | workstation | Qwen3-Next 80B-A3B | 45.2 GB | 80B MoE (3B active) |

For **≥ 256B** datacenter/cloud-scale frontier models (`Qwen/Qwen3.8-2.4T-A95B`, `deepseek-ai/DeepSeek-V4-Pro-0813` / `DeepSeek-V4.1-Flash-1017`, `mistralai/Mistral-Large-4-1T-A52B`, `zai-org/GLM-5.4` / `GLM-5.2`, `moonshotai/Kimi-K2.7`), configure remote OpenAI/Anthropic-compatible endpoints in OpenCode (`tamagi ai code`) rather than single-machine local GGUFs.

## System tools

| Command | What it does |
|---|---|
| `tamagi sys doctor` | 14 checks (`bootc`, `composefs` + `fs-verity`, kernel/Secure Boot, Btrfs, zram, systemd, sysext layers, containers, GPU/NPU, KVM, SELinux, `.desktop` entries, network, local AI); `--json`, `--report`, `--fix`, `--explain` |
| `tamagi sys cfs` | `composefs-rs` (`cfsctl`) & `bootc` integrity inspector: `status [--json]`, `fsck` (`--require-verity`), `images`, `measure <file>` (`fs-verity` SHA-256/512), `gc` |
| `tamagi rewind` | one timeline of OS deployments, dated registry images (`tamagi:45.YYYYMMDD`) and home snapshots; restore a file, reapply a past `tamagi.toml`, or roll the OS back. The current deployment stays in the boot menu; `tamagi rewind follow` resumes updates |
| `tamagi snap` | history of `$HOME`: hourly Btrfs snapshots (24 hourly, 7 daily, 4 weekly), excluding `~/.cache` and container storage |
| `tamagi perf` | CPU/EPP profiles (`eco`, `balanced`, `performance`, `latency`) coordinated with `scx_rusty`; `tamagi perf status`, `tamagi perf bench` |
| `tamagi setup` | machine chores: `secure-boot-key`, `tpm-unlock pin|auto|off|reseal`, `firmware`, `bios`, `clean`, `lazyvim`, `switch-image <ref>` |
| `tamagi isolate <file>` | runs an untrusted script, AppImage or binary in a disposable jail: no network, empty `$HOME`, read-only OS, no D-Bus; display, audio and GPU kept. `--keep` keeps the jail, `--net` allows networking. Also in COSMIC Files → Open With → "Run Isolated" |
| `tamagi ai mcp` | sandboxed MCP servers (`os` built-in read-only Tamagi OS inspector, plus `fetch`, `memory`, `git`, `postgres`, `playwright`, `filesystem` in rootless Podman Quadlets) with 0 MB idle RAM and automatic agent config sync |
| `tamagi privacy` | one-touch privacy mode (`Super+Ctrl+P`): camera drivers unbound, microphones muted, Bluetooth blocked, mDNS off, firewall zone `drop`, random Wi-Fi MAC, optional Tailscale exit node, Do Not Disturb |
| `tamagi capture` | `text` (region OCR to the clipboard, via optional `tamagi pkg ocr`), `record` (screen recording) |
| `tamagi font` | monospace font across terminal, editor and desktop |

**Home history:**

```bash
tamagi snap
tamagi snap versions ~/Documents/contract.odt
tamagi snap restore ~/Documents/contract.odt       # latest version that differs
tamagi snap restore ~/Documents/contract.odt 42    # a specific snapshot
tamagi snap now "before refactor"
```

The current file is kept next to the restored one as `<file>.antes-<date>`.
Snapshots are browsable in `~/.snapshots/<N>/snapshot`.

**Disk maintenance:** the root is Btrfs with zstd compression. As on openSUSE
MicroOS/Aeon, `btrfsmaintenance` runs a monthly scrub and a weekly balance;
`fstrim` runs monthly and off battery (Btrfs already discards freed blocks
continuously).

## Security

The default profile is **balanced**: hardening sysctls, kernel boot parameters
(`init_on_alloc`, `slab_nomerge`, `randomize_kstack_offset`), per-network Wi-Fi
MAC randomization, active firewall and enforcing SELinux, keeping gaming,
distrobox, Flatpak and GPU workloads working.

```bash
tamagi harden status
tamagi harden strict               # no SMT on vulnerable CPUs, kernel lockdown, root-only ptrace
tamagi harden balanced             # back to the default
tamagi harden usb on               # USBGuard allowlist of the devices attached now
tamagi harden malloc on            # hardened_malloc globally
tamagi setup tpm-unlock pin        # unlock the encrypted disk with the TPM + a PIN
```

**What is it doing?** `tamagi status` says what Tamagi is running in the
background right now (the first login installing its apps, a new system image
being prepared, a layer being rebuilt, disk maintenance), whether an update is
waiting for a reboot, and what is on lease. `--json` for programs.

**Leases: what is opened closes by itself.** `tamagi lease` loosens something
for a limited time (60 minutes by default, 24 hours at most) and takes it back
when the time is over — also after a reboot, and a suspended laptop does not
stretch it. The permanent commands stay as they are.

```bash
tamagi lease                       # what is on lease, and until when
tamagi lease vm 30                 # VMs reach USB sticks and external disks for 30 minutes
tamagi lease usb 10                # USBGuard lets in the devices plugged in the next 10 minutes
tamagi lease port 8080             # the firewall accepts TCP 8080 for an hour
tamagi lease end port 8080         # takes it back now
```

**Landlock sandbox of the local agent.** Unattended commands run by
`tamagi agent` are restricted in the kernel by Landlock
(`/usr/libexec/tamagi/sandbox`), without root or containers:

| Execution mode | Permissions |
|---|---|
| Read-only and `read_file` (auto-run) | reads the system except secrets; writes only to a private temp dir; no TCP sockets; no signals to other processes |
| Auto-approved (`-y`) | writes to `$HOME` subdirectories, `/tmp`, `/run/user`; secrets stay read-only |
| User-confirmed | runs normally after explicit review |

Protected secrets: `~/.ssh`, `~/.gnupg`, `~/.password-store`, CLI tokens (gh,
claude, aws, kube), keyrings, browser profiles and the paths listed in
`~/.config/tamagi/sandbox-segredos`. Disable with `TAMAGI_AGENT_SANDBOX=0`.
Limits: `-y` cannot create or delete files directly in the root of `$HOME`;
setuid binaries (sudo, rootless podman/distrobox) cannot run under Landlock
and always ask for confirmation.

## Desktop

- **KDE Plasma 6.8**, minimal: the shell, Dolphin and Spectacle are the only
  KDE programs in the image; every other KDE app (Kate, Ark, Gwenview, Okular…)
  comes from Flathub. One bottom panel (Tamagi start menu, pinned apps, tray,
  clock); edit it as in any Plasma (right click › Show Panel Configuration).
  KWin has no automatic tiling: `Super+T` opens the tile editor.
- **Apps store:** Discover, Flatpak backend only and without its update
  notifier (`tamagi-update` updates the system and the Flatpaks); the curated
  catalog and native layers stay in `tamagi pkg`. SKL has no store.
- **Terminal:** Konsole is the system terminal (`Super+Enter`, with the
  Tamagi profile: theme colours and the monospace font, kept in step);
  lightweight `foot` runs Tamagi's floating popups, where it opens in a few
  milliseconds, and serves as fallback.
- **Start menu:** Plasma's Kickoff with the Tamagi button, on `Super` and
  `Super+Space`. Search and Tamagi commands (KRunner) on `Super+A` / `Super+Alt+Space`.
- **Themes:** choose colours and wallpapers in System Settings. Tamagi's 6
  themes (Ipê, the default, with Ipê Claro for light mode; Tamagi in yellow,
  black and salmon; Tokyo Night, Nord and Gruvbox) are Plasma colour schemes
  (`Tamagi*.colors`, built from Breeze);
  a user unit (`tamagi-theme-sync.path`) keeps Konsole, foot, OpenCode and
  Neovim in step with any colour scheme.
- **Wallpapers:** in Settings › Wallpaper.
  - *Generated at build time*, 8 Edo-period motifs (mon, seigaiha, asanoha,
    byobu, shippo, hinode, uroko, ondas) drawn for every theme; only 10 lean
    PNGs at 2560px are rendered into `/usr/share/backgrounds/tamagi/` (the
    Ipê set plus a mon crest for each other theme).
  - *Illustrated*, thirteen pictures in `/usr/share/backgrounds/tamagi/art/`
    (source in `system_files/usr/share/backgrounds/tamagi/art/`, produced by
    `tools/art-wallpapers.py`).
- **Crest and boot splash:** the Tamagi crest is a *tamaki* (環) ring with
  three *tama* (玉) jewels; the Plymouth splash is drawn by
  `build_files/make-plymouth.py`.
- **Fonts and locales:** Roboto Flex (UI, Material 3; pinned upstream release,
  OFL-1.1) with Noto Sans as fallback for other scripts, Roboto Slab (serif), JetBrains Mono
  (terminal). Locales: en-US, pt-BR, es, fr (`tamagi lang pick`).
- **Minimal apps:** only Kate, Ark and Gwenview (Flathub) are installed
  automatically.
- **Networking:** WireGuard, OpenVPN, OpenConnect, L2TP, PPTP, SSTP,
  IKEv2/IPsec, SSH, SMB, NFS, SSHFS, MTP, iPhone, mDNS, driverless
  printing and scanning; Tailscale is opt-in (`tamagi pkg tailscale`).

### Shortcuts

`Super+K` lists all of them.

| Shortcut | Action |
|---|---|
| `Super+Enter` / `Super+Space` | terminal / start menu |
| `Super+A` / `Super+Alt+Space` | search and Tamagi commands (KRunner) |
| `Super+Shift+A` | local AI agent |
| `Super+W` / `F` / `Up` | close / fullscreen / maximize |
| `Super+Tab` | overview |
| `Super+Left` / `Right` | snap to half of the screen |
| `Super+T` / `Super+Y` | float window / toggle tiling |
| `Super+B` / `E` | browser / files |
| `Super+Shift+G` / `D` / `M` / `W` | lazygit (from the dev box; offers to create it) / databases / System Monitor / Windows |
| `Super+Ctrl+P` | privacy mode |
| `Shift+Print` / `Alt+Print` | OCR of a region (`tamagi pkg ocr`) / screen recording |

## Build and test

Needs `podman` and `just`. Runs rootless.

```bash
just build          # build the OS image (about 20 min the first time) + rechunk (about 7 min)
just test           # about 410 assertions inside the built image
just test-desktop   # boot a headless Plasma session and save output/desktop.png
just test-browser   # build and verify the browser box locally
just test-agent     # download the mini preset (2.8 GB) and test the local agent
just lint
```

- `just build` ends with rechunking (`rechunk.sh`, through
  `rpm-ostree compose build-chunked-oci`): dropping superseded base layers
  takes the image from about 9.3 GB to about 6.8 GB (2.9 GB compressed) and
  limits updates to the chunks that changed. `TAMAGI_RECHUNK=0 just build`
  skips it during development.
- `TAMAGI_DEFAULT_LANG=pt just build` builds the Brazilian Portuguese variant.
- The Rust tools (`rust/`, `welcome/`) are compiled in their own build stages;
  their unit tests run there and fail the build if they fail.

## Kernel, modules and signing

- **Default kernel:** OGC (`ogc` flavor, the version Bazzite's `stable` ships)
  with signed `ublue-os/akmods` (`v4l2loopback`).
- **Secure Boot:** the OGC kernel is signed by Universal Blue, not Fedora.
  Enroll the key once with `tamagi setup secure-boot-key` (password
  `universalblue`). The updater downloads a new image held back, runs the
  Secure Boot guard, and releases it only if its kernel would boot (Secure
  Boot on without the key enrolled: it stays held). Note: install from the ISO
  with Secure Boot turned off in UEFI firmware (the installer checks and warns
  upfront while `systemd-boot` remains unsigned).
- **Other flavors, for local builds:** `KERNEL_FLAVOR=main just build`
  (Fedora-signed stable base kernel).
- **Image signing:** see [Updates and signed images](#updates-and-signed-images).

## Repository structure

```text
Containerfile            stages: llama.cpp -> start menu + welcome -> Rust tools -> image
build_files/             numbered build scripts; packages.txt
rust/                    tamagi (update/pkg/ai/dev/sys), tamagi-layer, tamagi-doctor, tamagi-why, tamagi-boot and agent-jail (static Rust binaries)
welcome/                 tamagi-welcome, the first-login window and installer (Rust + Kirigami, cxx-qt)
system_files/            files overlaid onto the image root
  usr/bin/tamagi-*       update, setup, browser, harden, ai, agents…
  usr/libexec/tamagi/    container provisioners, firstboot, popups
  usr/share/backgrounds/tamagi/art/   illustrated wallpapers
live/                    ISO: Containerfile, tamagi-install, tamagi-autoinstall, build-iso.sh
tests/                   image.sh, desktop.sh, agent.sh, browser.sh, iso.sh, vm_check.py
tools/                   development helpers (art-wallpapers.py)
cosign.pub, cosign-2.pub public keys the installed system accepts
disk_config/             bootc-image-builder VM disk config (alternative, needs sudo)
```

## Why another distro?

*Design rationale, by way of Max Weber.*

Modern systems engineering follows formal rationalization: replacing ad-hoc
manual configuration with repeatable rules. Immutable Linux applies this
directly: the OS is a verified artifact, identical across machines, updated
atomically and reversible on failure.

Weber also noted the cost of unchecked formal rationality:

> "No one knows who will live in this cage in the future."
> — Max Weber, *The Protestant Ethic and the Spirit of Capitalism* (1905)

On immutable desktops that rigidity shows when banking software will not
install, browsers lack hardware acceleration, or AI agents are either blocked
from working or given the whole of `$HOME`. Tamagi keeps the base OS immutable
while leaving jails, devboxes, reversible layers and on-demand VMs under the
user's control.

Weber also separated the ethic of conviction (*Gesinnungsethik*) from the
ethic of responsibility (*Verantwortungsethik*):

> "One has to give an account of the foreseeable results of one's action."
> — Max Weber, *Politics as a Vocation* (1919)

An ethic of conviction tells users to give up proprietary banking modules or
Windows-only tax tools. An ethic of responsibility accepts that those
obligations exist today and isolates them in on-demand VMs, so security and
daily work do not conflict.

## Known limits

- **Architecture and boot:** x86_64 and UEFI only. The installer targets
  internal disks, wipes the chosen disk and has no guided dual boot.
- **Hardware validation:** installation (with and without LUKS, TPM), upgrade
  and rollback are tested in QEMU/KVM VMs, not on bare metal. Never exercised
  on a real machine: the large native layers (Docker, virt-manager, gaming),
  the gaming session with HDR, `tamagi apply`, and migration from
  Bluefin/Aurora. The browser box was measured on AMD (RX 7600); Intel and
  NVIDIA paths are untested.
- **NVIDIA proprietary driver:** not in the image; needs another `BASE_IMAGE`
  (untested).
- **Login screen:** uses Plasma Login's default look.
- **TPM unlock, automatic mode:** with Secure Boot on it is sealed to PCR 7;
  toggling Secure Boot or enrolling a MOK asks for the password once, then
  `tamagi setup tpm-unlock reseal`. The PIN mode is bound to no PCR and is
  not affected.
- **FIDO2 in boxed browsers:** works when the key is plugged in before the
  browser starts; hot-plugging fails inside distrobox's user namespace.
- **Layers:** package scriptlets do not run (see [Layers](#layers-fedora-packages-on-top-of-the-image)).
- **`tamagi isolate`:** X11-only apps still reach Xwayland and can inspect
  other X11 windows.
- **Localization gaps:** root boot services (home-snapshots, firstboot,
  secureboot-guard) log in Portuguese only; some option names are still
  Portuguese (`tamagi panel set centro|classico`, the AI presets).
- **Proprietary agents:** Claude Code downloads from Anthropic
  (checksum-verified); Antigravity CLI is installed by Google's own install
  script (HTTPS only; it checks the SHA-512 of the binary it downloads).

## Acknowledgments

Tamagi is developed with AI coding agents under the author's direction: Gemini
(Google, through Antigravity) and Claude (Anthropic) are listed contributors.
See [CONTRIBUTORS.md](CONTRIBUTORS.md).

Upstream projects: Fedora (`fedora-bootc`, Fedora 45, the official kernel),
RPM Fusion (codecs, Steam, NVIDIA), Universal Blue (image-template CI flow),
Bazzite (tuning, gaming stack), KDE (Plasma), Omarchy
(keyboard workflow, themes, web apps), COSMIC (System76: libcosmic for the
installer and first-login window), the installer flow and the
base-only install model (openSUSE Aeon, tik), GrapheneOS / secureblue
(hardened_malloc and security model), bootc, distrobox, llama.cpp, mise and
Rust for Linux. None of these projects endorse Tamagi. Forks and the
contribution plan: [UPSTREAMS.md](UPSTREAMS.md).

## License

Repository code, including the Rust tools in `rust/` and `welcome/`, is
licensed under BSD-3-Clause ([LICENSE](LICENSE)).
Built images aggregate third-party software under its own licenses. Tamagi is
an independent project, not affiliated with or endorsed by Fedora, Red Hat,
System76, Canonical, Microsoft or Basecamp. Fedora logos are replaced with
generic-logos.

Tamagi does not redistribute Windows, proprietary browsers or proprietary AI
agents: `tamagi windows`, `tamagi browser` and `tamagi agents` download them
from their vendors on the user's machine. See [NOTICE](NOTICE)
(`/usr/share/doc/tamagi/NOTICE` in the image).
