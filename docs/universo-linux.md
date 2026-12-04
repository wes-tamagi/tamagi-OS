# Tamagi OS in the Linux Universe

This guide explains **what Tamagi OS is**, which lineage it comes from, how it differs from traditional and immutable distributions, and the unique place it occupies in today's Linux ecosystem.

---

## 1. Where Tamagi sits in the Linux family tree

In the Linux universe there are three major package trunks (**Debian/Ubuntu**, **Arch** and **Fedora/Red Hat**), plus independent families (**openSUSE**, **NixOS**, **Gentoo**).

**Tamagi OS** belongs to the latest generation of the **Fedora / Cloud-Native Linux** ecosystem: it is an **atomic operating system based on Bootable Containers (`bootc` + `composefs`)**, built on the **Universal Blue** base, with the **COSMIC** desktop (in Rust) and the **OGC** kernel (the same one used in modern high-performance distros like Bazzite).

```mermaid
flowchart TD
    LINUX["Kernel Linux"] --> FEDORA["Fedora Linux (RPM / SELinux / Wayland)"]
    FEDORA --> ATOMIC["Fedora Atomic & bootc (System as an OCI image)"]
    ATOMIC --> UBLUE["Universal Blue (ublue-os/base-main + akmods OGC)"]

    AEON["openSUSE Aeon (Lean philosophy, Btrfs + Snapper, simple first boot)"] -. "UX and disk inspiration" .-> TAMAGI
    BLUEFIN["Bluefin & Bazzite (DX, Dev Containers, gaming base, open AI)"] -. "DX / AI / gaming inspiration" .-> TAMAGI
    COSMIC["System76 COSMIC (Native Rust + Wayland desktop)"] --> TAMAGI
    UBLUE --> TAMAGI["Tamagi OS 1.5 (Kazunobu M)"]

    TAMAGI --> DXAI["Tamagi-DxAI (Atomic workstation for AI, dev, containers, VMs and games)"]
    TAMAGI --> SKL["Tamagi-SKL (Lean, locked and auditable school edition)"]
```

### In one sentence
> **Tamagi is the meeting point between the lean simplicity of openSUSE Aeon, the Cloud-Native/DX engineering of Universal Blue (Bluefin/Bazzite) and the modern Rust desktop of COSMIC — designed from the core up for workflows with local AI and safe autonomous agents.**

---

## 2. The 3 generations of Linux distros (and where Tamagi stands)

To understand why Tamagi works differently from a regular Ubuntu or Arch, it helps to see the three generations of architecture on the Linux desktop:

| Generation | Examples | How the system works | Strengths and limits |
|---|---|---|---|
| **1st — Classic (Mutable)** | Ubuntu, Linux Mint, Debian, Arch, Fedora Workstation, Pop!_OS | `apt`, `dnf` or `pacman` change files directly in `/usr` live. | Maximum familiarity, but an interrupted update or a conflicting PPA/AUR can break the system; hard to reproduce the machine exactly. |
| **2nd — Classic immutable** | Fedora Silverblue/Kinoite, openSUSE Aeon/MicroOS, SteamOS, NixOS | `/usr` is read-only; updates create a whole new version with rollback. | Much more reliable; however traditional tools like `rpm-ostree` or complex configurations create friction to install drivers, native apps or dev packages. |
| **3rd — Bootable Containers (`bootc` + `composefs`)** | Universal Blue (new generation), Bluefin Dakota, **Tamagi OS** | The whole OS is a **signed OCI image** (`cosign`) delivered via a registry (GHCR), started with **`systemd-boot`**, with integrity verification and reversible extensions (`systemd-sysext`). | 100% atomic background update, automatic rollback with quarantine, zero accumulated "dirt" in `/usr` and clean extensibility without rebuilding the image. |

**Tamagi OS** is born fully in the **3rd generation** (`bootc` + `composefs` + `systemd-boot` + Btrfs subvolumes), without carrying the legacy of GRUB or mixed managers.

---

## 3. How Tamagi compares to the main distros

