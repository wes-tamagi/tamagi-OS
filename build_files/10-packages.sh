#!/usr/bin/bash
# Install the edition's packages (dxai or skl), Tailscale (official signed repo)
# and official binaries verified by SHA-256 (starship, bottom, Roboto Flex).

EDITION=${TAMAGI_EDITION:-dxai}
case "$EDITION" in
    dxai)       PKG_FILE=/ctx/build_files/packages.txt ;;
    skl)        PKG_FILE=/ctx/build_files/packages-skl.txt ;;
    *)          echo "invalid TAMAGI_EDITION: $EDITION (use dxai or skl)" >&2; exit 1 ;;
esac

mapfile -t PACKAGES < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$PKG_FILE" | grep -v '^$')
dnf5 -y install --setopt=install_weak_deps=False --allowerasing "${PACKAGES[@]}"

# Optional dark/light variant subpackages of Papirus (when split out in Fedora).
dnf5 -y install --setopt=install_weak_deps=False papirus-icon-theme-dark papirus-icon-theme-light 2>/dev/null || true

# Full multimedia codecs via RPM Fusion Free (+ native Steam on DxAI via
# RPM Fusion Nonfree; both disabled after the build for runtime determinism).
rpmfusion_rpms=("https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VERSION}.noarch.rpm")
if [[ $EDITION == dxai ]]; then
    rpmfusion_rpms+=("https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_VERSION}.noarch.rpm")
fi
dnf5 -y install --setopt=install_weak_deps=False "${rpmfusion_rpms[@]}"
dnf5 -y install --setopt=install_weak_deps=False --allowerasing \
    ffmpeg mesa-va-drivers-freeworld gstreamer1-plugins-bad-free gstreamer1-plugins-ugly-free
if [[ $EDITION == dxai ]]; then
    # Native Steam + 32-bit audio/network/gamescope libraries for maximum
    # compatibility with GE-Proton, gamescope and MangoHud (Bazzite style).
    dnf5 -y install --setopt=install_weak_deps=False --allowerasing \
        steam pipewire-alsa.i686 alsa-plugins-pulseaudio.i686
    dnf5 -y install --setopt=install_weak_deps=False gamescope-libs gamescope-libs.i686 2>/dev/null || true
