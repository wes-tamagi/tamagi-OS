#!/usr/bin/env bash
# tamagi-bazzite-setup.sh — Bring the best of Tamagi-OS onto Bazzite-DX.
#
# Design principles:
#   - Zero RPM layering (no rpm-ostree install): keeps bootc atomic updates clean.
#   - Preserves automatic atomic updates via Universal Blue's uupd.timer.
#   - Installs user-space tools via Homebrew, Flatpak, Podman Quadlets, and ~/.local/bin.
#   - Idempotent: safe to re-run at any time.
#
# Usage:
#   ./tamagi-bazzite-setup.sh [--with-flatpaks] [--with-devbox] [--with-ai-agents]

set -euo pipefail

WITH_FLATPAKS=false
WITH_DEVBOX=false
WITH_AI_AGENTS=false

for arg in "$@"; do
    case "$arg" in
        --with-flatpaks) WITH_FLATPAKS=true ;;
        --with-devbox)   WITH_DEVBOX=true ;;
        --with-ai-agents) WITH_AI_AGENTS=true ;;
        -h|--help)
            sed -n '2,15p' "$0"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." 2>/dev/null && pwd || true)"
LOCAL_BIN="${HOME}/.local/bin"
RELEASE_URL="${TAMAGI_RELEASE_URL:-https://github.com/wes-tamagi/tamagi-OS/releases/download/bazzite-dx-v1.0.0/tamagi-bazzite-dx.tar.gz}"