| Distro | Base | Desktop | Main focus | How Tamagi differs |
|---|---|---|---|---|
| **Ubuntu / Linux Mint** | Debian | GNOME / Cinnamon | Traditional general use | Tamagi is atomic (does not break on updates), has automatic rollback with quarantine, Btrfs snapshots of the home folder (`tamagi rewind`) and comes ready for containers and AI. |
| **Pop!_OS** | Ubuntu | COSMIC | Productivity and creators | Both use **COSMIC**, but Pop!_OS is mutable (APT/Ubuntu), while Tamagi delivers COSMIC on an atomic `bootc` + Fedora 45 + OGC kernel + **Ipê / Material 3** palette base. |
| **Arch / CachyOS** | Arch | Various | Full control and bleeding-edge packages | Tamagi delivers modern performance (OGC kernel + `sched_ext` `scx_rustland`/`scx_rusty`), but **without manual maintenance**: anyone who wants Arch/AUR packages uses `tamagi dev box create arch` without risking the host. |
| **Fedora Silverblue / COSMIC Atomic** | Fedora | GNOME / COSMIC | "Pure" atomic desktop | Tamagi removes the `rpm-ostree` friction with reversible `tamagi layer` layers (`systemd-sysext`), its own installer with `/var/home` preservation, codecs/multimedia, local AI (`llama.cpp` Vulkan) and a single CLI (`tamagi`). |
| **Bluefin / Bazzite** | Universal Blue | GNOME / KDE | Cloud-Native DX (Bluefin) and Gaming (Bazzite) | Tamagi draws directly from the same Universal Blue family, but adopts **COSMIC** (Rust), is **leaner at the base** (installs everything on demand), brings an **agentic jail with Shadow CoW + Egress Guard + `flights`** and offers the **Tamagi-SKL** school edition on the same ISO. |
| **openSUSE Aeon** | openSUSE | GNOME | Minimalist immutable desktop "that stays out of the way" | Tamagi adopts the same minimalist discipline (clean base, `--user` Flatpaks, Btrfs snapshots, simple first login), adding `bootc`, COSMIC, `tamagi layer`, native `mise` and a full AI/agent stack. |
| **ChromeOS Flex** | ChromiumOS | Ash | Schools, labs and web terminals | **Tamagi-SKL** occupies exactly that space — but 100% **open Linux, with no mandatory Google account**, with a locked panel, automatic login/cookie cleanup keeping a 15-day auditable history and remote management via SSH/Cockpit. |

---

## 4. Tamagi's layered architecture (the "mental model")

In Tamagi, **each kind of software lives in the right place**, so you get native speed where it matters and isolation where it reduces risk:

```text
┌───────────────────────────────────────────────────────────────────────────┐
│ Layer 4 · Heavy projects and full isolation                               │
│   VS Code + Dev Containers (Podman) · Distrobox (Fedora/Ubuntu/Arch/SUSE) │
│   Local databases & MCPs in Podman Quadlets · QEMU/KVM VMs (Cockpit)      │
├───────────────────────────────────────────────────────────────────────────┤
│ Layer 3 · Runtimes, CLIs and AI agents in the user (~/.local)             │
│   native mise (Node/Python/uv/Go/Rust) · Claude, Codex, Qwen, Gemini, agy │
│   Protected by agent-jail (bwrap) + Shadow CoW Btrfs + Egress Guard       │
├───────────────────────────────────────────────────────────────────────────┤
│ Layer 2 · Graphical apps (Flatpak --user in /var/home)                    │
│   Flathub + COSMIC Flatpak · portable and isolated (zero system Flatpak)  │
├───────────────────────────────────────────────────────────────────────────┤
│ Layer 1 · Reversible native extensions (tamagi layer / systemd-sysext)    │
│   Native Chrome/Firefox/Vivaldi · Steam/Lutris · NVIDIA/ROCm · VS Code    │
│   Docker · Wireshark/LACT/Sniffnet · removable in 1 command, no reboot    │
├───────────────────────────────────────────────────────────────────────────┤
│ Layer 0 · Read-only atomic base image (bootc + composefs)                 │
│   Universal Blue (Fedora 45) · OGC kernel (sched_ext + NPUs) · COSMIC     │
│   llama.cpp (Vulkan/CPU) · Podman · Tailscale · systemd-boot + Snapper    │
└───────────────────────────────────────────────────────────────────────────┘
```

### Why this separation changes the game
- **Immutable base system (`Layer 0`):** never accumulates junk from broken packages; updates arrive signed (`cosign`) from GHCR and, if a boot fails, `tamagi-boot-check` goes back to the previous version on its own and quarantines the bad digest.
- **Native when you really need it (`Layer 1`):** GPU drivers, `ROCm`, `Steam`, `VS Code` and native `Chrome` come in as reversible `systemd-sysext` layers (`tamagi install --native ...` / `tamagi remove ...`) — without touching the bytes of the base system.
- **Safe AI by default (`Layer 3`):** Tamagi treats **AI agents that execute code** as first-class citizens — with local `llama.cpp` (Vulkan) ready, native `mise` on `DxAI` to run agents/MCPs without friction, a per-project jail (`agent-jail`), instant Btrfs clones (`--shadow`), a per-domain egress firewall (`--egress-guard`) and an audit black box (`tamagi ai flights`).