fi
for r in /etc/yum.repos.d/*rpmfusion*.repo /usr/lib/yum.repos.d/*rpmfusion*.repo /usr/share/dnf5/repos.d/*rpmfusion*.repo; do
    [[ -f $r ]] && sed -i 's/^enabled=1/enabled=0/' "$r"
done

# 100% Flathub: remove any Fedora Flatpak remotes and ensure the official Flathub remote.
rm -f /etc/flatpak/remotes.d/fedora*.flatpakrepo
install -d /etc/flatpak/remotes.d
curl -fsSL -o /etc/flatpak/remotes.d/flathub.flatpakrepo https://dl.flathub.org/repo/flathub.flatpakrepo

# Tailscale pre-available (official signed repository; disabled after the
# build so the image does not query external repos at runtime; service off
# by default until the user enables it).
curl -fsSL -o /etc/yum.repos.d/tailscale.repo https://pkgs.tailscale.com/stable/fedora/tailscale.repo
dnf5 -y install --setopt=install_weak_deps=False tailscale
sed -i 's/^enabled=1/enabled=0/' /etc/yum.repos.d/tailscale.repo
command -v tailscale >/dev/null || { echo "tailscale not installed" >&2; exit 1; }

# distrobox 1.8.2.5 x podman 6: fix the ":ro:rslave" -> ":ro,rslave" option.
DBX=/usr/bin/distrobox-create
if [[ -f $DBX ]]; then
    if grep -qF ':ro${rslave}"' "$DBX"; then
        sed -i 's/:ro${rslave}"/:ro,rslave"/' "$DBX"
        echo "distrobox-create: read-only volume fixed (:ro,rslave)"
    fi
    if grep -qE ':ro\$\{rslave\}|:ro:rslave' "$DBX"; then
        echo "distrobox-create still produces ':ro:rslave' (podman 6 rejects it)" >&2; exit 1
    fi
    sh -n "$DBX"
fi

# The default browser is native Chromium; Firefox leaves the image.
dnf5 -y remove firefox firefox-langpacks 2>/dev/null || true
# Minimal Plasma shell (RFC §3.5): KDE apps come from Flathub, never from RPMs.
rpm -q plasma-workspace kwin plasma-login-manager dolphin >/dev/null || { echo "the Plasma shell is incomplete" >&2; exit 1; }
# Discover: Flatpak backend only, no notifier (system updates are tamagi-update's).
# A base that ships them (fedora-kinoite) loses them here. Konsole is the terminal
# (packages.txt), Ptyxis is not.
dnf5 -y remove --no-autoremove plasma-discover-rpm-ostree plasma-discover-packagekit plasma-discover-notifier ptyxis 2>/dev/null || true
for p in plasma-discover-rpm-ostree plasma-discover-packagekit plasma-discover-notifier ptyxis; do
    if rpm -q "$p" >/dev/null 2>&1; then echo "$p must not be in the image" >&2; exit 1; fi
done
# A single command: `tamagi` (no ujust).
if command -v ujust >/dev/null 2>&1; then echo "ujust is still in the image" >&2; exit 1; fi

# SKL edition (School): no graphical store (Flatpaks only via terminal),
# no llama.cpp, no chromedriver, no heavy AI/dev tools.
if [[ $EDITION == skl ]]; then
    if rpm -q plasma-discover >/dev/null 2>&1; then echo "SKL ships no graphical store" >&2; exit 1; fi
    rm -rf /usr/bin/llama-* /usr/lib64/ggml /usr/lib64/libllama* /usr/lib64/libggml* \
           /usr/share/licenses/llama.cpp /usr/bin/claude /usr/bin/opencode \
           /usr/bin/qwen /usr/bin/qwen-code /usr/bin/hermes \
           /usr/lib/systemd/user/llama-server.service
    echo "$EDITION: llama.cpp and AI extras removed from the image"
else
    command -v gnome-disks >/dev/null || { echo "gnome-disk-utility missing in Tamagi-DxAI" >&2; exit 1; }
    command -v rclone >/dev/null || { echo "rclone missing in Tamagi-DxAI" >&2; exit 1; }
    command -v steam >/dev/null || { echo "native steam missing in Tamagi-DxAI" >&2; exit 1; }
fi

# Tools with no Fedora package: official binaries with a checked SHA-256.
tmp=$(mktemp -d)
cd "$tmp" || exit 1

curl -fsSLO "https://github.com/starship/starship/releases/download/${STARSHIP_VERSION}/starship-x86_64-unknown-linux-gnu.tar.gz"
curl -fsSLO "https://github.com/starship/starship/releases/download/${STARSHIP_VERSION}/starship-x86_64-unknown-linux-gnu.tar.gz.sha256"
echo "$(cat starship-x86_64-unknown-linux-gnu.tar.gz.sha256)  starship-x86_64-unknown-linux-gnu.tar.gz" | sha256sum -c -
tar -xzf starship-x86_64-unknown-linux-gnu.tar.gz starship
install -Dm755 starship /usr/bin/starship

# bottom (btm): Rust TUI system monitor (replaces btop).
curl -fsSLO "https://github.com/ClementTsang/bottom/releases/download/${BOTTOM_VERSION}/bottom_x86_64-unknown-linux-gnu.tar.gz"
echo "${BOTTOM_SHA256}  bottom_x86_64-unknown-linux-gnu.tar.gz" | sha256sum -c -
tar -xzf bottom_x86_64-unknown-linux-gnu.tar.gz btm
install -Dm755 btm /usr/bin/btm

# mise (Tamagi-DxAI only): runtime manager in ~/.local/share/mise
# (no root and without touching /usr) for Node/Python agents, MCPs and projects.
if [[ $EDITION != skl ]]; then
    curl -fsSLO "https://github.com/jdx/mise/releases/download/${MISE_VERSION}/mise-${MISE_VERSION}-linux-x64"
    curl -fsSLO "https://github.com/jdx/mise/releases/download/${MISE_VERSION}/SHASUMS256.txt"
    grep -E " (\./)?mise-${MISE_VERSION}-linux-x64\$" SHASUMS256.txt | sha256sum -c -
    install -Dm755 "mise-${MISE_VERSION}-linux-x64" /usr/bin/mise
fi

# Roboto Flex (Material 3 interface font; pinned commit + SHA-256; OFL-1.1).
ROBOTO_FLEX_COMMIT=739e06dc46ebb14cddd88b9768a6c1504d4677f6
ROBOTO_FLEX_URL="https://raw.githubusercontent.com/googlefonts/roboto-flex/$ROBOTO_FLEX_COMMIT"
curl -fsSL -o RobotoFlex.ttf "$ROBOTO_FLEX_URL/fonts/RobotoFlex%5BGRAD,XOPQ,XTRA,YOPQ,YTAS,YTDE,YTFI,YTLC,YTUC,opsz,slnt,wdth,wght%5D.ttf"
curl -fsSL -o OFL.txt "$ROBOTO_FLEX_URL/OFL.txt"
sha256sum -c - <<'SUMS'
94a7ea95ccee28c54885a507e3cc0a534ce41ec61d413935df0e07261a7ffe63  RobotoFlex.ttf
454ec26838f2b8f2e2588e759dd3742577e0d305d3359a7b81c86641fcab7d21  OFL.txt
SUMS
install -Dm644 RobotoFlex.ttf /usr/share/fonts/roboto-flex/RobotoFlex.ttf
install -Dm644 OFL.txt /usr/share/licenses/roboto-flex/OFL.txt

cd /
rm -rf "$tmp"
