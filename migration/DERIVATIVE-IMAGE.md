# Future Derivative Image Blueprint (`bazzite-dx` + Tamagi)

This document keeps a ready-to-use **AI prompt** and **Containerfile skeleton** in case you later decide to move from the post-install script (`tamagi-bazzite-setup.sh`) to a custom OCI image derived from **Bazzite-DX**.

When to switch to a derivative image:
- You need to provision multiple machines or an ISO out-of-the-box (e.g., fleet/school deployments or pre-configured workstations).
- You want `agent-jail`, `tamagi-ai`, and `/etc/uupd/config.json` baked read-only into `/usr` and signed with `cosign`.

---

## 1. Ready-to-Use Prompt for an AI Agent

Copy and paste this prompt when starting the derivative image repository (e.g., from Universal Blue's `image-template`):

```text
Create a bootc OCI derivative image based on Universal Blue's `bazzite-dx`
(`ghcr.io/ublue-os/bazzite-dx:stable`, plus a `-nvidia` variant using
`ghcr.io/ublue-os/bazzite-dx-nvidia:stable`).

Requirements:
1. Keep Bazzite-DX's kernel, KDE Plasma desktop, gaming stack, Homebrew,
   Distrobox, and `uupd` atomic/automatic update engine completely intact.
2. Add a multi-stage Rust build step that compiles `agent-jail` (and the
   reduced `tamagi-ai` CLI if present) statically (`+crt-static`) and installs
   them into `/usr/libexec/tamagi/agent-jail` and `/usr/bin/tamagi-ai`.
3. Optionally copy curated Podman Quadlet templates and `/etc/uupd/config.json`
   to guarantee automatic background updates (bootc + Flatpak + Brew + Distrobox).
4. Do NOT add heavy RPM overlays, custom kernels, or custom installers. Keep
   build_files minimal and deterministic.
5. Set up GitHub Actions to build, sign with cosign, and push to `ghcr.io`,
   plus a `Justfile` with `build`, `lint`, and `switch` targets.
```

---

## 2. Starter `Containerfile` Skeleton

```dockerfile
ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite-dx
ARG BASE_TAG=stable

# Stage 1: Build static Tamagi Rust tools (agent-jail)
FROM quay.io/fedora/fedora:42 AS tamagi-tools
RUN dnf -y install --setopt=install_weak_deps=False cargo rust gcc glibc-static \
    && dnf clean all
COPY rust /src
WORKDIR /src
RUN cargo test --release --locked -p agent-jail \
    && RUSTFLAGS="-C target-feature=+crt-static" \
       cargo build --release --locked --target x86_64-unknown-linux-gnu -p agent-jail \
    && install -Dm755 /src/target/x86_64-unknown-linux-gnu/release/agent-jail \
       /out/usr/libexec/tamagi/agent-jail

# Stage 2: Derivative Bazzite-DX image
FROM ${BASE_IMAGE}:${BASE_TAG}

COPY --from=tamagi-tools /out/usr /usr

# Optional: custom uupd policy or Quadlet defaults
# COPY system_files/etc/uupd/config.json /etc/uupd/config.json

RUN systemctl enable uupd.timer \
    && bootc container lint
```

---

## 3. Switching an Existing Bazzite-DX Machine to the Derivative Image

Once built and signed in `ghcr.io/<owner>/<image>:stable`:

```bash
sudo bootc switch ghcr.io/<owner>/<image>:stable
```