---

## 5. Two editions on the same ISO

A rare trait in the Linux universe is that Tamagi delivers **two editions with distinct purposes** from the same `Containerfile`, deduplicated on the same ISO:

1. **`Tamagi-DxAI`** *(workstation & AI)*
   - For developers, engineers, local/agentic AI enthusiasts and advanced users.
   - Brings full COSMIC with tiling, `llama.cpp` Vulkan, native `mise`, `cosmic-ext-storage` + `rclone`, `btm`, QEMU/KVM + Cockpit Machines on demand, the Bazzite gaming base (`gamescope`, `mangohud`, `gamemode`, Vulkan 32/64-bit) and the whole `tamagi ai` suite.
2. **`Tamagi-SKL`** *(school & lab)*
   - An open, lightweight and controlled alternative to ChromeOS/Windows in educational environments.
   - Removes the graphical store, `llama.cpp`, `mise`, `libvirt` and dev extras; creates two accounts (`admin` with `sudo` + `aluno` with autologin and no `sudo`), locks the COSMIC panel, manages Chromium (no saved passwords, clears login/cookies on close, 15-day auditable history) and enables remote management via SSH (`wheel`) + Cockpit + `tamagi sys skl`.

---

## 6. Who Tamagi is for — and who it is not for

### Tamagi was made for you if:
- You want a **modern, fast and practically unbreakable Linux**, without having to "fix" updates;
- You work with **code, containers, VMs or AI agents** (local or in the cloud) and want real safety when letting agents touch repositories;
- You like the cleanliness of **COSMIC (Rust)** with a sober look (**Ipê / Material 3**), but prefer an **atomic Fedora/Universal Blue** base over Debian/APT;
- You need to deploy standardized, auditable **school labs or study machines** (`Tamagi-SKL`).

### Another distro may fit better if:
- You want to freely modify `/usr` via `pacman`/`apt` every day and compile system packages manually (better go with **Arch**, **CachyOS** or **Gentoo**);
- You depend exclusively on **GNOME** or **KDE Plasma** already integrated out of the box (better go with **Bluefin**, **Aurora**, **Bazzite** or **openSUSE Aeon**);
- You prefer a 100% declarative system based on a functional language from the kernel down to `~/.bashrc` (better go with **NixOS**).

---

## 7. The philosophy summarized in 11 commands (`tamagi`)

Instead of scattering dozens of disconnected tools, Tamagi concentrates the whole system into a single static Rust CLI:

| Command | Role in the system |
|---|---|
| `tamagi ai` | Local AI (`llama.cpp`), code agents, `run --shadow`, `egress-guard`, `flights` and MCP Quadlets |
| `tamagi dev` | Distrobox boxes (`fedora`/`ubuntu`/`arch`/`opensuse`), local databases, workspaces, `try` and `isolate` |
| `tamagi install` | Curated catalog + live Flathub search + `--native` (`sysext`) and `--flatpak` installs |
| `tamagi remove` | Unified uninstall (Flatpak, browsers, native layers, catalog apps and agents) |
| `tamagi update` | Full atomic update (`bootc` image, layers, Flatpaks, boxes, agents, `mise`, Quadlets) |
| `tamagi rewind` | Unified timeline of home-folder snapshots (Snapper) and system versions |
| `tamagi layer` | Direct management of the reversible `systemd-sysext` native layers |
| `tamagi vm` | QEMU/KVM virtual machines with Cockpit Machines (activated on demand by socket) |
| `tamagi shield` | Hardening (`harden`), temporary permissions (`lease`), privacy mode and `tailscale` |
| `tamagi sys` | `doctor`, `status`, `setup`, `perf` (`sched_ext`), `desktop`, `skl` and declarative state (`tamagi.toml`) |
| `tamagi why` | Instant provenance inspector for any file, command, port or service on the system |

---

*Related guides:* [Atomic Update Guide (`docs/atualizacao.md`)](./atualizacao.md) · [Roadmap 2.0 "Tachico B" (`ROADMAP-2.0.md`)](../ROADMAP-2.0.md)