log()  { printf '\033[1;34m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }

ensure_path() {
    mkdir -p "${LOCAL_BIN}"
    if [[ ":${PATH}:" != *":${LOCAL_BIN}:"* ]]; then
        export PATH="${LOCAL_BIN}:${PATH}"
    fi
}

check_bazzite_dx_and_updates() {
    log "Checking OS image and atomic/automatic updates (bootc + uupd)..."

    if [[ -f /run/ostree-booted ]]; then
        if command -v bootc >/dev/null 2>&1; then
            bootc status --format=humanreadable 2>/dev/null | head -n 12 || true
        fi
    else
        warn "Not running on an ostree/bootc host; skipping bootc check."
    fi

    if command -v rpm-ostree >/dev/null 2>&1; then
        local layered
        layered="$(rpm-ostree status --json 2>/dev/null | python3 -c '
import json, sys
data = json.load(sys.stdin)
booted = next((d for d in data.get("deployments", []) if d.get("booted")), {})
print(" ".join(booted.get("requested-packages", [])))
' 2>/dev/null || true)"
        if [[ -n "${layered}" ]]; then
            warn "Layered RPM packages detected (${layered}). Consider removing overlays so atomic updates stay clean."
        fi
    fi

    if systemctl list-unit-files uupd.timer >/dev/null 2>&1; then
        if ! systemctl is-enabled --quiet uupd.timer; then
            log "Enabling uupd.timer for automatic atomic updates..."
            sudo systemctl enable --now uupd.timer
        else
            log "uupd.timer is active (OS + Flatpak + Brew + Distrobox auto-updates)."
        fi
    else
        warn "uupd.timer not found. Ensure you are running Bazzite-DX / Universal Blue."
    fi
}

install_brew_tools() {
    if ! command -v brew >/dev/null 2>&1; then
        warn "Homebrew not found in PATH. On Bazzite-DX, run 'ujust' or check /home/linuxbrew/.linuxbrew/bin/brew."
        return 0
    fi

    log "Installing core CLI & local AI tools via Homebrew (zero OS layering)..."
    local formulae=(
        llama.cpp
        starship
        bottom
        mise
        jq
        ripgrep
        fd
    )
    for pkg in "${formulae[@]}"; do
        if ! brew list --formula "$pkg" >/dev/null 2>&1; then
            brew install "$pkg"
        fi
    done
}

install_from_release() {
    if ! command -v curl >/dev/null 2>&1; then
        warn "curl not found; cannot download release binaries."
        return 1
    fi

    local tmp_dir
    tmp_dir="$(mktemp -d)"
    trap 'rm -rf "${tmp_dir}"' RETURN

    log "Downloading precompiled binaries from ${RELEASE_URL}..."
    if curl -fsSL "${RELEASE_URL}" -o "${tmp_dir}/bundle.tar.gz" \
        && tar -xzf "${tmp_dir}/bundle.tar.gz" -C "${tmp_dir}"; then
        local bin_dir="${tmp_dir}/tamagi-bazzite-dx/bin"
        if [[ -x "${bin_dir}/agent-jail" ]]; then
            install -Dm755 "${bin_dir}/agent-jail" "${LOCAL_BIN}/agent-jail"
        fi
        if [[ -x "${bin_dir}/tamagi" ]]; then
            install -Dm755 "${bin_dir}/tamagi" "${LOCAL_BIN}/tamagi"
        fi
        return 0
    fi

    warn "Release download failed; ensure a GitHub Release exists or clone the repo."
    return 1
}

install_tamagi_bins() {
    local bundled_bin="${SCRIPT_DIR}/bin"
    if [[ -x "${bundled_bin}/agent-jail" ]]; then
        log "Installing precompiled agent-jail to ${LOCAL_BIN}/agent-jail..."
        install -Dm755 "${bundled_bin}/agent-jail" "${LOCAL_BIN}/agent-jail"
        if [[ -x "${bundled_bin}/tamagi" ]]; then
            log "Installing precompiled tamagi CLI to ${LOCAL_BIN}/tamagi..."
            install -Dm755 "${bundled_bin}/tamagi" "${LOCAL_BIN}/tamagi"
        fi
        return 0
    fi

    if [[ -n "${REPO_ROOT}" && -d "${REPO_ROOT}/rust/agent-jail" ]]; then
        install_agent_jail
        return 0
    fi

    install_from_release
}

install_agent_jail() {
    if ! command -v bwrap >/dev/null 2>&1; then
        warn "bubblewrap (bwrap) not found; agent-jail requires bwrap."
        return 1
    fi

    local jail_src="${REPO_ROOT}/rust/agent-jail"
    if [[ ! -d "${jail_src}" ]]; then
        warn "agent-jail source not found at ${jail_src}; skipping."
        return 0
    fi

    if ! command -v cargo >/dev/null 2>&1; then
        if command -v brew >/dev/null 2>&1; then
            log "Installing rustup/rust via Homebrew to build agent-jail..."
            brew install rust
        else
            warn "cargo not found; install Rust (e.g. via brew install rust) to build agent-jail."
            return 0
        fi
    fi

    log "Building and installing Tamagi agent-jail to ${LOCAL_BIN}/agent-jail..."
    cargo build --release --manifest-path "${REPO_ROOT}/rust/Cargo.toml" -p agent-jail
    install -Dm755 "${REPO_ROOT}/rust/target/release/agent-jail" "${LOCAL_BIN}/agent-jail"
}

setup_quadlet_dirs() {
    log "Ensuring Podman Quadlet and Tamagi user directories exist..."
    mkdir -p "${HOME}/.config/containers/systemd"
    mkdir -p "${HOME}/.local/share/tamagi"

    if ! systemctl --user is-enabled --quiet podman.socket 2>/dev/null; then
        systemctl --user enable --now podman.socket 2>/dev/null || true
    fi
}

install_ai_agents() {
    log "Installing AI coding agents in user space..."
    if command -v npm >/dev/null 2>&1 || command -v mise >/dev/null 2>&1; then
        if ! command -v npm >/dev/null 2>&1 && command -v mise >/dev/null 2>&1; then
            mise use -g node@lts
            eval "$(mise activate bash)"
        fi
        npm install -g @anthropic-ai/claude-code @openai/codex @qwen-code/qwen-code opencode-ai 2>/dev/null || \
            warn "Some npm AI agents failed to install; check npm permissions/network."
    else
        warn "npm/mise not available; install Node via 'mise use -g node@lts' first."
    fi
}

install_flatpaks() {
    if ! command -v flatpak >/dev/null 2>&1; then
        warn "flatpak not found; skipping."
        return 0
    fi

    log "Installing curated Flathub apps..."
    flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    local apps=(
        org.kde.okular
        org.kde.kdenlive
        org.kde.krita
        org.libreoffice.LibreOffice
        app.zen_browser.zen
    )
    for app in "${apps[@]}"; do
        flatpak install -y --noninteractive flathub "$app" || true
    done
}

setup_devbox() {
    if ! command -v distrobox >/dev/null 2>&1; then
        warn "distrobox not found; skipping."
        return 0
    fi

    if ! distrobox list --no-color 2>/dev/null | grep -qE '^\s*[^|]+\|\s*tamagi-dev\s*\|'; then
        log "Creating 'tamagi-dev' Fedora distrobox..."
        distrobox create --name tamagi-dev --image quay.io/fedora/fedora:latest --yes
    else
        log "Distrobox 'tamagi-dev' already exists."
    fi
}

main() {
    ensure_path
    check_bazzite_dx_and_updates
    install_brew_tools
    install_tamagi_bins
    setup_quadlet_dirs

    if [[ "${WITH_AI_AGENTS}" == "true" ]]; then
        install_ai_agents
    fi
    if [[ "${WITH_FLATPAKS}" == "true" ]]; then
        install_flatpaks
    fi
    if [[ "${WITH_DEVBOX}" == "true" ]]; then
        setup_devbox
    fi

    log "Done! Atomic updates remain managed by 'uupd' (check with: sudo uupd --dry-run or systemctl status uupd.timer)."
}

main "$@"
