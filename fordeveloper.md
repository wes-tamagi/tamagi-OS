# Developer Orientation — Tamagi OS

A concise guide to get oriented in the Tamagi OS repository and start contributing safely.

---

## 1. Architecture at a Glance

Tamagi OS is an **atomic desktop Linux distribution** built as a `bootc` OCI container image on top of **Fedora `bootc`** (`quay.io/fedora/fedora-bootc:45`):

- **Kernel:** Official Fedora stock kernel (`KERNEL_FLAVOR=main`, native Secure Boot) + `v4l2loopback` built from RPM Fusion Free (`akmod-v4l2loopback`) with build tools stripped afterward.
- **Desktop:** KDE Plasma 6 (Wayland), curated and minimal, KDE apps from Flathub only; `systemd-boot` and `composefs`. The installer and first-login window are Rust + Kirigami (cxx-qt).
- **Editions (from the same source):**
  - `Tamagi-DxAI` (`dxai`) — daily workstation for AI agents (`llama.cpp`, `opencode`, MCP Quadlets), containers (`podman`/`distrobox`), VMs (`QEMU/KVM + Cockpit`), and native Steam/gaming.
  - `SKL` (`skl`; school + skills) — lean classroom/institutional edition, on Tamagi's version (managed Chromium, locked panel, SSH + Cockpit admin, no gaming/AI bloat).
- **Installer:** `tamagi-welcome --install` (Rust + Kirigami through `cxx-qt`, in `welcome/`) driving `/usr/libexec/tamagi-install` (`live/`).

---

## 2. Repository Map

| Path | Purpose |
|---|---|
| `Containerfile` | Main multi-stage image build (`llama.cpp`, the Kirigami welcome window, static Rust CLI tools, final `fedora-bootc` image; `TAMAGI_VARIANT=nvidia` for the NVIDIA image) |
| `skl/Containerfile` | Standalone `SKL` fork image build |
| `build_files/` | Ordered build scripts (`05-latest.sh` → `90-finalize.sh`) and package lists (`packages.txt`, `packages-skl.txt`) |
| `system_files/` | Static files copied directly into `/` of the image (CLI helpers, systemd units, Plasma defaults, `catalog.tsv`, `actions.toml`, `i18n/`) |
| `rust/` | Static Rust CLI workspace (`tamagi`, `tamagi-layer`, `tamagi-doctor`, `tamagi-why`, `tamagi-boot`, `agent-jail`) |
| `welcome/` | First-login assistant and live installer GUI (Rust + Kirigami: state machines in `src/`, windows in `qml/`) |
| `live/` | Multi-edition live ISO builder (`build-live.sh`, `build-iso.sh`, `/usr/libexec/tamagi-install`) |
| `tests/` | Image checks (`image.sh`), desktop smoke test (`desktop.sh`), VM/ISO end-to-end tests (`iso.sh`, `vm_check.py`), i18n checker (`i18n-strings.py`) |
| `Justfile` | All standard build, lint, test, and ISO tasks (`just` lists everything) |
| `docs/` | Guides and architectural notes (see `docs/arquitetura-recomendacoes.md`) |

---

## 3. Non-Negotiable Invariants

1. **Image purity:** Host RPM packages enter **only** via `build_files/` at build time. Runtime additions happen via `tamagi-layer` (`systemd-sysext`) or user Flatpaks (100% Flathub).
2. **Keep the image lean:** Optional apps belong in `system_files/usr/share/tamagi/catalog.tsv`, not baked into the base image (exceptions: virtualization, AI, and container stacks in `DxAI`).
3. **Deterministic builds:** Pin external binaries/commits with SHA-256 checksums, disable third-party RPM repos after build, and never leak host identity or timestamps.
4. **Once-per-image boot work:** Anything that only depends on the OS image runs in `/usr/libexec/tamagi/once-per-image`, not on every boot.
5. **Internationalization (i18n):** Commands and interfaces are in English. Any new user-facing string **must** have translations in `system_files/usr/share/tamagi/i18n/{pt,es,fr}.tsv` (otherwise `just lint` fails).
6. **Executable config is the source of truth:** When docs disagree with `Containerfile`, `build_files/`, `Justfile`, or `tests/`, fix the docs.

---

## 4. The `tamagi` CLI

All user-facing administration is consolidated under **5 top-level commands** (`rust/tamagi/src/main.rs`):

- `tamagi update` — atomic OS updates, layers, Flatpaks, boxes, agents, rollback
- `tamagi pkg` — unified catalog, live Flathub search, native `systemd-sysext` layers, COPR, browsers, gaming
- `tamagi ai` — local `llama.cpp`, OpenCode, jailed coding agents, Shadow CoW, Flight Recorder, MCP Quadlets
- `tamagi dev` — distrobox environments, local Podman Quadlet databases, VMs, workspaces, `try`, `isolate`
- `tamagi sys` — `doctor`, `cfs`, `status`, `why`, `rewind`, `shield`, `setup`, `perf`, `dns`, `lang`, `desktop`, `skl`, declarative `tamagi.toml`

Curated system actions live in `system_files/usr/share/tamagi/actions.toml` (shared by the command palette and the local AI agent).

---

## 5. Development & Validation Workflow

Run `just` to list all tasks. Validate changes in order, using the narrowest chain that exercises what you touched:

```bash
just lint                 # ShellCheck, Python AST, i18n string verification
just build                # Build Tamagi-DxAI OCI image + Rust unit tests + rechunk
just test                 # Run tests/image.sh inside the built image
just test-installer-ui    # Headless installer UI check (when touching welcome/)
just build-iso            # Assemble multi-edition live ISO
just test-iso             # Unattended VM install + boot + vm_check.py
```

**Important rules:**
- Never claim a change works from a build alone—report the exact checks that ran and passed, and explicitly note any that were skipped.
- Do not edit the tree or run another `just` command while a validation chain is running.
- Never run `podman` or `distrobox` inside a `bwrap` sandbox on the dev host.

---

## 6. Branches, Commits, and PRs

- **Never push directly to `main`.** Always work on a feature/fix branch and open a PR for owner review.
- Use Conventional Commits in English: `<type>(<scope>): <description>` (for example, `fix(boot): run ldconfig once per image`).
- Before committing changes that touch architecture, signing/supply chain, or user-visible behavior, check `AGENTS.md` for human decision gates.
