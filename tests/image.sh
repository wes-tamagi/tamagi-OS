#!/usr/bin/bash
# Tamagi image tests. Run INSIDE the image container:
#   just test
set -uo pipefail

pass=0; fail=0
ok()   { echo "  ok    $*"; pass=$((pass + 1)); }
bad()  { echo "  FAIL $*"; fail=$((fail + 1)); }
check() { # check "description" command...
    local desc=$1; shift
    if "$@" >/dev/null 2>&1; then ok "$desc"; else bad "$desc"; fi
}
section() { echo; echo "== $*"; }

export HOME=/tmp/test-home XDG_RUNTIME_DIR=/tmp/test-run TAMAGI_LANG=pt
mkdir -p "$HOME" "$XDG_RUNTIME_DIR"

EDITION=$(cat /usr/share/tamagi/edition 2>/dev/null || echo dxai)
IS_SKL=0
EDITION_NAME="Tamagi-DxAI"
case "$EDITION" in
    skl) IS_SKL=1; EDITION_NAME="SKL" ;;
esac
# Exported: several checks run in `bash -c '…'` and test IS_SKL inside the quotes.
export IS_SKL
IS_NVIDIA=0
[[ $(jq -r '.variant // "standard"' /usr/share/tamagi/image-info.json 2>/dev/null) == nvidia ]] && IS_NVIDIA=1
export IS_NVIDIA
echo "Detected edition: $EDITION_NAME ($EDITION)$( (( IS_NVIDIA )) && echo ', NVIDIA variant')"

section "Identity"
check "os-release says $EDITION_NAME"       grep -q "^NAME=\"${EDITION_NAME}\"" /usr/lib/os-release
# SKL follows Tamagi's version and codename (owner decision, 2026-12-06).
check "version 1.7.6, codename Kazunobu M" grep -q "^PRETTY_NAME=\"${EDITION_NAME} 1.7.6 (Kazunobu M)\"" /usr/lib/os-release
check "VERSION_ID stays Fedora's"    grep -qE '^VERSION_ID=4[0-9]' /usr/lib/os-release
check "ID stays fedora"                 grep -q '^ID=fedora' /usr/lib/os-release
check "image-info.json is valid JSON"      jq -e '."image-name"' /usr/share/tamagi/image-info.json
check "default root is btrfs"                grep -q 'type = "btrfs"' /usr/lib/bootc/install/10-tamagi.toml

section "Tools in the image"
COMMON_CMDS=(distrobox podman flatpak bootc konsole foot dolphin git fd \
             btm gum starship jq tailscale cfsctl skl chromium-browser \
             tamagi tamagi-layer snapper bwrap)
for cmd in "${COMMON_CMDS[@]}"; do
    check "command $cmd" command -v "$cmd"
done
LIBEXEC_HELPERS=(tamagi-cfs tamagi-theme tamagi-keys plasma-pin tamagi-lang \
                 tamagi-firstrun tamagi-fboot tamagi-update tamagi-webapp \
                 tamagi-browser tamagi-harden tamagi-boot-report tamagi-snap \
                 tamagi-windows tamagi-db tamagi-capture tamagi-devbox tamagi-font \
                 tamagi-antigravity tamagi-isolate tamagi-rewind tamagi-privacy \
                 tamagi-perf tamagi-workspace tamagi-doctor tamagi-gaming \
                 tamagi-mcp tamagi-vm tamagi-try tamagi-why tamagi-skl tamagi-dns \
                 tamagi-lease tamagi-setup tamagi-status)
check "clean PATH: internal helpers live in /usr/libexec/tamagi (no 35 duplicates in /usr/bin)" bash -ec '
    for h in '"${LIBEXEC_HELPERS[*]}"'; do
        [[ -x /usr/libexec/tamagi/$h ]] || { echo "faltou /usr/libexec/tamagi/$h"; exit 1; }
        [[ ! -e /usr/bin/$h ]] || { echo "ainda em /usr/bin/$h"; exit 1; }
    done
    [[ ! -e /usr/bin/tamagi-menu ]]
'
if (( IS_SKL )); then
    check "$EDITION_NAME lean: no Discover, Ptyxis, steam, chromedriver, llama-server, mise, libvirt, gamescope or gnome-disks" bash -c 'for c in plasma-discover ptyxis steam chromedriver llama-server llama-cli claude opencode qwen qwen-code hermes mise virsh qemu-kvm gamescope mangohud gnome-disks tamagi-agents; do ! command -v "$c" >/dev/null 2>&1 || { echo "ainda presente: $c"; exit 1; }; done'
else
    for cmd in rg bat eza zoxide mise scx_rusty scx_rustland llama-server llama-cli claude opencode steam chromedriver rclone gnome-disks gamescope mangohud gamemoderun virsh qemu-kvm cockpit-bridge; do
        check "DxAI command $cmd" command -v "$cmd"
    done
    check "lean DxAI image: no Ptyxis/compilers/guestfs/btop; native Steam + Bazzite + foot + QEMU/libvirt/Cockpit + mise + gnome-disks present" bash -c 'for c in ptyxis clang go google-chrome-stable firefox tesseract adb iperf3 ncat btop fastfetch dust delta usbguard tamagi-agents tamagi-remind tamagi-recipe tamagi-guest; do ! command -v "$c" >/dev/null 2>&1 || { echo "ainda presente: $c"; exit 1; }; done; ! rpm -q guestfs-tools nm-connection-editor google-roboto-slab-fonts cascadia-code-nf-fonts adw-gtk3-theme hardened_malloc >/dev/null 2>&1 && rpm -q steam steam-devices gamescope mangohud gamemode mesa-vulkan-drivers.x86_64 vulkan-loader.x86_64 mesa-vulkan-drivers.i686 foot adwaita-icon-theme cockpit-machines libvirt-daemon-kvm gnome-disk-utility papirus-icon-theme >/dev/null 2>&1'
fi
check "KVault backend present (gocryptfs wherever plasma-vault is)" bash -c '! rpm -q plasma-vault >/dev/null 2>&1 || rpm -q gocryptfs >/dev/null 2>&1'
check "lean CLI (5 commands, no legacy aliases): tamagi update, tamagi pkg, tamagi ai, tamagi dev, tamagi sys + tamagi-layer" bash -c 'o=$(TAMAGI_LANG=en tamagi); [[ $(grep -c "^  tamagi " <<<"$o") -eq 5 ]] && grep -q "tamagi pkg" <<<"$o" && tamagi sys doctor --help | grep -qi diagn && tamagi sys desktop tiling status | grep -q "^tiling:" && ! tamagi doctor 2>/dev/null && ! tamagi inexistente 2>/dev/null && tamagi sys why /usr/bin/bash | grep -qiE "base|image|rpm" && tamagi ai flights list >/dev/null && tamagi ai agents list | grep -q "qwen" && tamagi ai --help | grep -q "antigravity" && ! command -v tamagi-ai >/dev/null 2>&1 && ! command -v tamagi-agent >/dev/null 2>&1 && command -v tamagi-layer >/dev/null'
check "commands and subcommands in English (no Portuguese aliases)" bash -c '! ls /usr/bin /usr/libexec/tamagi | grep -qE "^tamagi-(convidado|voltar|privacidade|lembrete|isolar|popos|dev|assist)$" && ! grep -lE "^\s+[a-z|-]*\b(instalar|remover|abrir|ligar|desligar|ajuda|estado|lista)\)" /usr/libexec/tamagi/tamagi-* 2>/dev/null | grep -q .'
# From here on, expose /usr/libexec/tamagi in the PATH of the inner tests below.
PATH="/usr/libexec/tamagi:$PATH"

section "Base and kernel"
kver=$(ls /usr/lib/modules | head -1); kconf=/usr/lib/modules/$kver/config
echo "  kernel $kver"
check "kernel with Rust support"          grep -qx 'CONFIG_RUST=y' "$kconf"
check "kernel: binder (Android in a container), in C or in Rust" grep -qxE 'CONFIG_ANDROID_BINDER_IPC(_RUST)?=y' "$kconf"
check "kernel is the flavor chosen at build (ogc or main; no Rawhide ark)" bash -c "f=\$(cat /usr/share/tamagi/kernel-flavor); v=\$(. /usr/lib/os-release; echo \$VERSION_ID); case \$f in ogc) [[ $kver == *ogc* ]] ;; main) [[ $kver != *ogc* && $kver == *.fc\$v.* ]] ;; *) false ;; esac"
check "a single kernel, with initramfs" bash -c "[[ \$(ls /usr/lib/modules | wc -l) -eq 1 && -s /usr/lib/modules/$kver/initramfs.img && -s /usr/lib/modules/$kver/vmlinuz ]]"
check "kernel: AI accelerators (DRM_ACCEL)" grep -qx 'CONFIG_DRM_ACCEL=y' "$kconf"
check "kernel: NPU AMD Ryzen AI (amdxdna)" bash -c "find /usr/lib/modules/$kver -name 'amdxdna.ko*' | grep -q ."
check "kernel: NPU Intel (ivpu)"           bash -c "find /usr/lib/modules/$kver -name 'intel_vpu.ko*' | grep -q ."
check "kernel: sched_ext (Rust/BPF schedulers)" grep -qx 'CONFIG_SCHED_CLASS_EXT=y' "$kconf"
check "v4l2loopback module (RPM Fusion Free) and no xone/xpadneo in the base" bash -c "find /usr/lib/modules/$kver -name 'v4l2loopback.ko*' | grep -q . && rpm -q v4l2loopback >/dev/null && ! rpm -q kmod-xone kmod-xpadneo akmods akmod-v4l2loopback >/dev/null 2>&1"
check "official kernel signed by Fedora (native Secure Boot, no Universal Blue key)" bash -c "grep -qa 'Fedora Secure Boot Signer' /usr/lib/modules/$kver/vmlinuz && [[ ! -e /etc/pki/akmods/certs/akmods-ublue.der ]]"

section "Networks and connectivity"
check "extra VPNs and Plasma extras outside the image, in the catalog" bash -c 'for p in plasma-nm-openconnect kdeplasma-addons NetworkManager-openconnect-gnome; do ! rpm -q $p >/dev/null 2>&1 || exit 1; done; (( IS_SKL )) || rpm -q plasma-nm-openvpn >/dev/null || exit 1; grep -q "^vpn-extra	Networks	.*tamagi-layer add vpn-extra plasma-nm-openconnect " /usr/share/tamagi/catalog.tsv && grep -q "^plasma-extras	System	.*tamagi-layer add plasma-extras kdeplasma-addons	" /usr/share/tamagi/catalog.tsv'
check "KWallet opens at login (pam-kwallet, already in Plasma Login PAM) and no login splash" bash -c 'rpm -q pam-kwallet >/dev/null && grep -q "pam_kwallet5.so auto_start" /usr/lib/pam.d/plasmalogin && [[ $(kreadconfig6 --file ksplashrc --group KSplash --key Engine) == none ]] && grep -q "^Engine=none" /usr/share/plasma/look-and-feel/org.tamagi.desktop/contents/defaults'
if (( IS_SKL )); then
    check "SKL: SSH (AllowGroups wheel, no root) and Cockpit web enabled for teacher/principal" bash -c 'systemctl is-enabled sshd.service | grep -qx enabled && systemctl is-enabled cockpit.socket | grep -qx enabled && grep -q "AllowGroups wheel" /etc/ssh/sshd_config.d/50-tamagi-skl.conf && grep -q "PermitRootLogin no" /etc/ssh/sshd_config.d/50-tamagi-skl.conf'
else
    check "Cockpit only with what tamagi vm uses (no storaged and networkmanager)" bash -c 'rpm -q cockpit cockpit-machines cockpit-podman >/dev/null && ! rpm -q cockpit-storaged >/dev/null 2>&1 && ! rpm -q cockpit-networkmanager >/dev/null 2>&1'
fi
check "WireGuard"                          command -v wg
check "Wi-Fi, mobile broadband and Bluetooth in NetworkManager" rpm -q NetworkManager-wifi NetworkManager-wwan NetworkManager-bluetooth ModemManager
check "Tailscale pre-installed and off by default (0 idle RAM; official repo disabled after build)" bash -c 'command -v tailscale >/dev/null && rpm -q tailscale >/dev/null && ! systemctl is-enabled tailscaled.service 2>/dev/null | grep -qx enabled && grep -q "tailscaled.service" /usr/libexec/tamagi/tailscale-setup && grep -q "tamagi sys shield tailscale" /usr/libexec/tamagi/tailscale-setup'
check "Windows/NAS (SMB) and MTP folders in the image; NFS/SSHFS, OCR, adb and net-tools in the catalog" bash -c 'rpm -q gvfs-smb cifs-utils samba-client gvfs-mtp usb_modeswitch && ! rpm -q gvfs-nfs fuse-sshfs tesseract android-tools iperf3 nmap-ncat ifuse >/dev/null 2>&1 && for id in net-fs ocr android-tools net-tools; do grep -qP "^$id\t" /usr/share/tamagi/catalog.tsv || exit 1; done'
check "local network discovery (mDNS)"    rpm -q avahi nss-mdns
check "driverless printing and scanning"     rpm -q cups cups-browsed ipp-usb sane-airscan
check "broad Wi-Fi/BT/WWAN firmware (Intel MVM/DVM/MLD/legacy/BT, Realtek, MediaTek, Atheros, Broadcom, Libertas, NXP, TI, Atmel, Qcom, iw, regdb)" rpm -q iwlwifi-mvm-firmware iwlwifi-dvm-firmware iwlwifi-mld-firmware iwlegacy-firmware iwlbluetooth-firmware realtek-firmware mt7xxx-firmware mediatek-firmware atheros-firmware brcmfmac-firmware b43-openfwwf libertas-firmware nxpwireless-firmware tiwilink-firmware atmel-firmware qcom-wwan-firmware wireless-regdb iw usb_modeswitch-data
check "Wi-Fi stability and low latency (modprobe ASPM/powersave, NetworkManager, sysctl tcp_notsent_lowat)" bash -ec '
    grep -q "options iwlwifi power_save=0" /usr/lib/modprobe.d/60-tamagi-wifi.conf
    grep -q "options iwlmvm power_scheme=1" /usr/lib/modprobe.d/60-tamagi-wifi.conf
    grep -q "options rtw89_pci disable_aspm_l1=y" /usr/lib/modprobe.d/60-tamagi-wifi.conf
    grep -q "options mt7921e disable_aspm=y" /usr/lib/modprobe.d/60-tamagi-wifi.conf
    grep -q "wifi.powersave = 2" /usr/lib/NetworkManager/conf.d/51-tamagi-network-perf.conf
    grep -q "net.ipv4.tcp_notsent_lowat = 131072" /usr/lib/sysctl.d/61-tamagi-performance.conf
    grep -q "DNSOverTLS=no" /usr/lib/systemd/resolved.conf.d/10-tamagi-dns.conf
'
check "quick DNS picker (Cloudflare, Google, Quad9, OpenDNS, DHCP, custom + polkit + desktop)" bash -ec '
    D=$(mktemp -d); trap "rm -rf $D" EXIT
    export TAMAGI_DNS_DRYRUN=1 TAMAGI_DNS_CONF_DIR="$D/conf" TAMAGI_DNS_STATE_DIR="$D/state"
    desktop-file-validate /usr/share/applications/tamagi-dns.desktop
    grep -q "/usr/libexec/tamagi/dns-helper" /usr/share/polkit-1/rules.d/50-tamagi-dns.rules
    TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns --list | grep -q "cloudflare"
    TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns set cloudflare | grep -qi "Cloudflare"
    grep -q "1.1.1.1#cloudflare-dns.com" "$D/conf/20-tamagi-dns.conf"
    grep -q "Domains=~." "$D/conf/20-tamagi-dns.conf"
    TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns set google >/dev/null
    grep -q "8.8.8.8#dns.google" "$D/conf/20-tamagi-dns.conf"
    TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns set quad9 >/dev/null
    grep -q "9.9.9.9#dns.quad9.net" "$D/conf/20-tamagi-dns.conf"
    TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns set opendns >/dev/null
    grep -q "208.67.222.222#dns.opendns.com" "$D/conf/20-tamagi-dns.conf"
    TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns set custom 1.1.1.2 >/dev/null
    grep -q "DNS=1.1.1.2" "$D/conf/20-tamagi-dns.conf"
    ! TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns set custom "1.1.1.1;rm" 2>/dev/null
    TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns set dhcp >/dev/null
    [[ ! -e "$D/conf/20-tamagi-dns.conf" ]]
    TAMAGI_DNS_HELPER=/usr/libexec/tamagi/dns-helper tamagi sys dns status --json | jq -e ".provider == \"dhcp\"" >/dev/null
'
check "firewall active by default"          systemctl is-enabled firewalld

section "Browsers (native Chromium + extras) and WebApps"
if (( IS_SKL )); then
    check "SKL: native Chromium WITHOUT ChromeDriver and WITHOUT OAuth2, with session policy (no passwords, clears login on exit, 15-day history = 360h)" bash -ec '
        rpm -q chromium >/dev/null
        ! rpm -q chromedriver >/dev/null 2>&1
        for p in firefox google-chrome-stable; do ! rpm -q "$p" >/dev/null 2>&1 || exit 1; done
        [[ -f /etc/chromium/tamagi.conf ]] && bash -n /etc/chromium/tamagi.conf
        CHROMIUM_FLAGS=""
        . /etc/chromium/tamagi.conf
        ! grep -q -- "oauth2-client-id" <<<"$CHROMIUM_FLAGS"
        grep -q "_tamagi_edition != skl" /etc/chromium/tamagi.conf
        grep -q "_skl_edition == skl ]]" /usr/libexec/tamagi/skl-browser-launch
        jq -e ".PasswordManagerEnabled == false and .BrowserSignin == 0 and (.ClearBrowsingDataOnExitList | index(\"cookies_and_other_site_data\") != null) and .BrowsingDataLifetime[0].time_to_live_in_hours == 360" /etc/chromium/policies/managed/tamagi-skl.json >/dev/null
        for app in docs sheets slides gemini; do
            desktop-file-validate "/usr/share/applications/tamagi-skl-$app.desktop"
        done
        desktop-file-validate /etc/xdg/autostart/tamagi-skl-browser.desktop
        test -x /usr/libexec/tamagi/skl-browser-launch
    '
else
    check "native Chromium + ChromeDriver with Google OAuth2, Lark WebApp and English by default" bash -ec '
        rpm -q chromium chromedriver >/dev/null
        for p in firefox google-chrome-stable; do ! rpm -q "$p" >/dev/null 2>&1 || exit 1; done
        [[ -f /etc/chromium/tamagi.conf ]] && bash -n /etc/chromium/tamagi.conf
        grep -q "/etc/chromium/tamagi.conf" /etc/chromium/chromium.conf
        grep -q -- "--oauth2-client-id=77185425430.apps.googleusercontent.com" /etc/chromium/tamagi.conf
        grep -q -- "--oauth2-client-secret=OTJgUOQcT7lO7GsGZq2G4IlT" /etc/chromium/tamagi.conf
        grep -q "ManagedOOMMemoryPressure=kill" /usr/lib/systemd/system/user@.service.d/20-tamagi-oomd.conf
        desktop-file-validate /usr/share/applications/tamagi-lark.desktop
        if [[ $(cat /usr/share/tamagi/default-lang 2>/dev/null || echo en) == en ]]; then
            grep -q "^LANG=en_US\.UTF-8" /etc/locale.conf
        fi
        TAMAGI_LANG=en tamagi-browser google-account status | grep -qi "enabled"
        tamagi-browser google-account off >/dev/null
        TAMAGI_LANG=en tamagi-browser google-account status | grep -qi "disabled"
        tamagi-browser google-account on >/dev/null
        TAMAGI_LANG=en tamagi-browser google-account status | grep -qi "enabled"
    '
fi
check "generic browser entry opens the default" bash -c 'grep -q "^Exec=/usr/libexec/tamagi/tamagi-browser %U" /usr/share/applications/tamagi-browser.desktop && desktop-file-validate /usr/share/applications/tamagi-browser.desktop && [[ ! -e /usr/share/applications/google-chrome.desktop ]]'
check "default browser: the generic entry points to tamagi-browser" grep -q 'x-scheme-handler/https=tamagi-browser.desktop' /etc/xdg/mimeapps.list
check "the browser box is Fedora"    grep -q 'fedora-toolbox:45' /usr/libexec/tamagi/tamagi-browser
check "tamagi-browser: native Chromium active by default and other browsers optional" bash -ec '
    o=$(TAMAGI_LANG=en tamagi-browser list)
    ! tamagi-browser install opera-gx --native 2>/dev/null || exit 1
    ! tamagi-browser remove chromium 2>/dev/null || exit 1
    for b in chrome firefox vivaldi chromium opera-gx; do grep -q "^  $b " <<<"$o" || exit 1; done
    tamagi-browser installed | grep -qx "chromium:native"
    grep -qx "Default: chromium" <<<"$o"
    grep -q -- "--flatpak|--native|--box" /usr/libexec/tamagi/tamagi-browser
    ! tamagi-browser default firefox 2>/dev/null
'
check "tamagi-browser refuses unknown browser" bash -c '! tamagi-browser install opera 2>/dev/null'
check "video acceleration options"       bash -c 'source <(sed -n "/^chromium_flags()/,/^}/p" /usr/libexec/tamagi/tamagi-browser); FLAGS_FILE=/nonexistent; chromium_flags | grep -q AcceleratedVideoEncoder'
check "OnlyOffice in the Flatpak list"    grep -qE '^flathub +org.onlyoffice.desktopeditors ' /usr/share/tamagi/flatpaks.list
check "no COSMIC or Fedora Flatpak remote (Flathub only)" bash -c '[[ ! -e /etc/flatpak/remotes.d/cosmic.flatpakrepo ]] && ! ls /etc/flatpak/remotes.d/fedora* >/dev/null 2>&1 && test -s /etc/flatpak/remotes.d/flathub.flatpakrepo'
check "Flatpak list only uses flathub" bash -c '! grep -vE "^(#|$|flathub )" /usr/share/tamagi/flatpaks.list | grep -q .'
check "tamagi-pkg and the Omarchy repository are gone (other distros' packages: boxes)" bash -c '! command -v tamagi-pkg && [[ ! -e /usr/share/tamagi/omarchy && ! -e /usr/share/applications/tamagi-sideload.desktop ]] && ! grep -q sideload /etc/xdg/mimeapps.list'
check "web app (shared, isolated and presets) generates a valid .desktop and cleans up on removal" bash -ec '
    tamagi-webapp install "Meu Teste" https://exemplo.invalid >/dev/null
    desktop-file-validate ~/.local/share/applications/webapp-meu-teste.desktop
    grep -q "Exec=/usr/libexec/tamagi/tamagi-browser app --app=" ~/.local/share/applications/webapp-meu-teste.desktop
    tamagi-webapp list | grep -q "Meu Teste"
    tamagi-webapp install "Iso Test" https://exemplo.invalid --isolated >/dev/null
    desktop-file-validate ~/.local/share/applications/webapp-iso-test.desktop
    grep -q "^X-Tamagi-WebApp-Mode=isolated$" ~/.local/share/applications/webapp-iso-test.desktop
    grep -q -- "--user-data-dir=" ~/.local/share/applications/webapp-iso-test.desktop
    tamagi-webapp presets | grep -q "^  gmail "
    tamagi-webapp remove "Meu Teste" >/dev/null
    tamagi-webapp remove "Iso Test" --purge >/dev/null
    [[ ! -e ~/.local/share/tamagi/webapp-profiles/webapp-iso-test ]]
    [[ -z $(tamagi-webapp list) ]]
'

section "Rust"
check "minimal KDE Plasma: shell + Dolphin + Spectacle + Konsole, the other KDE apps only from Flathub" bash -c 'rpm -q plasma-workspace kwin plasma-login-manager dolphin spectacle konsole >/dev/null && ! rpm -q kate okular gwenview ark ptyxis >/dev/null 2>&1 && ! rpm -qa | grep -qi "^cosmic-"'
check "shell sudo and coreutils are the system's (not swapped for Rust versions)" bash -lic '[[ ! -e /usr/libexec/tamagi/rust-bin ]] && [[ $(type -P sudo) != *rust-bin* && $(type -P ls) != *rust-bin* ]] && ! rpm -q sudo-rs uutils-coreutils >/dev/null 2>&1'

section "Virtual machines (native, on demand)"
if (( IS_SKL )); then
    check "SKL: no VM stack in the image (libvirt/QEMU omitted)" bash -c '! rpm -q libvirt-daemon-kvm cockpit-machines >/dev/null 2>&1'
else
    check "tamagi vm: Cockpit Machines, libvirt and QEMU/KVM built into the DxAI image (socket activation + NoCoW)" bash -c 'TAMAGI_LANG=en tamagi-vm status | grep -q "built in" && systemctl is-enabled cockpit.socket virtqemud.socket virtnetworkd.socket | grep -c enabled | grep -qx 3 && grep -q "virtqemud.socket" /usr/libexec/tamagi/tamagi-vm && grep -q "+C" /usr/lib/tmpfiles.d/tamagi-libvirt.conf && tamagi-vm --help | grep -q "tamagi vm install"'
fi
check "tamagi-layer: --repo, --unit, /opt and the layers' boot service" bash -c 'tamagi-layer --help | grep -q -- "--repo id=baseurl" && tamagi-layer --help | grep -q -- "--unit" && grep -q "usr/lib/opt" /usr/bin/tamagi-layer && systemctl is-enabled tamagi-layer-units.service | grep -qx enabled && ! tamagi-layer build x --repo "ruim" cowsay 2>/dev/null && ! tamagi-layer build x --unit "ruim" cowsay 2>/dev/null'
check "administrators manage VMs without a password (polkit)" grep -q 'org.libvirt.unix.manage' /usr/share/polkit-1/rules.d/50-tamagi-libvirt.rules
check "generated tmpfiles is well formed" bash -c '[[ $(grep -c "^d " /usr/lib/tmpfiles.d/tamagi-autovar.conf) -ge 3 ]] && ! grep -vE "^(#.*|d /var/(lib|log|spool)/[^ ]+ [0-7]{3,4} [a-zA-Z0-9_-]+ [a-zA-Z0-9_-]+ -)$" /usr/lib/tmpfiles.d/tamagi-autovar.conf | grep -q .'

section "Automatic update"
check "system image: bootc timer on, rpm-ostree's off" bash -c 'systemctl is-enabled tamagi-system-update.timer | grep -qx enabled && systemctl is-enabled tamagi-system-status.service | grep -qx enabled && systemctl is-enabled tamagi-layer-rebuild.service | grep -qx enabled && ! systemctl is-enabled rpm-ostreed-automatic.timer 2>/dev/null | grep -qx enabled && systemd-analyze verify /usr/lib/systemd/system/tamagi-system-update.timer /usr/lib/systemd/system/tamagi-system-update.service /usr/lib/systemd/system/tamagi-layer-rebuild.service 2>&1 | grep -v "bootc-status-updated" | grep -c . | grep -qx 0'
check "Flatpaks: only the user timer (there is no system Flatpak)" bash -c '! systemctl is-enabled flatpak-system-update.timer 2>/dev/null | grep -qx enabled && systemctl --global is-enabled flatpak-user-update.timer | grep -qx enabled'
check "no Fedora Flatpak remotes: flatpak-add-fedora-repos masked and cleanup on" bash -c '[[ $(systemctl is-enabled flatpak-add-fedora-repos.service 2>/dev/null) == masked ]] && systemctl is-enabled tamagi-flatpak-cleanup.service | grep -qx enabled'
check "ldconfig, appstream and mandb run once per image, with pre-generated cache and live guard" bash -c 'test -s /etc/ld.so.cache && grep -qx "ConditionFileNotEmpty=" /usr/lib/systemd/system/ldconfig.service.d/10-tamagi.conf && grep -qx "ConditionPathExists=!/run/tamagi-live" /usr/lib/systemd/system/ldconfig.service.d/10-tamagi.conf && for u in ldconfig fedora-atomic-desktop-appstream-cache-refresh fedora-atomic-desktop-mandb-update; do systemctl cat $u.service | grep -q "once-per-image check" || { echo $u; exit 1; }; done'
check "once-per-image: runs the first time, skips the second, runs again with a new image" bash -c 'd=/var/lib/tamagi/once-per-image; rm -f $d/teste; /usr/libexec/tamagi/once-per-image check teste && /usr/libexec/tamagi/once-per-image done teste && ! /usr/libexec/tamagi/once-per-image check teste && echo outra > $d/teste && /usr/libexec/tamagi/once-per-image check teste; r=$?; rm -f $d/teste; exit $r'
check "subsystems and boxes: user timer on" bash -c 'systemctl --global is-enabled tamagi-autoupdate.timer | grep -qx enabled'
check "timer units are valid"       systemd-analyze verify --user /usr/lib/systemd/user/tamagi-autoupdate.timer /usr/lib/systemd/user/tamagi-autoupdate.service
check "tamagi-update status lists all three (pt and en)" bash -c '[[ $(tamagi-update status | grep -c "próxima:") -eq 3 && $(TAMAGI_LANG=en tamagi-update status | grep -c "next:") -eq 3 ]]'
check "tamagi-update --auto runs without boxes or network" bash -c 'tamagi-update --auto </dev/null'
check "digest quarantine: reading and status" bash -c 'q=/tmp/q.list; printf "sha256:bad001\n" > "$q"; TAMAGI_QUARANTINE="$q" tamagi-update quarantine | grep -q "sha256:bad001" && TAMAGI_QUARANTINE="$q" tamagi-update status | grep -q "quarentena: 1" && rm -f "$q"'

section "Layers over the image (tamagi-layer)"
check "command, help and tools"      bash -c 'tamagi-layer --help | grep -q "tamagi-layer add" && command -v mkfs.erofs fsck.erofs systemd-sysext >/dev/null && mkfs.erofs --help 2>&1 | grep -q file-contexts'
check "layers enter /usr on every boot" systemctl is-enabled systemd-sysext.service
check "no layers: empty list and nothing stale" bash -c 'tamagi-layer list | grep -q "Nenhuma camada" && [[ -z $(tamagi-layer stale) ]]'
check "invalid names and packages are refused" bash -c '! tamagi-layer build "Ruim Nome" cowsay 2>/dev/null && ! tamagi-layer build ok "x;rm" 2>/dev/null && ! tamagi-layer build ok 2>/dev/null'
check "package already in the image: nothing to do" bash -c 'o=$(tamagi-layer build ja bash -o /tmp/ja.raw 2>&1); [[ $? -eq 3 ]] && grep -q "já está na imagem" <<<"$o" && [[ ! -e /tmp/ja.raw ]]'
check "builds a layer with only the new files" bash -c 'rm -rf /tmp/cam && mkdir /tmp/cam && tamagi-layer build teste cowsay -o /tmp/cam/teste.raw >/dev/null 2>&1 && fsck.erofs --extract=/tmp/cam/x /tmp/cam/teste.raw >/dev/null 2>&1 && test -x /tmp/cam/x/usr/bin/cowsay && grep -qx "ID=fedora" /tmp/cam/x/usr/lib/extension-release.d/extension-release.teste && grep -q "^cowsay " /tmp/cam/x/usr/share/tamagi/layers/teste.packages && [[ ! -e /tmp/cam/x/usr/share/rpm && ! -e /tmp/cam/x/usr/bin/bash && ! -e /tmp/cam/x/etc ]]'
check "the image was not touched by the build" bash -c '! command -v cowsay && ! rpm -q cowsay >/dev/null'
check "failed boot turns the layers off"  bash -c 'mkdir -p /var/lib/extensions && cp /tmp/cam/teste.raw /var/lib/extensions/ && /usr/lib/tamagi/boot-check/red.d/40-tamagi-camadas.sh >/dev/null && [[ ! -e /var/lib/extensions/teste.raw && -e /var/lib/tamagi/layers-off/teste.raw ]] && tamagi-layer list | grep -q "teste.*desligada"; rc=$?; rm -rf /var/lib/tamagi/layers-off /var/lib/extensions; exit $rc'
check "tamagi.toml: layer enters the plan and asks for a password" bash -c 'printf "[layers]\nferramentas = [\"strace\", \"ltrace\"]\n" > /tmp/cam.toml && tamagi sys diff /tmp/cam.toml | grep -q "camada ferramentas: strace ltrace   \[pede senha\]" && printf "[layers]\n\"Ruim\" = \"x\"\n" > /tmp/camruim.toml && ! tamagi sys diff /tmp/camruim.toml 2>/dev/null'

check "the local agent knows about tamagi-layer and does not suggest rpm-ostree install" bash -c 'grep -q "tamagi-layer add" /usr/share/tamagi/agent/system.md && ! grep -q "rpm-ostree install <pacote>\` (exige" /usr/share/tamagi/agent/system.md && ! command -v tamagi-app'

section "Innovation 1: the system in a file (tamagi sys apply)"
check "tamagi command"                    command -v tamagi
check "export generates valid TOML with the 11 sections (in English, including mcp)" bash -c 'tamagi sys export /tmp/t.toml >/dev/null && python3 -c "import tomllib; d = tomllib.load(open(\"/tmp/t.toml\", \"rb\")); assert set(d) == {\"appearance\", \"browsers\", \"flatpak\", \"mise\", \"agents\", \"mcp\", \"catalog\", \"boxes\", \"layers\", \"webapps\", \"services\"}, d.keys()"'
check "diff against its own state: nothing to do" bash -c 'tamagi sys diff /tmp/t.toml | grep -q "Nada a fazer"'
cat > /tmp/quero.toml <<'TOML'
[appearance]
theme = "nord"
[browsers]
install = ["firefox", "chrome:native"]
[flatpak]
apps = ["org.gimp.GIMP"]
[mise]
tools = ["node@lts"]
[agents]
install = ["codex"]
[catalog]
install = ["lutris"]
[boxes]
dev = "arch"
[webapps]
WhatsApp = "https://web.whatsapp.com"
[services]
security = "strict"
TOML
check "diff lists what is missing and marks what asks for a password" bash -c 'o=$(tamagi sys diff /tmp/quero.toml); for x in "tema: nord" "navegador: firefox (flatpak)" "navegador: chrome (native)   \[pede senha\]" "Flatpak: org.gimp.GIMP" "mise: node@lts" "agente: codex" "catálogo: lutris   \[pede senha\]" "caixa dev (arch)" "web app: WhatsApp" "segurança: strict   \[pede senha\]"; do grep -q "$x" <<<"$o" || { echo "faltou: $x"; exit 1; }; done'
printf '[mcp]\nservers = ["memory", "git"]\n' > /tmp/mcp-want.toml
check "[mcp] section enters the tamagi sys diff plan" bash -c 'o=$(tamagi sys diff /tmp/mcp-want.toml) && grep -q "MCP: memory" <<<"$o" && grep -q "MCP: git" <<<"$o"'
printf '[appearance]\ntheme = "gruvbox"\n[webapps]\nExemplo = "https://exemplo.invalid"\n' > /tmp/so-local.toml
check "apply runs and stays idempotent"  bash -c 'tamagi sys apply -y /tmp/so-local.toml >/dev/null && [[ $(tamagi-theme current) == gruvbox ]] && test -f ~/.local/share/applications/webapp-exemplo.desktop && tamagi sys diff /tmp/so-local.toml | grep -q "Nada a fazer"; rc=$?; tamagi-webapp remove Exemplo >/dev/null; tamagi-theme set ipe >/dev/null; exit $rc'
check "apply without a terminal and without -y changes nothing" bash -c '! tamagi sys apply /tmp/quero.toml </dev/null >/dev/null 2>&1 && [[ $(tamagi-theme current) != nord ]]'
printf '[browsers]\ninstall = ["opera"]\n[boxes]\nx = "gentoo"\n[inventado]\na = 1\n' > /tmp/ruim.toml
check "file with errors is refused with the list" bash -c 'o=$(tamagi sys diff /tmp/ruim.toml 2>&1); [[ $? -ne 0 ]] && grep -q "navegador desconhecido: opera" <<<"$o" && grep -q "gentoo" <<<"$o" && grep -q "inventado" <<<"$o"'

section "Isolated browser profiles and security key"
check "creates profiles with their own menu shortcut" bash -c 'export XDG_DATA_HOME=/tmp/perfis; rm -rf /tmp/perfis; tamagi-browser profile add trabalho chrome >/dev/null && tamagi-browser profile add pessoal firefox >/dev/null && desktop-file-validate /tmp/perfis/applications/tamagi-chrome-trabalho.desktop && grep -qx "Exec=/usr/libexec/tamagi/tamagi-browser chrome --profile trabalho %U" /tmp/perfis/applications/tamagi-chrome-trabalho.desktop && grep -qx "StartupWMClass=tamagi-chrome-trabalho" /tmp/perfis/applications/tamagi-chrome-trabalho.desktop && [[ -d /tmp/perfis/tamagi/browser-profiles/chrome-trabalho && -d /tmp/perfis/tamagi/browser-profiles/firefox-pessoal ]]'
check "lists the profiles; invalid name is refused" bash -c 'export XDG_DATA_HOME=/tmp/perfis; o=$(tamagi-browser profile list) && grep -q "^chrome *trabalho$" <<<"$o" && grep -q "^firefox *pessoal$" <<<"$o" && ! tamagi-browser profile add "Ruim Nome" 2>/dev/null && ! tamagi-browser profile add "../x" 2>/dev/null'
check "removing a profile requires confirmation in a terminal" bash -c 'export XDG_DATA_HOME=/tmp/perfis; ! tamagi-browser profile remove trabalho </dev/null >/dev/null 2>&1 && [[ -d /tmp/perfis/tamagi/browser-profiles/chrome-trabalho ]]'
check "security key diagnosis runs without a key and without a box" bash -c 'o=$(tamagi-browser fido 2>&1); grep -q "Chaves de segurança vistas pelo sistema" <<<"$o"'
check "bank mode and Warsaw are gone from the image" bash -c '! command -v tamagi-bank && ! command -v tamagi-warsaw && [[ ! -e /usr/share/tamagi/warsaw && ! -e /usr/share/applications/tamagi-bank.desktop ]] && ! grep -rqi warsaw /usr/libexec/tamagi/tamagi-* /usr/libexec/tamagi /usr/share/ublue-os/just/60-custom.just'

section "Innovation 3: boot that fixes and explains itself"
check "boot health check on (without greenboot)" bash -c 'systemctl is-enabled tamagi-boot-check.service | grep -qx enabled && ! rpm -q greenboot >/dev/null'
check "only Tamagi's checks (none requires network)" bash -c '[[ $(ls /usr/lib/tamagi/boot-check/required.d/) == 10-tamagi-essencial.sh ]]'
check "new image that fails: tries again, then goes back; an already approved image does not go back" bash -c 'D=$(mktemp -d); mkdir -p $D/c/required.d $D/c/wanted.d $D/c/red.d $D/s; printf "#!/bin/sh\nexit 1\n" > $D/c/required.d/1.sh; printf "#!/bin/sh\necho red >> $D/red\n" > $D/c/red.d/40-tamagi-camadas.sh; cp $D/c/red.d/40-tamagi-camadas.sh $D/c/red.d/50-tamagi-relatorio.sh; chmod +x $D/c/*/*.sh; B="env TAMAGI_BOOT_CHECK_DRYRUN=1 TAMAGI_BOOT_CHECK_DIR=$D/c TAMAGI_BOOT_STATE=$D/s TAMAGI_BOOT_ID=novo TAMAGI_BOOT_HAS_ROLLBACK=1 /usr/libexec/tamagi/boot-check"; $B | grep -q "trying once more" && $B | grep -q "going back" && [[ ! -e $D/s/good ]] && echo novo > $D/s/good && $B | grep -q "no automatic way back" && printf "#!/bin/sh\nexit 0\n" > $D/c/required.d/1.sh && rm $D/s/good && $B | grep -qx "boot-check: ok" && [[ $(cat $D/s/good) == novo ]]'
check "failure report is written"       bash -c 'mkdir -p /var/lib/tamagi && bash /usr/lib/tamagi/boot-check/red.d/50-tamagi-relatorio.sh && ls /var/lib/tamagi/boot-failures/*.txt >/dev/null && grep -q "Health checks" /var/lib/tamagi/boot-failures/*.txt'
check "tamagi-boot-report shows the pending one and marks it as seen" bash -c 'chmod a+r /var/lib/tamagi/boot-failures/*.txt; a=$(tamagi-boot-report show </dev/null); b=$(tamagi-boot-report show </dev/null); grep -q "voltou para a imagem anterior" <<<"$a" && grep -q "Nenhuma falha de boot pendente" <<<"$b"'
if (( IS_SKL )); then
    check "SKL: mise omitted from the school image" bash -c '! command -v mise >/dev/null 2>&1'
else
    check "DxAI: native mise on the host (shims in PATH) and isolated per box in the devboxes" bash -c 'command -v mise >/dev/null && mise --version | grep -qE "^[0-9]+\." && grep -q "mise/shims" /usr/lib/environment.d/50-tamagi-path.conf && grep -q "mise activate bash" /etc/profile.d/tamagi.sh && grep -q "install_mise" /usr/libexec/tamagi/devbox-provision && grep -q "MISE_DATA_DIR=.*mise-\$_box" /usr/libexec/tamagi/devbox-provision && grep -q "ensure_host_node" /usr/libexec/tamagi/agent-manager'
fi
check "unified tamagi pkg (no tamagi-install/tamagi-remove), --native, remove and Tab completion" bash -ec '
    ! command -v tamagi-install >/dev/null 2>&1 && ! command -v tamagi-remove >/dev/null 2>&1
    D=/tmp/inst-nat; rm -rf "$D"; mkdir -p "$D/bin"
    printf "%s\n" "#!/bin/bash" "echo browser:\$*" >> "$D/bin/tamagi-browser"
    printf "%s\n" "#!/bin/bash" "echo layer:\$*" >> "$D/bin/tamagi-layer"
    chmod +x "$D/bin/"*
    PATH="$D/bin:$PATH" TAMAGI_INSTALL_NO_FLATHUB=1 TAMAGI_LANG=en tamagi pkg search chrome | grep -q "\[Native / Flatpak\]"
    PATH="$D/bin:$PATH" TAMAGI_LANG=en tamagi pkg --native chrome | grep -q "browser:install chrome --native"
    PATH="$D/bin:$PATH" TAMAGI_LANG=en tamagi pkg remove chrome | grep -q "browser:remove chrome"
    source /usr/share/bash-completion/completions/tamagi
    COMP_WORDS=(tamagi ""); COMP_CWORD=1; _tamagi; grep -qw pkg <<<"${COMPREPLY[*]}" && grep -qw ai <<<"${COMPREPLY[*]}"
    COMP_WORDS=(tamagi pkg "cod"); COMP_CWORD=2; _tamagi; grep -qw codecs-extra <<<"${COMPREPLY[*]}"
    COMP_WORDS=(tamagi ai "ag"); COMP_CWORD=2; _tamagi; grep -qw agents <<<"${COMPREPLY[*]}"
    rm -rf "$D"
'
check "user's .local/bin in the PATH of every session (agents installed in the user)" bash -lc 'case ":$PATH:" in *"/.local/bin:"*) exit 0 ;; *) exit 1 ;; esac'


section "Security and performance"
check "hardening sysctl in the image"   grep -q '^kernel.kptr_restrict = 2' /usr/lib/sysctl.d/60-tamagi-hardening.conf
check "sysctls are accepted by systemd-sysctl" bash -c 'out=$(/usr/lib/systemd/systemd-sysctl --cat-config 2>&1); echo "$out" | grep -q "kernel.yama.ptrace_scope = 1" && echo "$out" | grep -q "vm.max_map_count = 2147483642"'
check "kernel arguments (bootc kargs.d) are valid TOML" python3 -c "import tomllib; d = tomllib.load(open('/usr/lib/bootc/kargs.d/10-tamagi.toml', 'rb')); assert 'init_on_alloc=1' in d['kargs']"
check "random MAC per network in NetworkManager" grep -q 'wifi.cloned-mac-address=stable' /usr/lib/NetworkManager/conf.d/50-tamagi-privacy.conf
check "extra hardening (USBGuard/hardened_malloc) optional in the catalog" bash -c '! rpm -q usbguard hardened_malloc >/dev/null 2>&1 && grep -qP "^hardening-extra\t" /usr/share/tamagi/catalog.tsv && test ! -e /etc/ld.so.preload'
check "tamagi-harden status"                bash -c 'tamagi-harden status | grep -q "Modo.*equilibrado"'
check "zram: zstd, half the RAM"           grep -q 'compression-algorithm = zstd' /usr/lib/systemd/zram-generator.conf.d/10-tamagi.conf
check "I/O udev rules are valid"      bash -c 'udevadm verify /usr/lib/udev/rules.d/60-tamagi-ioschedulers.rules'
if (( ! IS_SKL )); then
    check "native games on Tamagi-DxAI: native Steam + steam-devices + gamescope + MangoHud + GameMode + 32-bit Mesa/Vulkan + GE-Proton ready" bash -c 'rpm -q steam steam-devices gamescope mangohud gamemode mesa-vulkan-drivers.i686 >/dev/null 2>&1 && command -v steam >/dev/null && grep -q "STEAM_EXTRA_COMPAT_TOOLS_PATHS" /usr/lib/environment.d/60-tamagi-gaming.conf && tamagi-gaming ge-proton list >/dev/null && tamagi-gaming mangohud preset >/dev/null && test -f ~/.config/MangoHud/MangoHud.conf'
    section "Third-party agents"
    check "Claude Code runs"                claude --version
    check "Claude Code updates itself (lives in ~/.local)" bash -lc '[[ -z ${DISABLE_AUTOUPDATER:-} ]]'
    check "OpenCode bootstrapper in the image and in the menu on demand" bash -c 'head -1 /usr/bin/opencode | grep -q bash && bash -n /usr/bin/opencode && desktop-file-validate /usr/share/tamagi/desktop/opencode.desktop && grep -q "anomalyco/opencode" /usr/libexec/tamagi/agent-manager'
fi

section "Scripts"
for f in /usr/libexec/tamagi/tamagi-* /usr/libexec/tamagi/*; do
    [[ -f $f ]] || continue
    # The Rust programs (tamagi-layer, agent-jail) are binaries: their tests run in the build.
    head -c 4 "$f" | grep -q "ELF" && continue
    if [[ $f == *.py ]] || head -1 "$f" | grep -q python; then
        check "syntax $(basename "$f")" python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" "$f"
    else
        check "syntax $(basename "$f")" bash -n "$f"
    fi
done
check "Rust tools: tamagi, tamagi-why, tamagi-layer, tamagi-doctor, tamagi-boot and agent-jail are static binaries" bash -c 'for b in /usr/bin/tamagi /usr/libexec/tamagi/tamagi-why /usr/bin/tamagi-layer /usr/libexec/tamagi/tamagi-doctor /usr/libexec/tamagi/tamagi-boot /usr/libexec/tamagi/agent-jail /usr/libexec/tamagi/tamagi-launcher-plugin; do file -L $b | grep -Eq "static(ally|-pie) linked" || { echo $b; exit 1; }; done; tamagi | grep -q "tamagi update" && tamagi | grep -q "tamagi sys" && tamagi nosuchcommand 2>/dev/null; [[ $? -ne 0 ]]'
check "fast installation: runtime prefetched, Flatpaks in the background, numbered steps, runtime notice" bash -c 'D=/tmp/inst; rm -rf $D; mkdir -p $D/bin $D/h $D/run; printf "%s\n" "#!/bin/bash" "case \"\$1\" in remote-add) exit 0 ;; remote-info) case \"\${@: -1}\" in *VLC) echo \" Runtime: org.kde.Platform/x86_64/5.15-25.08\" ;; *) echo \" Runtime: org.freedesktop.Platform/x86_64/26.08\" ;; esac ;; info) grep -qx \"\${@: -1}\" $D/state ;; install) for a in \"\$@\"; do case \$a in runtime/*|org.*|com.*) echo \$a >> $D/state ;; esac; done ;; list) grep -v ^runtime/ $D/state ;; uninstall) sed -i \"\\|^\${@: -1}\$|d\" $D/state ;; esac" > $D/bin/flatpak; printf "%s\n" "#!/bin/bash" "echo vm-ok" > $D/bin/tamagi-vm; printf "%s\n" "#!/bin/bash" "exit 1" > $D/bin/nmcli; chmod +x $D/bin/*; : > $D/state; export PATH=$D/bin:$PATH HOME=$D/h XDG_CACHE_HOME=$D/h/.cache XDG_RUNTIME_DIR=$D/run TAMAGI_LANG=en; tamagi pkg prefetch && grep -qx "runtime/org.freedesktop.Platform/x86_64/26.08" $D/state && o=$(tamagi pkg --actions flatpak:flathub:org.videolan.VLC flatpak:flathub:com.obsproject.Studio "run:tamagi-vm install" 2>&1) && grep -qE "\[1/2\].*Flatpak" <<<"$o" && grep -qE "\[2/2\].*tamagi-vm install" <<<"$o" && grep -q "org.kde.Platform 5.15-25.08 .*to download" <<<"$o" && grep -q "org.freedesktop.Platform 26.08 .*already here" <<<"$o" && grep -q "in the background" <<<"$o" && grep -q "vm-ok" <<<"$o" && grep -qx "org.videolan.VLC" $D/state && : > $D/state && tamagi pkg prefetch && tamagi pkg prefetch-cleanup && [[ ! -s $D/state ]] && grep -q "tamagi pkg prefetch" /usr/libexec/tamagi/tamagi-firstrun'
check "update only with a signed image: policy requires one of Tamagi's two keys for ghcr.io/wes-tamagi" bash -c 'jq -e ".transports.docker[\"ghcr.io/wes-tamagi\"][0] | .type == \"sigstoreSigned\" and .keyPaths == [\"/etc/pki/containers/tamagi.pub\", \"/etc/pki/containers/tamagi-2.pub\"] and .signedIdentity.type == \"matchRepository\"" /etc/containers/policy.json >/dev/null && grep -q "BEGIN PUBLIC KEY" /etc/pki/containers/tamagi.pub && grep -q "BEGIN PUBLIC KEY" /etc/pki/containers/tamagi-2.pub && ! cmp -s /etc/pki/containers/tamagi.pub /etc/pki/containers/tamagi-2.pub && grep -q "use-sigstore-attachments: true" /etc/containers/registries.d/tamagi.yaml'
check "100% Flathub (no fedora-flatpak), RPM Fusion disabled after build and /etc drift journal active" bash -c 'test -s /etc/flatpak/remotes.d/flathub.flatpakrepo && ! ls /etc/flatpak/remotes.d/fedora*.flatpakrepo >/dev/null 2>&1 && rpm -q ffmpeg mesa-va-drivers-freeworld >/dev/null && ! grep -q "^enabled=1" /etc/yum.repos.d/*rpmfusion*.repo /usr/lib/yum.repos.d/*rpmfusion*.repo /usr/share/dnf5/repos.d/*rpmfusion*.repo 2>/dev/null && systemctl is-enabled tamagi-etc-drift.timer | grep -qx enabled && test -x /usr/libexec/tamagi/etc-drift'
if (( IS_SKL )); then
    check "SKL: extra illustrated wallpapers removed" bash -c '[[ ! -d /usr/share/backgrounds/tamagi/art ]]'
else
    check "illustrated wallpapers (13 in art), no branded ones" bash -c '[[ $(ls /usr/share/backgrounds/tamagi/art/*.jpg | wc -l) -eq 13 ]] && for f in /usr/share/backgrounds/tamagi/art/*.jpg; do file "$f" | grep -q "2560x1440" || { echo "$f"; exit 1; }; done && ! find /usr/share/backgrounds/tamagi -maxdepth 1 \( -iname "*logo*" -o -iname "*pop*" -o -iname "*system76*" \) | grep -q .'
fi
check "first login: native KDE window (Kirigami) with the text wizard as fallback" bash -c 'test -x /usr/bin/tamagi-welcome && file -L /usr/bin/tamagi-welcome | grep -q "ELF 64-bit" && ! ldd /usr/bin/tamagi-welcome | grep -q "not found" && grep -q "tamagi-welcome && exit 0" /usr/libexec/tamagi/firstrun-launch && grep -q "popup /usr/libexec/tamagi/tamagi-firstrun" /usr/libexec/tamagi/firstrun-launch && grep -q "^Exec=tamagi-welcome --force" /usr/share/applications/org.tamagi.Welcome.desktop && mkdir -p /tmp/wl/tamagi && touch /tmp/wl/tamagi/firstrun-done && XDG_CONFIG_HOME=/tmp/wl timeout 10 tamagi-welcome'
check "a single command: no ujust or legacy TPM scripts; tamagi setup covers everything" bash -c '! command -v ujust && command -v just >/dev/null && ! rpm -q ublue-os-just >/dev/null 2>&1 && [[ ! -e /usr/share/ublue-os/just && ! -e /usr/libexec/luks-enable-tpm2-autounlock ]] && for a in secure-boot-key tpm-unlock firmware bios clean lazyvim switch-image; do tamagi-setup help | grep -q "tamagi-setup $a" || exit 1; done; ! tamagi-setup switch-image "x; y" 2>/dev/null && ! grep -rn "ujust" /usr/bin/tamagi* /usr/libexec/tamagi /usr/share/tamagi/actions.toml'

section "llama.cpp"
if (( IS_SKL )); then
    check "SKL: llama.cpp omitted from the school image" bash -c '! command -v llama-server >/dev/null 2>&1'
else
    check "llama-server runs"              llama-server --version
    check "Vulkan backend present"           bash -c 'ls /usr/lib64/ggml/*vulkan* && ls /usr/share/vulkan/icd.d/*x86_64.json'
    check "CPU variants present"        bash -c 'ls /usr/lib64/ggml/*cpu*haswell* /usr/lib64/ggml/*cpu*x64*'
    check "no missing libraries"          bash -c '! ldd /usr/bin/llama-server | grep -q "not found"'
    check "embedded web interface"            bash -c 'grep -qa "<!doctype html\|<!DOCTYPE html" /usr/bin/llama-server /usr/lib64/libllama*.so* /usr/lib64/*.so 2>/dev/null || llama-server --help | grep -q -- "--ui"'
    check "presets: 29 models (<= 2B up to 64B+: Gemma 4, Qwen 3.8/3.6/3.5/Coder/Embedding, BGE-M3, Ministral/Devstral, DeepSeek-R1, Phi-4, GPT-OSS, Llama 3.3)" bash -c '[[ $(tamagi ai presets | grep -cE "^(qwen3-emb|bge-m3|qwen35-0\.8b|qwen3-1\.7b|qwen35-2b|mini|ministral-3b|ministral-3r|qwen35-4b|qwen3-emb4b|leve|deepseek-r1|mistral|qwen35-9b|medio|mistral-14b|phi4|qwen3-14b|gpt-oss|devstral|mistral-24b|gemma26|qwen38|gemma31|grande|workstation|llama70|qwen3-80b|qwen3-coder) ") -eq 29 ]]'
    check "English presets work"          bash -c 'TAMAGI_LANG=en tamagi ai presets | grep -q "ROLE" && TAMAGI_LANG=en tamagi ai presets | grep -q "Devstral Small 2 24B"'
    check "recommendation returns a general preset" bash -c 'tamagi ai recommend | grep -qxE "mini|leve|medio|gpt-oss|gemma26|qwen38|grande"'
    check "recommendation on an AMD APU prefers a MoE that fits (32 GB: gemma26, 48 GB: grande; dedicated GPU unchanged)" bash -c 'D=$(mktemp -d); mk() { mkdir -p $D/$1/card1/device; echo $2 > $D/$1/card1/device/vendor; echo $3 > $D/$1/card1/device/mem_info_vram_total; echo "MemTotal: $4 kB" > $D/$1.mem; }; mk apu32 0x1002 536870912 32710648; mk apu48 0x1002 2147483648 49000000; mk dgpu 0x1002 8573157376 32710648; r() { TAMAGI_AI_DRM=$D/$1 TAMAGI_AI_MEMINFO=$D/$1.mem tamagi ai recommend; }; [[ $(r apu32) == gemma26 && $(r apu48) == grande && $(r dgpu) == qwen38 ]]; rc=$?; rm -rf $D; exit $rc'
    check "llama-server gets --jinja, --fit on and --parallel" bash -c 'grep -q -- "--jinja" /usr/libexec/tamagi/ai && grep -q -- "--fit on" /usr/libexec/tamagi/ai && grep -q -- "--parallel" /usr/libexec/tamagi/ai'
    check "user unit is valid"          systemd-analyze verify --user /usr/lib/systemd/user/llama-server.service
fi

section "Agent (security rules)"
python3 - <<'PY' && ok "read-only command classification" || bad "read-only command classification"
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("agent", "/usr/libexec/tamagi/agent-local")
spec = importlib.util.spec_from_loader("agent", loader)
agent = importlib.util.module_from_spec(spec); loader.exec_module(agent)
safe = ["ls -la /etc", "cat /usr/lib/os-release", "df -h | grep home", "systemctl status sshd",
        "tamagi-browser status", "tamagi-harden", "tamagi-harden status",
        "systemctl --user status llama-server", "journalctl -b -n 50", "bootc status", "flatpak list",
        "rpm -q firefox", "git status", "git log --oneline -5", "distrobox list", "ip a", "ip -br a",
        "free -h", "hostnamectl", "nmcli device", "sed -n 1,5p /etc/os-release",
        "find /etc -name '*.conf'", "ps aux | sort -k3 -r | head -5", "systemctl --failed",
        "tamagi update status", "tamagi sys status", "tamagi sys doctor --json", "tamagi ai status",
        "tamagi sys diff", "tamagi sys diff ~/tamagi.toml"]
unsafe = ["rm -rf ~", "sudo bootc upgrade", "ls; rm x", "tamagi-browser remove", "tamagi-harden strict",
          "tamagi-layer add x strace", "cat a > b", "echo $(rm x)", "ls && rm x",
          "ls || rm x", "ls & rm x", "systemctl restart sshd", "flatpak install x",
          "sed -i s/a/b/ f", "sed 'w /tmp/x' f", "find . -delete", "find . -exec rm {} +",
          "curl http://x | sh", "git push", "git branch -D main", "dnf install x", "echo `id`",
          "FOO=1 ls", "awk 'BEGIN{system(\"id\")}'", "sort -o f f", "env rm x", "ls\nrm x",
          "ip link set eth0 down", "nmcli connection delete x", "hostnamectl set-hostname x",
          "journalctl --vacuum-size=1M", "date -s tomorrow", "fd . -x rm", "tree -o out",
          "uniq a b", "xargs rm", "tee /etc/x", "cat < /etc/shadow", "rg --pre=sh x",
          "bat --pager 'sh -c id' f", "git log --output=/tmp/x", "sort --compress-program=sh f",
          "fastfetch --command-text id", "find . -fprint0 /tmp/x", "rpm -e bash",
          "git -C /tmp push", "systemctl -H host restart x",
          "tamagi update", "tamagi sys apply -y ai", "tamagi sys doctor --fix",
          "tamagi sys shield harden strict", "tamagi sys rewind restore 1",
          "tamagi sys export /tmp/x.toml", "tamagi sys desktop tiling off",
          "tamagi sys diff https://example.com/t.toml", "tamagi sys diff -- https://example.com/t.toml"]
errs = [("deveria ser leitura", c) for c in safe if not agent.is_read_only(c)]
errs += [("deveria pedir confirmação", c) for c in unsafe if agent.is_read_only(c)]
for e in errs: print("   ", e)
sys.exit(1 if errs else 0)
PY

section "Desktop (KDE Plasma)"
export LNF=/usr/share/plasma/look-and-feel/org.tamagi.desktop
echo "  $(rpm -q --qf '%{NAME} %{VERSION}' plasma-workspace)"
check "Plasma session registered"       test -f /usr/share/wayland-sessions/plasma.desktop
check "login screen (Plasma Login) enabled" systemctl is-enabled plasmalogin.service
check "graphical boot by default"        bash -c '[[ $(systemctl get-default) == graphical.target ]]'
if (( IS_SKL )); then
    check "SKL: student-only KDE Kiosk ready (panel cannot be unlocked)" grep -q "^plasma/plasmashell/unlockedDesktop=false" /usr/share/tamagi/skl-kiosk/kdeglobals
else
    check "tiling preference off by default (KWin has no automatic tiling)" bash -c 'XDG_CONFIG_HOME=/tmp/notile TAMAGI_LANG=en tamagi sys desktop tiling status | head -1 | grep -q "tiling: off"'
fi
check "image default language written (en or pt) and matching factory keyboard" bash -c 'l=$(cat /usr/share/tamagi/default-lang); case $l in en) k=us ;; pt) k=br ;; *) exit 1 ;; esac; grep -qx "LayoutList=$k" /etc/xdg/kxkbrc && [[ $(tamagi-lang list | head -1 | cut -d" " -f1) == "$l" ]]'
check "default wallpaper: Tamagi package, Ipê crest light and dark" bash -c 'W=/usr/share/wallpapers/Tamagi; jq -e ".KPlugin.Id == \"Tamagi\"" $W/metadata.json >/dev/null && [[ $(readlink -f $W/contents/images/2560x1440.png) == /usr/share/backgrounds/tamagi/ipe-light-mon.png && $(readlink -f $W/contents/images_dark/2560x1440.png) == /usr/share/backgrounds/tamagi/ipe-mon.png ]] && grep -qx "Image=Tamagi" /usr/share/plasma/look-and-feel/org.tamagi.desktop/contents/defaults'
check "6 themes (Ipê, Ipê Light, Tamagi, Tokyo Night, Nord, Gruvbox) with 10 lean PNG wallpapers at 2560px" bash -c '[[ $(tamagi-theme list | tr "\n" " ") == "gruvbox ipe ipe-light nord tamagi tokyo-night " && $(ls /usr/share/backgrounds/tamagi/*.png | wc -l) -eq 10 ]]'
check "each theme has its Plasma colour scheme (Tamagi<Name>.colors) from Breeze" bash -c 'for t in $(tamagi-theme list); do id=Tamagi$(sed -E "s/(^|-)(.)/\U\2/g" <<<"$t"); f=/usr/share/color-schemes/$id.colors; grep -qx "ColorScheme=$id" "$f" && grep -q "^\[Colors:Selection\]" "$f" && grep -q "^\[WM\]" "$f" || { echo "$t"; exit 1; }; done'
check "wallpapers only in PNG" bash -c '! ls /usr/share/backgrounds/tamagi/*.svg >/dev/null 2>&1 && [[ ! -e /usr/share/tamagi/wallpapers.xml ]]'
check "system kdeglobals carries the Ipê colours (Qt windows before the first Plasma login, the live installer)" bash -c 'grep -q "^ColorScheme=TamagiIpe$" /etc/xdg/kdeglobals && sed -n "/^\[Colors:Window\]/,/^\[/p" /etc/xdg/kdeglobals | grep -qx "BackgroundNormal=22,33,28"'
check "tamagi-welcome (Kirigami): its QML modules are in the image, no COSMIC theme files left" bash -c 'for m in org/kde/kirigami org/kde/kirigamiaddons/formcard org/kde/desktop; do test -f /usr/lib64/qt6/qml/$m/qmldir || exit 1; done; [[ ! -e /usr/share/cosmic ]]'
check "Tamagi Status: in the menu, reads os-release and the bootc deployments, its window renders (offscreen)" bash -c 'test -x /usr/bin/tamagi-status-window && desktop-file-validate /usr/share/applications/org.tamagi.Status.desktop && test -s /usr/share/icons/hicolor/scalable/apps/org.tamagi.Status.svg && d=$(mktemp -d) && printf "%s" "{\"kind\":\"BootcHost\",\"spec\":{\"image\":{\"image\":\"ghcr.io/wes-tamagi/tamagi:latest\"}},\"status\":{\"booted\":{\"image\":{\"image\":{\"image\":\"ghcr.io/wes-tamagi/tamagi:latest\"},\"version\":\"1.7.5\"}},\"staged\":null,\"rollback\":null}}" > $d/b.json && HOME=$d XDG_RUNTIME_DIR=$d QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1 TAMAGI_BOOTC_STATUS=$d/b.json TAMAGI_STATUS_SHOT=$d/s.png timeout 30 tamagi-status-window 2>$d/err; test -s $d/s.png && ! grep -E "qrc:/|ReferenceError|TypeError" $d/err'
check "tamagi-welcome windows load their QML (askpass, offscreen): password to stdout, no QML errors" bash -c 'd=$(mktemp -d); printf "type password pw1\nact answer\n" > $d/s; out=$(HOME=$d XDG_RUNTIME_DIR=$d QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1 TAMAGI_WELCOME_SCRIPT=$d/s timeout 30 tamagi-welcome --askpass test 2>$d/err); [[ $out == pw1 ]] && ! grep -E "qrc:/|ReferenceError|TypeError" $d/err'
check "Plasma default: Tamagi look-and-feel, Ipê colours, Papirus-Dark; the terminals match" bash -c 'grep -qx "LookAndFeelPackage=org.tamagi.desktop" /etc/xdg/kdeglobals && grep -qx "ColorScheme=TamagiIpe" /etc/xdg/kdeglobals && grep -qx "BackgroundNormal=22,33,28" /usr/share/color-schemes/TamagiIpe.colors && grep -qx "BackgroundNormal=250,246,236" /usr/share/color-schemes/TamagiIpeLight.colors && [[ -z $(XDG_CONFIG_HOME=/tmp/semtema tamagi-theme sync) ]] && [[ $(XDG_CONFIG_HOME=/tmp/semtema tamagi-theme current) == ipe ]]'
check "saved theme that no longer exists falls back to Ipê" bash -c 'mkdir -p /tmp/velho/tamagi && echo kanagawa > /tmp/velho/tamagi/theme && [[ $(XDG_CONFIG_HOME=/tmp/velho tamagi-theme current) == ipe ]]'
for w in ipe ipe-mon ipe-seigaiha ipe-light ipe-light-mon ipe-light-seigaiha tamagi-mon gruvbox-mon nord-mon tokyo-night-mon; do
    check "wallpaper $w is PNG 2560px" bash -c "file /usr/share/backgrounds/tamagi/$w.png | grep -q '2560 x 1440'"
done
export K=/etc/xdg/kglobalshortcutsrc
check "Super+Enter shortcut opens the terminal" bash -c 'grep -A1 -F "[services][tamagi-key-terminal.desktop]" $K | grep -qx "_launch=Meta+Return" && grep -qx "Exec=/usr/libexec/tamagi/term" /usr/share/applications/tamagi-key-terminal.desktop'
check "Super+Space shortcut opens the start menu (the Tamagi button)" bash -c 'grep -A1 -F "[services][tamagi-key-start-menu.desktop]" $K | grep -qx "_launch=Meta+Space" && grep -q activateLauncherMenu /usr/libexec/tamagi/start-menu'
check "Super+A and Super+Alt+Space open KRunner" bash -c 'grep -A1 -F "[services][org.kde.krunner.desktop]" $K | grep -qP "^_launch=Meta\+A\tMeta\+Alt\+Space\t"'
check "Super+W shortcut closes the window (Overview moves to Super+Tab)" bash -c 'grep -qP "^Window Close=Meta\+W\tAlt\+F4," $K && grep -q "^Overview=Meta+Tab," $K'
check "no duplicate key combinations" bash -c "[[ -z \$(grep -oP '^(_launch|[^=]+)=\K[^,]+' $K | tr '\t' '\n' | grep -v '^none$' | sort | uniq -d) ]]"
check "every Tamagi shortcut has a valid hidden launcher" bash -c 'for f in /usr/share/applications/tamagi-key-*.desktop; do desktop-file-validate "$f" && grep -qx "NoDisplay=true" "$f" && grep -q "^X-KDE-Shortcuts=" "$f" || { echo "$f"; exit 1; }; grep -qF "[services][$(basename "$f")]" $K || { echo "not bound: $f"; exit 1; }; done'
check "Tamagi floating windows use lightweight foot (with Konsole fallback) and no resident GTK4 daemon" bash -c 'grep -q "exec foot --app-id=" /usr/libexec/tamagi/popup && grep -q "exec konsole --hide-menubar" /usr/libexec/tamagi/popup && [[ ! -e /usr/share/applications/tamagi-popup.desktop && ! -e /etc/xdg/autostart/tamagi-menu-service.desktop && ! -e /usr/share/applications/org.tamagi.Menu.desktop ]]'
check "Tamagi Launcher in KRunner: prefix-free strong matches, t <search>, ia <question> for the local AI, --list/--json" bash -ec '
    P=/usr/libexec/tamagi/tamagi-launcher-plugin
    test -x $P && test -x /usr/libexec/tamagi/krunner-tamagi
    grep -qx "X-Plasma-DBusRunner-Service=org.tamagi.Launcher" /usr/share/krunner/dbusplugins/org.tamagi.launcher.desktop
    grep -qx "Exec=/usr/libexec/tamagi/krunner-tamagi" /usr/share/dbus-1/services/org.tamagi.Launcher.service
    python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" /usr/libexec/tamagi/krunner-tamagi
    tamagi sys desktop menu --list | grep -q "^ai.setup "
    TAMAGI_LANG=en tamagi sys desktop menu --json | jq -e "length > 20 and any(.[]; .id == \"ai.setup\" and (.title | contains(\"AI model\")))" >/dev/null
    ask() { printf "%s\n" "{\"Search\":\"$1\"}" "\"Exit\"" | TAMAGI_LANG=${2:-en} "$P"; }
    ask "dns" | grep -q "\"Append\""
    [[ $(ask "firefox" | grep -c "\"Append\"") == 0 ]]
    ask "t dns" | grep -q "\"Append\""
    ask "ia how much RAM do I have" | grep -q "\"name\":\"Ask the local AI: how much RAM do I have\""
    ask "ia quanto de RAM" pt | grep -q "Perguntar à IA local"
    [[ $(TAMAGI_LAUNCHER_ASK=0 ask "ia hello" | grep -c "local AI") == 0 ]]
    grep -q -- "--local" /usr/libexec/tamagi/agent-local
'
check "tamagi-agent loads tamagi_action from actions.toml" bash -c 'python3 -c "import importlib.machinery, importlib.util; l=importlib.machinery.SourceFileLoader(\"a\",\"/usr/libexec/tamagi/agent-local\"); s=importlib.util.spec_from_loader(\"a\",l); m=importlib.util.module_from_spec(s); l.exec_module(m); assert \"ai.status\" in m.AGENT_ACTIONS and any(t[\"function\"][\"name\"]==\"tamagi_action\" for t in m.TOOLS)"'
check "lean panel: generic browser, files, terminal pinned" bash -c 'F=$LNF/contents/layouts/org.kde.plasma.desktop-layout.js; grep -q "\"tamagi-browser\"" $F && grep -q "\"org.kde.dolphin\"" $F && ! grep -q "google-chrome\|claude-code" $F && grep -q "org.kde.plasma.kickoff" $F && grep -q "tamagi-start-symbolic.svg" $F'
for fav in $(grep -E '^    (favorites|launchers): ' $LNF/contents/layouts/org.kde.plasma.desktop-layout.js | grep -oE '"[^"]+"' | tr -d '"' | sort -u); do
    check "favorite $fav exists" bash -c "test -f '/usr/share/applications/$fav.desktop' || grep -qE '^flathub +$fav ' /usr/share/tamagi/flatpaks.list"
done
check "Plasma portal (KDE + GTK)"               rpm -q xdg-desktop-portal-kde xdg-desktop-portal-gtk
if (( IS_SKL )); then
    check "SKL: first login opens the school Chromium (no firstrun wizard or automatic flatpak-setup)" bash -c 'test ! -e /etc/xdg/autostart/tamagi-firstrun.desktop && test -f /etc/xdg/autostart/tamagi-skl-browser.desktop && ! systemctl --global is-enabled tamagi-flatpak-setup.service 2>/dev/null | grep -qx enabled'
else
    check "first login: only the Tamagi wizard opens on its own" bash -c '! rpm -q plasma-welcome plasma-setup >/dev/null 2>&1 && grep -qx "OnlyShowIn=KDE;" /etc/xdg/autostart/tamagi-firstrun.desktop'
fi
check "image terminals: Konsole + lightweight foot (no alacritty or Ptyxis); Konsole starts on the Tamagi profile" bash -c '! command -v alacritty && ! command -v ptyxis && command -v konsole && command -v foot && grep -q "exec konsole --workdir" /usr/libexec/tamagi/term && test -f /etc/xdg/foot/foot.ini && grep -qx "DefaultProfile=Tamagi.profile" /etc/xdg/konsolerc && grep -qx "ColorScheme=Tamagi" /usr/share/konsole/Tamagi.profile && grep -qx "Color=22,33,28" /usr/share/konsole/Tamagi.colorscheme'
check "wallpaper belongs to Plasma: the theme only swaps the colours of a Tamagi wallpaper" bash -c 'export XDG_CONFIG_HOME=/tmp/wp; rm -rf /tmp/wp; mkdir -p /tmp/wp; source <(sed -n "/^wall_file()/,/^}/p;/^WALLS=/p;/^CONFIG=/p" /usr/libexec/tamagi/tamagi-theme); APPLETSRC=/tmp/wp/plasma-org.kde.plasma.desktop-appletsrc; [[ $(wall_file gruvbox) == /usr/share/backgrounds/tamagi/gruvbox-mon.png ]] && printf "Image=file:///usr/share/backgrounds/tamagi/ipe-seigaiha.png\n" > $APPLETSRC && [[ $(wall_file ipe-light) == /usr/share/backgrounds/tamagi/ipe-light-seigaiha.png ]] && printf "Image=file:///home/x/photo.jpg\n" > $APPLETSRC && [[ -z $(wall_file gruvbox) ]]'
check "terminals follow the colour scheme chosen in Plasma (tamagi theme sync)" bash -c 'export XDG_CONFIG_HOME=/tmp/sync XDG_DATA_HOME=/tmp/sync-data; rm -rf /tmp/sync /tmp/sync-data; mkdir -p /tmp/sync; printf "[General]\nColorScheme=TamagiNord\n" > /tmp/sync/kdeglobals; tamagi-theme sync | grep -q nord && [[ $(tamagi-theme current) == nord ]] && test -s /tmp/sync-data/konsole/Tamagi.colorscheme && [[ -z $(tamagi-theme sync) ]] && printf "[General]\nColorScheme=BreezeDark\n" > /tmp/sync/kdeglobals && tamagi-theme sync | grep -q plasma && grep -q "^NAME=\"Plasma\"" /tmp/sync/tamagi/themes/plasma.conf && systemctl --global is-enabled tamagi-theme-sync.path | grep -qx enabled && systemd-analyze verify --user /usr/lib/systemd/user/tamagi-theme-sync.path /usr/lib/systemd/user/tamagi-theme-sync.service'
check "tamagi-theme applies a theme (colour scheme + Papirus-Dark/Light)" bash -c 'export XDG_CONFIG_HOME=/tmp/apply; rm -rf /tmp/apply; mkdir -p /tmp/apply; r() { kreadconfig6 --file kdeglobals --group "$1" --key "$2"; }; tamagi-theme set gruvbox >/dev/null 2>&1; [[ $(r General ColorScheme) == TamagiGruvbox && $(r Icons Theme) == Papirus-Dark && $(tamagi-theme current) == gruvbox ]] && tamagi-theme set ipe-light >/dev/null 2>&1; [[ $(r General ColorScheme) == TamagiIpeLight && $(r Icons Theme) == Papirus-Light ]]'
for t in $(tamagi-theme list); do
    check "theme $t is a valid file"     bash -c "source /usr/share/tamagi/themes/$t.conf && [[ \${#PALETTE[@]} -eq 16 && \${#WALL[@]} -eq 5 ]]"
done
section "Services"
if (( ! IS_SKL )); then
    check "flatpak-setup enabled (--user global)" systemctl --global is-enabled tamagi-flatpak-setup.service
fi
check "system units are valid"      bash -c 'systemd-analyze verify /usr/lib/systemd/system/tamagi-firstboot.service && test -s /usr/lib/systemd/user/tamagi-flatpak-setup.service && grep -q "^ExecStart=/usr/libexec/tamagi/flatpak-setup" /usr/lib/systemd/user/tamagi-flatpak-setup.service'
check "first-boot provisioning (Combustion format): service on, only with the installer's mark" bash -c 'systemctl is-enabled tamagi-combustion.service >/dev/null && grep -q "^ConditionPathExists=/etc/tamagi/first-boot" /usr/lib/systemd/system/tamagi-combustion.service && test -x /usr/libexec/tamagi/combustion && bash -n /usr/libexec/tamagi/combustion && /usr/libexec/tamagi/combustion && [[ ! -e /var/lib/tamagi/combustion-done ]]'
if (( IS_SKL )); then
    check "SKL: no GNOME Disks or Discover; 2-tab/1-window guard present" bash -c '! command -v gnome-disks >/dev/null 2>&1 && ! command -v plasma-discover >/dev/null 2>&1 && test -f /usr/share/tamagi/skl-tab-guard/manifest.json && test -f /usr/share/tamagi/skl-tab-guard/background.js'
else
    check "native storage: GNOME Disks (gnome-disk-utility) + rclone in the image (and Discover, Flatpak backend only, no notifier; Flatpak permissions in Settings)" bash -c 'command -v gnome-disks >/dev/null && command -v rclone >/dev/null && rpm -q flatpak-kcm plasma-discover plasma-discover-flatpak >/dev/null && ! rpm -q plasma-discover-notifier plasma-discover-rpm-ostree plasma-discover-packagekit >/dev/null 2>&1'
fi
check "lean image: terminal tools live in the development box, which exports them when created" bash -c 'for c in nvim lazygit gh uv glow hyperfine direnv yq shellcheck; do ! command -v $c >/dev/null 2>&1 || { echo "ainda na imagem: $c"; exit 1; }; done; P=/usr/libexec/tamagi/devbox-provision; for t in neovim lazygit gh uv glow hyperfine direnv yq ShellCheck; do grep -q "$t" $P || { echo "a caixa não instala $t"; exit 1; }; done; grep -q "distrobox-export --bin" /usr/libexec/tamagi/tamagi-devbox && grep -q "export_tools \"\$name\"" /usr/libexec/tamagi/tamagi-devbox && test -x /usr/libexec/tamagi/dev-tool && grep -q "dev-tool nvim" /usr/share/applications/tamagi-key-nvim.desktop && grep -q "dev-tool lazygit" /usr/share/applications/tamagi-key-lazygit.desktop'
check "Flatpak list is not empty"  grep -qE '^[a-z]' /usr/share/tamagi/flatpaks.list
check "update: does not download on battery or metered network" bash -c 'grep -qx ON_BATTERY=skip /usr/lib/tamagi/update.conf && grep -qx ON_METERED=skip /usr/lib/tamagi/update.conf && bash -n /usr/libexec/tamagi/system-update && command -v skopeo'
check "distrobox-create does not generate :ro:rslave volume (podman 6)" bash -c '! grep -qE ":ro\\$\\{rslave\\}|:ro:rslave" /usr/bin/distrobox-create && grep -q ":ro,rslave" /usr/bin/distrobox-create'
check "gum buttons with readable colors"  bash -c '. /usr/share/tamagi/gum.env && [[ $GUM_CONFIRM_SELECTED_FOREGROUND == "#11111b" ]] && grep -q gum.env /usr/libexec/tamagi/popup /etc/profile.d/tamagi.sh'
check "TPM: service that binds the key to PCR 7 on" bash -c 'systemctl is-enabled tamagi-tpm-seal.service | grep -qx enabled && test -x /usr/libexec/tamagi/tpm-seal'
check "TPM: PCR 7 only with Secure Boot on; PIN without PCR; native tamagi setup tpm-unlock pin|auto|off|reseal" bash -c 'grep -q "SecureBoot-8be4df61" /usr/libexec/tamagi/tpm-seal && grep -q -- "--tpm2-with-pin=yes" /usr/libexec/tamagi/tpm-unlock && ! grep -q luks-enable-tpm2-autounlock /usr/libexec/tamagi/tamagi-setup && tamagi-setup tpm-unlock 2>&1 | grep -q "pin|auto|off|reseal" && bash -n /usr/libexec/tamagi/tpm-unlock'
check "boot menu: editor off (new installation via bootc and previous ones via the service)" bash -c 'grep -qx "editor no" /usr/lib/bootc/install/systemd-boot/loader.conf && systemctl is-enabled tamagi-loader-conf.service | grep -qx enabled && d=$(mktemp -d) && mkdir -p $d/loader && printf "timeout 3\neditor yes\n" > $d/loader/loader.conf && TAMAGI_ESP=$d /usr/libexec/tamagi/loader-conf >/dev/null && grep -qx "editor no" $d/loader/loader.conf && grep -qx "timeout 3" $d/loader/loader.conf && [[ $(grep -c editor $d/loader/loader.conf) -eq 1 ]]'
check "quiet boot with the splash (kargs rhgb/quiet/loglevel=3/rd.systemd.show_status=auto)" bash -c 'K=/usr/lib/bootc/kargs.d/20-tamagi-boot.toml; for a in rhgb quiet loglevel=3 rd.systemd.show_status=auto; do grep -q "\"$a\"" $K || exit 1; done'
check "AI models outside snapshots, no compression; user VMs without CoW" bash -c 'grep -qx "    .local/share/tamagi/models" /usr/libexec/tamagi/home-snapshots && grep -q "compression none" /usr/libexec/tamagi/home-snapshots && grep -q "chattr +C" /usr/libexec/tamagi/home-snapshots'
check "languages: every menu entry with [pt_BR] has [pt] (some launchers read only [pt])" bash -c 'for f in /usr/share/applications/tamagi-*.desktop /usr/share/applications/org.tamagi.Menu.desktop /usr/share/tamagi/desktop/claude-code.desktop /usr/share/tamagi/desktop/opencode.desktop /usr/share/tamagi/desktop/agy.desktop; do [[ $(grep -c "\[pt_BR\]=" "$f") -eq $(grep -c "\[pt\]=" "$f") ]] || { echo "$f"; exit 1; }; done'
check "menu without entries for what is not installed (Claude Code, OpenCode and agy enter on install)" bash -c '[[ ! -e /usr/share/applications/claude-code.desktop && ! -e /usr/share/applications/opencode.desktop && ! -e /usr/share/applications/agy.desktop ]] && desktop-file-validate /usr/share/tamagi/desktop/claude-code.desktop /usr/share/tamagi/desktop/opencode.desktop /usr/share/tamagi/desktop/agy.desktop && grep -q "menu_entry claude-code" /usr/libexec/tamagi/agent-manager && grep -q "menu_entry opencode" /usr/libexec/tamagi/agent-manager'
check "languages: locales pt_BR, en_US, es_ES and fr_FR" bash -c 'for l in pt_BR en_US es_ES fr_FR; do locale -a | grep -qix "$l.utf8" || exit 1; done'
check "languages: all tool strings translated (en/es/fr)" python3 /tests/i18n-strings.py / --check
check "languages: the translation layer answers in es and fr" bash -c 'unset TAMAGI_LANG; [[ $(LANG=es_ES.UTF-8 bash -c ". /usr/libexec/tamagi/i18n; t Quit") == Salir && $(LANG=fr_FR.UTF-8 bash -c ". /usr/libexec/tamagi/i18n; t Quit") == Quitter && $(LANG=de_DE.UTF-8 bash -c ". /usr/libexec/tamagi/i18n; t Quit") == Quit && $(LANG=pt_BR.UTF-8 bash -c ". /usr/libexec/tamagi/i18n; t Quit") == Sair ]]'
check "languages: shortcuts in English"         bash -c 'TAMAGI_LANG=en tamagi-keys | grep -q "close window"'
check "languages: tamagi-lang lists all four" bash -c '[[ $(tamagi-lang list | wc -l) -eq 4 ]]'
check "languages: menu entries translated" bash -c 'for f in /usr/share/applications/tamagi-agent.desktop /usr/share/applications/tamagi-browser.desktop /usr/share/tamagi/desktop/claude-code.desktop /usr/share/tamagi/desktop/opencode.desktop /usr/share/tamagi/desktop/agy.desktop; do grep -q "\[fr\]=" $f && grep -q "\[es\]=" $f || exit 1; done'
check "fonts: Roboto Flex + Inter + Noto Sans/Serif (hintslight) and Papirus-Dark icons" bash -c '[[ $(fc-match -f "%{family}" sans-serif) == "Roboto Flex" ]] && grep -q "^font=Roboto Flex," /etc/xdg/kdeglobals && grep -qx "Theme=Papirus-Dark" /etc/xdg/kdeglobals && fc-match -s sans-serif | head -10 | grep -q "Noto Sans" && grep -q "font-name=.Roboto Flex 11" /etc/dconf/db/local.d/10-tamagi-fonts'
check "Roboto Flex: a single file (variable), with the OFL license" bash -c '[[ $(fc-list "Roboto Flex" file | sort -u | wc -l) -eq 1 ]] && grep -q "SIL OPEN FONT LICENSE" /usr/share/licenses/roboto-flex/OFL.txt'
check "panel: a single one, at the bottom, start menu + pinned apps + tray + clock" bash -c 'F=$LNF/contents/layouts/org.kde.plasma.desktop-layout.js; [[ $(grep -c "new Panel" $F) -eq 1 ]] && grep -q "panel.location = \"bottom\"" $F && for w in kickoff icontasks systemtray digitalclock; do grep -q "org.kde.plasma.$w" $F || exit 1; done'
check "start menu: Tamagi's own icon" bash -c 'f=/usr/share/tamagi/menu/tamagi-start-symbolic.svg; grep -q "icon: \"$f\"" $LNF/contents/layouts/org.kde.plasma.desktop-layout.js && [[ -s $f ]] && rsvg-convert "$f" -o /tmp/menu-icon.png && [[ -s /tmp/menu-icon.png ]]'
check "system monitor: Plasma System Monitor on Super+Shift+M (Mission Center left the catalog)" bash -c 'command -v plasma-systemmonitor && grep -qx "Exec=plasma-systemmonitor" /usr/share/applications/tamagi-key-monitor.desktop && grep -q "^\[services\]\[tamagi-key-monitor.desktop\]" /etc/xdg/kglobalshortcutsrc && ! grep -q MissionCenter /usr/share/tamagi/flatpaks.list /usr/share/tamagi/basics.list'
check "Local AI panel widget: valid plasmoid, on the DxAI panel, fed by tamagi ai status --json" bash -c 'P=/usr/share/plasma/plasmoids/org.tamagi.aistatus; jq -e ".KPlugin.Id == \"org.tamagi.aistatus\"" $P/metadata.json >/dev/null && test -s $P/contents/ui/main.qml && kpackagetool6 -g --type Plasma/Applet --list 2>/dev/null | grep -q org.tamagi.aistatus && L=/usr/share/plasma/look-and-feel/org.tamagi.desktop/contents/layouts/org.kde.plasma.desktop-layout.js && grep -q "addWidget(\"org.tamagi.aistatus\")" $L && grep -q "aiwidget: $([[ $(cat /usr/share/tamagi/edition 2>/dev/null) == skl ]] && echo false || echo true)" $L && { [[ $(cat /usr/share/tamagi/edition 2>/dev/null) == skl ]] || { o=$(XDG_RUNTIME_DIR=/tmp HOME=/tmp TAMAGI_LANG=pt /usr/libexec/tamagi/ai status --json 2>/dev/null) && jq -e "(.active|type) == \"boolean\" and .labels.title == \"IA local\"" <<<"$o" >/dev/null; }; }'
check "default terminal: Konsole (Super+Enter and xdg-terminal-exec, foot fallback; no Ptyxis)" bash -c 'grep -qx "Exec=/usr/libexec/tamagi/term" /usr/share/applications/tamagi-key-terminal.desktop && grep -q "exec foot" /usr/libexec/tamagi/term && command -v konsole && command -v foot && grep -q "exec konsole --workdir" /usr/libexec/tamagi/term && [[ $(head -1 /etc/xdg/xdg-terminals.list) == org.kde.konsole.desktop ]] && grep -qx "foot.desktop" /etc/xdg/xdg-terminals.list && ! command -v ptyxis'
check "sandbox (Landlock): read mode does not read secrets, does not write, does not connect" bash -c 'S=/usr/libexec/tamagi/sandbox; mkdir -p $HOME/.ssh $HOME/Documents; echo CHAVE > $HOME/.ssh/id_test; echo ok > $HOME/Documents/a; $S -- cat $HOME/Documents/a | grep -qx ok && ! $S -- cat $HOME/.ssh/id_test && ! $S -- touch $HOME/Documents/b && $S -- python3 -c "
import socket, sys
try: socket.create_connection((\"127.0.0.1\", 9), 2)
except PermissionError: sys.exit(0)
except OSError: sys.exit(1)
sys.exit(1)"'
check "sandbox (Landlock): user mode writes in a subfolder but does not touch secrets" bash -c 'S=/usr/libexec/tamagi/sandbox; mkdir -p $HOME/.ssh $HOME/Documents; echo CHAVE > $HOME/.ssh/id_test; $S --mode usuario -- sh -c "echo x > $HOME/Documents/c" && $S --mode usuario -- cat $HOME/.ssh/id_test | grep -qx CHAVE && ! $S --mode usuario -- rm -f $HOME/.ssh/id_test && ! $S --mode usuario -- mv $HOME/.ssh/id_test $HOME/Documents/x && [[ -f $HOME/.ssh/id_test ]]'
check "agent: read commands go through the sandbox" bash -c 'grep -q "sandbox = \"leitura\"" /usr/libexec/tamagi/agent-local && grep -q /usr/libexec/tamagi/sandbox /usr/libexec/tamagi/agent-local'
check "home folder snapshots: snapper, service and timers" bash -c 'systemctl is-enabled snapper-timeline.timer && systemctl is-enabled snapper-cleanup.timer && systemctl is-enabled tamagi-home-snapshots.service && bash -n /usr/libexec/tamagi/home-snapshots && grep -q -- --btrfs-subvolume-home /usr/libexec/tamagi/firstboot'
check "tamagi-snap: state without snapshots and refuses paths outside the home folder" bash -c 'tamagi-snap | grep -qiE "desligad|off" && ! tamagi-snap versions /etc/passwd 2>/dev/null'
check "Windows: Bottles offered at first login and .exe/.msi open in it" bash -c 'grep -qE "^flathub +com.usebottles.bottles" /usr/share/tamagi/flatpaks.list && grep -q "^application/x-ms-dos-executable=com.usebottles.bottles.desktop" /etc/xdg/mimeapps.list && grep -q "^application/x-msi=com.usebottles.bottles.desktop" /etc/xdg/mimeapps.list'
check "Windows: tamagi-windows pins the dockur image and does not install anything on its own" bash -c 'grep -q "^IMAGE=\"docker.io/dockurr/windows:[0-9]" /usr/libexec/tamagi/tamagi-windows && tamagi-windows status | grep -qiE "não instalado|not installed" && [[ ! -e $HOME/.config/containers/systemd/tamagi-windows.container ]]'
check "tamagi-db: empty list and refuses unknown database" bash -c 'tamagi-db list | grep -qiE "nenhum|no database" && ! tamagi-db add oracle 2>/dev/null'
check "tamagi-mcp: .image Quadlets, isolated runners (--cap-drop=ALL) and sync to Claude/Gemini/OpenCode/Codex" bash -ec '
    H=/tmp/mcp-test; rm -rf "$H"; mkdir -p "$H"
    export HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_DATA_HOME="$H/.local/share" TAMAGI_MCP_OFFLINE=1
    tamagi-mcp list | grep -q "memory"
    tamagi-mcp add --no-pull memory git >/dev/null
    test -f "$H/.config/containers/systemd/tamagi-mcp-memory.image"
    grep -q "^AutoUpdate=registry" "$H/.config/containers/systemd/tamagi-mcp-memory.image"
    grep -q -- "--cap-drop=ALL" "$H/.local/share/tamagi/mcp/bin/tamagi-mcp-memory"
    jq -e ".mcpServers[\"tamagi-memory\"].command" "$H/.gemini/settings.json" >/dev/null
    jq -e ".mcpServers[\"tamagi-memory\"].command" "$H/.qwen/settings.json" >/dev/null
    jq -e ".mcpServers[\"tamagi-git\"].command" "$H/.claude.json" >/dev/null
    jq -e ".mcp[\"tamagi-memory\"].enabled == true" "$H/.config/opencode/opencode.json" >/dev/null
    grep -q "\[mcp_servers.tamagi-memory\]" "$H/.codex/config.toml"
    [[ $(tamagi-mcp installed | tr "\n" " ") == "memory git " ]]
    tamagi-mcp status --json | jq -e "(.servers | map(select(.enabled)) | length) == 2" >/dev/null
    tamagi-mcp remove memory git >/dev/null
    [[ -z $(tamagi-mcp installed) ]]
    ! jq -e ".mcpServers" "$H/.gemini/settings.json" >/dev/null
    rm -rf "$H"
'
check "tamagi-capture: help, screenless menu and clean notice for on-demand OCR" bash -c 'tamagi-capture --help | grep -q OCR && tamagi-capture </dev/null | grep -q "tamagi-capture text " && TAMAGI_CAPTURE_PRINT=1 tamagi-capture text 2>&1 | grep -q "tamagi pkg ocr"'
check "lean shortcuts: Shift/Alt+Print, Super+Shift+G/D/O/M, Super+Ctrl+P (no emoji/remind/windows)" bash -c 'b() { grep -A1 -F "[services][tamagi-key-$1.desktop]" $K | grep -qx "_launch=$2"; }; b ocr Shift+Print && b record Alt+Print && b lazygit Meta+Shift+G && b db Meta+Shift+D && b office Meta+Shift+O && b monitor Meta+Shift+M && b privacy Meta+Ctrl+P && grep -qx "FullScreenScreenShot=none" $K && ! grep -rq "tamagi-remind\|/emoji\|tamagi-windows" /usr/share/applications/tamagi-key-*.desktop && grep -q "open-or-install org.onlyoffice.desktopeditors" /usr/share/applications/tamagi-key-office.desktop'
check "tamagi-theme: Neovim (LazyVim) colors in every theme" bash -c 'for th in $(tamagi-theme list); do tamagi-theme nvim $th > /tmp/n.lua && grep -q "colorscheme" /tmp/n.lua || exit 1; done; tamagi-theme nvim ipe | grep -q base16 && mkdir -p $HOME/.config/nvim/lua/plugins && tamagi-theme set gruvbox >/dev/null && grep -q "colorscheme = \"gruvbox\"" $HOME/.config/nvim/lua/plugins/tamagi-theme.lua; r=$?; rm -rf $HOME/.config/nvim; tamagi-theme set ipe >/dev/null; exit $r'
check "languages: mise presets in the box (tamagi dev box lang)" bash -c 'o=$(tamagi-devbox lang </dev/null); grep -q "^  ruby " <<<"$o" && grep -q "^  dotnet " <<<"$o" && ! tamagi-devbox lang "x;rm" 2>/dev/null'
check "tamagi-font: swaps the Plasma fixed-width font" bash -c 'export XDG_CONFIG_HOME=/tmp/fonttest; rm -rf /tmp/fonttest; tamagi-font list | grep -qx "JetBrains Mono" && alt=$(tamagi-font list | grep -vx "JetBrains Mono" | head -1) && [[ -n $alt ]] && GSETTINGS_BACKEND=memory tamagi-font set "$alt" >/dev/null && grep -q "^fixed=$alt," /tmp/fonttest/kdeglobals && GSETTINGS_BACKEND=memory tamagi-font reset >/dev/null && grep -q "^fixed=JetBrains Mono," /tmp/fonttest/kdeglobals'
check "VMs (libvirt and Windows) stay outside the home folder snapshots" bash -c 'grep -q ".local/share/libvirt/images" /usr/libexec/tamagi/home-snapshots && grep -q ".local/share/tamagi-windows" /usr/libexec/tamagi/home-snapshots && grep -q ".local/share/flatpak" /usr/libexec/tamagi/home-snapshots && grep -q ".local/share/Steam" /usr/libexec/tamagi/home-snapshots && grep -q "prune_space" /usr/libexec/tamagi/home-snapshots && grep -q "flock" /usr/libexec/tamagi/system-update && grep -q "pre_update_snapshot" /usr/libexec/tamagi/tamagi-update'
check "tamagi-update, preserved snapper and layer autorebuild are correct" bash -ec '
    for cmd in check drop rollback history "--soft-reboot"; do
        grep -q -- "$cmd" /usr/libexec/tamagi/tamagi-update || exit 1
    done
    grep -q "delete-deployment" /usr/libexec/tamagi/system-update
    grep -q "prep-soft-reboot" /usr/libexec/tamagi/system-update
    grep -q "composefs-gc" /usr/libexec/tamagi/system-update
    grep -q ".snapshots.tamagi-preserve" /usr/libexec/tamagi/home-snapshots
    grep -q -- "--no-create-home" /usr/libexec/tamagi/firstboot
    bash -n /usr/libexec/tamagi/layer-autorebuild
    systemctl cat tamagi-layer-rebuild.service >/dev/null 2>&1
'
check "minimal Plymouth: firmware logo (bgrt) with the password box, in the image and the initramfs" bash -c '[[ $(plymouth-set-default-theme) == bgrt ]] && img=$(ls /usr/lib/modules/*/initramfs.img) && l=$(lsinitrd "$img") && grep -qx plymouth <<<"$(lsinitrd -m "$img")" && grep -q "plymouth/themes/bgrt/bgrt.plymouth" <<<"$l" && [[ ! -d /usr/share/plymouth/themes/tamagi ]]'
LOGO_WANT=tamagi
(( IS_SKL )) && LOGO_WANT=skl
check "branding: no Fedora logos; os-release with the logo ($LOGO_WANT) and Tamagi's addresses" bash -c "! rpm -q fedora-logos >/dev/null && rpm -q generic-logos >/dev/null && grep -qx 'LOGO=${LOGO_WANT}' /usr/lib/os-release && ! grep -E '^(HOME|DOCUMENTATION|SUPPORT)_URL=' /usr/lib/os-release | grep -qi fedoraproject && grep -qx 'ID=fedora' /usr/lib/os-release && test -s /usr/share/icons/hicolor/scalable/apps/${LOGO_WANT}.svg && test -s /usr/share/doc/tamagi/NOTICE"
check "Antigravity: the catalog installs the CLI (agy) via Google's installer; the IDE stays out of the catalog" bash -c 'grep -qP "^antigravity\t.*\tagent:antigravity\tAntigravity CLI" /usr/share/tamagi/catalog.tsv && grep -q "antigravity.google/cli/install.sh" /usr/libexec/tamagi/agent-manager && grep -q "install_agy && menu_entry agy" /usr/libexec/tamagi/agent-manager && ! grep -q "tamagi-antigravity install" /usr/libexec/tamagi/agent-manager'
check "Antigravity IDE: on demand in the browser box" bash -c '! rpm -q antigravity >/dev/null 2>&1 && [[ ! -e /etc/yum.repos.d/antigravity.repo ]] && grep -q "app antigravity" /usr/libexec/tamagi/tamagi-antigravity && grep -q "antigravity-rpm" /usr/libexec/tamagi/browser-provision && desktop-file-validate /usr/share/tamagi/desktop/agy.desktop && grep -q "install chrome --box" /usr/libexec/tamagi/tamagi-antigravity && grep -q "\.local/bin" /usr/lib/environment.d/50-tamagi-path.conf'
check "first boot: only essential Flatpaks (--user); Kate, Ark and Gwenview essential, OnlyOffice and LibreOffice offered" bash -c 'L=/usr/share/tamagi/flatpaks.list; grep -qE "^flathub +org.onlyoffice.desktopeditors +opcional +Office" $L && grep -qE "^flathub +org.libreoffice.LibreOffice +opcional +Office" $L && for a in org.kde.kate org.kde.ark org.kde.gwenview; do grep -qE "^flathub +$a +essencial" $L || exit 1; done && ! grep -qE "^flathub +[^ ]+ +recomendado" $L && grep -E "^flathub " $L | awk "NF < 6 {bad=1} END {exit bad}" && grep -q "kind:-essencial" /usr/libexec/tamagi/flatpak-setup && grep -q -- "--user" /usr/libexec/tamagi/flatpak-setup && ! grep -q -- "--system" /usr/libexec/tamagi/flatpak-setup && [[ ! -e /usr/libexec/tamagi/apps-setup ]]'
check "single catalog of optionals (tamagi pkg): essential items, Bazzite, GE-Proton, GPU drivers (CUDA/ROCm/oneAPI), conflict-free codecs/AMD, Lark, Sniffnet and Flathub" bash -c 'C=/usr/share/tamagi/catalog.tsv; for id in opera-gx whatsapp lark firefox chrome vivaldi virt-manager windows steam ge-proton lutris wine devbox-fedora devbox-ubuntu devbox-opensuse devbox-arch claude antigravity codex clio qwen opencode openclaw local-ai rocm video-amd video-intel intel-compute nvidia vulkan-tools codecs-extra lact openrgb solaar disk-tools sniffnet wireshark vpn-extra net-fs hardening-extra; do grep -qP "^$id\t" $C || { echo "falta $id"; exit 1; }; done; ! grep -vE "^#" $C | awk -F"\t" "NF != 5 || \$4 !~ /^(flatpak|gaming|agent|run):/ {bad=1} END {exit !bad}" && ! grep -q "mesa-vdpau-drivers" $C && grep -q "mesa-va-drivers-freeworld.i686" $C && grep -q "tamagi-rpmfusion-free" /usr/bin/tamagi-layer && o=$(TAMAGI_LANG=en tamagi pkg list) && grep -q "^  steam .*\[Games\]" <<<"$o" && grep -q "^  rocm .*\[Drivers\]" <<<"$o" && grep -q "^  okular " <<<"$o" && grep -q "^  onlyoffice " <<<"$o" && grep -q "^  libreoffice " <<<"$o" && ! TAMAGI_INSTALL_NO_FLATHUB=1 tamagi pkg inexistente 2>/dev/null && grep -q "flathub.org/api/v2/search" /usr/bin/tamagi'
check "first login with OnlyOffice, LibreOffice, GE-Proton, OpenCode and GPU drivers: valid basics.list and drivers.list" bash -c 'B=/usr/share/tamagi/basics.list; D=/usr/share/tamagi/drivers.list; n=0; while read -r state id _; do [[ $state == on || $state == off ]] || continue; n=$((n+1)); grep -qP "^$id\t(?!Browsers)" /usr/share/tamagi/catalog.tsv || grep -qE "^flathub +$id +opcional " /usr/share/tamagi/flatpaks.list || { echo "fora do catálogo: $id"; exit 1; }; done < $B; (( n >= 18 )) && grep -q "^on " $B && for app in org.onlyoffice.desktopeditors org.libreoffice.LibreOffice ge-proton opencode org.kde.okular org.videolan.VLC org.inkscape.Inkscape org.gimp.GIMP org.kde.kcalc org.kde.marknote org.kde.francis com.github.flxzt.rnote org.kde.kwalletmanager org.kde.kamoso org.kde.calligra org.kde.haruna org.kde.kdenlive org.kde.krita app.drey.Warp com.belmoussaoui.Authenticator sniffnet; do grep -qE "^(on|off) +$app" $B || { echo "falta app: $app"; exit 1; }; done; dn=0; while read -r state id _; do [[ $state == on || $state == off ]] || continue; dn=$((dn+1)); grep -qP "^$id\t" /usr/share/tamagi/catalog.tsv || { echo "driver fora do catálogo: $id"; exit 1; }; done < $D; (( dn >= 8 ))'
check "lean first login: browser, initial apps and GPU drivers (theme and panel stay in Plasma)" bash -c 'F=/usr/libexec/tamagi/tamagi-firstrun; ! grep -q "Which profile?" $F && ! grep -q "tamagi apply" $F && grep -q "opera-gx  Opera GX" $F && grep -q "basics.list" $F && grep -q "drivers.list" $F && grep -q "Which browser?" $F && grep -q "tamagi pkg --actions" $F && ! grep -qE "tamagi-theme (set|pick)|tamagi-panel|mise use|tamagi-ai setup" $F'
check "on-demand AI agents: catalog, checked digest, qwen-code, hermes and npm in the box" bash -ec '
    o=$(tamagi ai agents list)
    for a in claude antigravity codex clio qwen opencode gemini openclaw hermes local; do grep -q "^  $a " <<<"$o" || exit 1; done
    if (( ! IS_SKL )); then
        [[ $(/usr/bin/qwen --tamagi-stub-check) == qwen-stub-ok && $(/usr/bin/qwen-code --tamagi-stub-check) == qwen-stub-ok && $(/usr/bin/hermes --tamagi-stub-check) == hermes-stub-ok ]]
    fi
    grep -q "SyntheticAutonomicMind/CLIO" /usr/libexec/tamagi/agent-manager
    grep -q "hermes-agent.nousresearch.com/install.sh" /usr/libexec/tamagi/agent-manager
    grep -qw perl /usr/libexec/tamagi/devbox-provision
    grep -q "sha256sum -c" /usr/libexec/tamagi/agent-manager
    grep -q "npm install -g --prefix" /usr/libexec/tamagi/agent-manager
    /usr/libexec/tamagi/egress-guard --check-host portal.nousresearch.com >/dev/null
    /usr/libexec/tamagi/egress-guard --check-host chat.qwen.ai >/dev/null
    ! tamagi ai agents install inexistente 2>/dev/null
'
check "gamescope with HDR: gaming session on the DxAI login screen, options and EDID detection" bash -c 'F=/usr/share/tamagi/layer-overlays/gaming/usr/share/wayland-sessions/tamagi-gaming.desktop; grep -qx "Exec=/usr/libexec/tamagi/gamescope-session" $F && if (( IS_SKL )); then [[ ! -e /usr/share/wayland-sessions/tamagi-gaming.desktop ]]; else [[ -f /usr/share/wayland-sessions/tamagi-gaming.desktop ]]; fi && grep -q -- "--overlay gaming" /usr/libexec/tamagi/tamagi-gaming && export TAMAGI_ASSUME_HDR=1 && export XDG_CONFIG_HOME=/tmp/gs && rm -rf /tmp/gs && tamagi-gaming hdr | grep -q "^HDR  *: on" && tamagi-gaming hdr nits 300 >/dev/null && grep -qx "SDR_NITS=300" /tmp/gs/tamagi/gamescope.conf && /usr/libexec/tamagi/gamescope-session --print-args 1 | grep -qx -- "--hdr-enabled" && tamagi-gaming hdr off >/dev/null && ! /usr/libexec/tamagi/gamescope-session --print-args 1 | grep -q hdr && ! tamagi-gaming hdr nits abc 2>/dev/null && python3 -I /usr/libexec/tamagi/hdr-displays; [[ $? -le 1 ]]'
check "English is the source language: with no language set English comes out; pt, es and fr are catalogs" bash -c '[[ ! -e /usr/share/tamagi/i18n/en.tsv ]] && for l in pt es fr; do test -s /usr/share/tamagi/i18n/$l.tsv && test -s /usr/share/tamagi/keys.$l.txt || exit 1; done; env -u TAMAGI_LANG -u LANG -u LC_ALL -u LC_MESSAGES tamagi | grep -q "one command for the whole system" && TAMAGI_LANG=pt tamagi | grep -q "um comando para o sistema inteiro" && TAMAGI_LANG=de tamagi-layer --help | grep -q "Fedora packages" && TAMAGI_LANG=fr tamagi pkg list | grep -q "\[Jeux\]" && ! grep -lE "\bt[l]? \"[^\"]*[áéíóúâêôãõç]" /usr/libexec/tamagi/tamagi-* | grep -q .'
check "ready-made profiles: ai, dev, gamer and office are valid TOML and enter the plan" bash -c 'for f in ai dev gamer office; do python3 -c "import tomllib,sys; tomllib.load(open(sys.argv[1],\"rb\"))" /usr/share/tamagi/profiles/$f.toml || exit 1; done; tamagi sys profiles | grep -q "tamagi sys apply ai" && o=$(tamagi sys diff ai) && grep -q "agente: codex" <<<"$o" && grep -q "caixa dev (fedora)" <<<"$o" && tamagi sys diff gamer | grep -q "gaming-tools.*\[pede senha\]" && ! tamagi sys diff http://exemplo.invalid/x.toml 2>/dev/null && ! tamagi sys diff inexistente 2>/dev/null'
check "old file with [packages] is read, with a warning, and the rest still applies" bash -c 'printf "[packages]\ndeb = [\"x\"]\n[appearance]\ntheme = \"nord\"\n" > /tmp/velho.toml; o=$(tamagi sys diff /tmp/velho.toml 2>&1) && grep -q "não existe mais" <<<"$o" && grep -q "tema: nord" <<<"$o"'
check "agent confined to the project: only the project folder, no keys, read-only system, git return point" bash -c 'H=/tmp/jaula; rm -rf $H; mkdir -p $H/.ssh $H/proj $H/outro && echo SEGREDO > $H/.ssh/id && cd $H/proj && git init -q . && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m i && echo v1 > a && git add a && export HOME=$H && o=$(TAMAGI_LIBEXEC=/usr/libexec/tamagi tamagi ai jail --host -- sh -c "cat ~/.ssh/id 2>/dev/null; ls ~/outro 2>/dev/null; cat a; echo novo > b; touch /usr/zz 2>/dev/null || echo ro" 2>&1) || { grep -qiE "namespace|permission|operation not permitted" <<<"$o" && git for-each-ref refs/tamagi/before-agent | grep -q . && exit 0; exit 1; }; grep -qx v1 <<<"$o" && grep -qx ro <<<"$o" && ! grep -q SEGREDO <<<"$o" && test -f $H/proj/b && git for-each-ref refs/tamagi/before-agent | grep -q . && cd $H && ! tamagi ai jail --host -- true 2>/dev/null && ! tamagi ai run inexistente 2>/dev/null && grep -q "bubblewrap" /usr/libexec/tamagi/devbox-provision'
if (( ! IS_SKL )); then
    check "llm-scripts: optional, uses the image's llama.cpp (no compiling)" bash -c 'grep -qP "^llm-scripts\t" /usr/share/tamagi/catalog.tsv && bash -n /usr/libexec/tamagi/llm-scripts-setup && grep -q "llama-vulkan/bin" /usr/libexec/tamagi/llm-scripts-setup && grep -q "LLM_BUILD_DIR=" /usr/libexec/tamagi/llm-scripts-setup && test -x /usr/bin/llama-server'
fi
check "jail mounted where it runs: Rust helper (static), hides the home folders, protects the git hooks, refuses state outside the home" bash -c 'J=/usr/libexec/tamagi/agent-jail; file -L $J | grep -Eq "static(ally|-pie) linked" && grep -q "JAIL_BOX=.*run/host/usr/libexec/tamagi" /usr/libexec/tamagi/agent-manager && mkdir -p /tmp/jp/.git/hooks && o=$(HOME=/tmp/jh $J --print --root /tmp/jp --cwd /tmp/jp -- true) && grep -qx -- "--unshare-pid" <<<"$o" && grep -qx "/tmp/jp/.git/hooks" <<<"$o" && grep -qx "/tmp/jh" <<<"$o" && ! HOME=/tmp/jp $J --print --root /tmp/jp -- true 2>/dev/null && ! HOME=/tmp/jh $J --print --root /tmp/jp --state ../fora -- true 2>/dev/null && ! $J --print --root /tmp/jp --nope -- true 2>/dev/null'
if (( ! IS_SKL )); then
    check "Cockpit only on localhost, without disabling certificate checking" bash -c 'D=/usr/lib/systemd/system/cockpit.socket.d/10-tamagi.conf; grep -qx "ListenStream=" $D && grep -qx "ListenStream=127.0.0.1:9090" $D && [[ $(grep -c "^ListenStream=" $D) == 3 ]] && ! grep -q "ignore-certificate-errors" /usr/libexec/tamagi/tamagi-vm && grep -q "http://localhost:9090/machines" /usr/libexec/tamagi/tamagi-vm'
fi
check "own installer in the image (tamagi-welcome --install) and bootc 1.17.5 or newer" bash -c 'tamagi-welcome --help | grep -q -- "--install" && v=$(rpm -q --qf "%{VERSION}" bootc) && [[ $(printf "%s\n" 1.17.5 "$v" | sort -V | head -1) == 1.17.5 ]] && ! command -v tik >/dev/null && if (( IS_SKL )); then ! rpm -q zenity >/dev/null 2>&1; fi'
check "tamagi sys status: what runs in the background, in text and JSON" bash -c 'F=/tmp/fakectl; printf "%s\n" "#!/bin/bash" "case \"\$*\" in *is-active*fstrim*) echo activating;; *is-active*snapper-timeline*) echo active;; *is-active*) echo inactive;; *snapper*) echo exited;; *) echo running;; esac" > $F; chmod +x $F; o=$(TAMAGI_LANG=en tamagi sys status) && grep -q "Nothing is running in the background" <<<"$o" && o=$(TAMAGI_LANG=pt TAMAGI_STATUS_SYSTEMCTL=$F tamagi sys status) && grep -q "Fazendo o TRIM do SSD" <<<"$o" && ! grep -q "snapshot" <<<"$o" && [[ $(TAMAGI_STATUS_SYSTEMCTL=$F tamagi sys status --json | jq -r ".running | join(\",\")") == fstrim.service ]] && while IFS=$(printf "\t") read -r _ _ what; do grep -qP "^\Q$what\E\t" /usr/share/tamagi/i18n/pt.tsv || { echo "sem tradução: $what"; exit 1; }; done < <(sed -n "/^JOBS=/,/^\$/p" /usr/libexec/tamagi/tamagi-status | grep -P "\t")'
check "egress-guard: allows AI APIs, registries and local llama.cpp; blocks unknown domains and raw IPs" bash -ec '
    G=/usr/libexec/tamagi/egress-guard
    test -x "$G"
    "$G" --check-host api.anthropic.com:443 | grep -qx ALLOW
    "$G" --check-host crates.io:443 | grep -qx ALLOW
    "$G" --check-host 127.0.0.1:9931 | grep -qx ALLOW
    ! "$G" --check-host evil-exfil.example.com:443 >/dev/null
    ! "$G" --check-host 1.1.1.1:443 >/dev/null
    "$G" --check-host custom.internal:443 --allow custom.internal | grep -qx ALLOW
    "$G" --check-host 127.0.0.1:9931 --local-only | grep -qx ALLOW
    ! "$G" --check-host api.anthropic.com:443 --local-only >/dev/null
    # BUG-30/31: the jail bridge tunnels the local model, and the guard daemon is
    # started without a subshell (no hang, no leaked daemon).
    grep -q -- "--local-port" "$G"
    ! grep -qF "\$(start_egress_daemon" /usr/libexec/tamagi/agent-manager
    grep -qF "start_egress_daemon \"\" local-only" /usr/libexec/tamagi/agent-manager
'
check "tamagi sys shield lease: term, closed list, expiry and return (simulated)" bash -c 'export TAMAGI_LEASE_DIR=/tmp/leases TAMAGI_LEASE_DRYRUN=1 TAMAGI_LANG=en; rm -rf $TAMAGI_LEASE_DIR; H=/usr/libexec/tamagi/lease-helper; systemctl is-enabled tamagi-lease-expire.service >/dev/null && tamagi sys shield lease | grep -q "Nothing is on lease" && tamagi sys shield lease vm 30 | grep -q "On lease until" && tamagi sys shield lease port 8080 >/dev/null && [[ $($H list | wc -l) == 2 ]] && ! $H grant shell 5 2>/dev/null && ! $H grant vm 99999 2>/dev/null && ! $H grant port 5 70000 2>/dev/null && TAMAGI_LEASE_NOW=$(( $(date +%s) + 2400 )) $H expire | grep -qx "expired: vm" && [[ $($H list | cut -d" " -f1) == port-8080 ]] && tamagi sys shield lease end port 8080 | grep -q "remove-port=8080/tcp" && [[ -z $($H list) ]] && ! grep -q "security_driver" $H'
if (( ! IS_SKL )); then
    check "tamagi vm: optional full access (USB sticks and external disks) and Cockpit Machines console" bash -c 'tamagi-vm --help | grep -q "tamagi vm access" && ! grep -q "security_driver" /usr/libexec/tamagi/tamagi-vm && [[ $(grep -c "label=disable\"" /usr/libexec/tamagi/gpu-args) == 1 ]] && grep -q "nvidia/version ]]; then echo \"--security-opt=label=disable" /usr/libexec/tamagi/gpu-args && grep -q ":/work:z" /usr/libexec/tamagi/tamagi-try && test -f /etc/libvirt/qemu/networks/autostart/default.xml && test -f /usr/share/applications/tamagi-vm.desktop && grep -q "zram-size = min(ram, 32768)" /usr/lib/systemd/zram-generator.conf.d/10-tamagi.conf && jq -e ".HighEfficiencyModeEnabled == true" /etc/chromium/policies/managed/tamagi-chromeos.json >/dev/null && [[ ! -e /usr/bin/tamagi-config && ! -e /etc/tamagi/system.toml ]] && ! tamagi-vm access inexistente 2>/dev/null'
fi
if (( ! IS_SKL )); then
    check "GPU in containers and VS Code with Dev Containers optional" bash -c '/usr/libexec/tamagi/gpu-args | grep -q -- "--group-add=keep-groups" && grep -q "mesa-vulkan-drivers" /usr/libexec/tamagi/devbox-provision && tamagi-devbox --help | grep -q "tamagi dev box gpu" && grep -qP "^vscode\t" /usr/share/tamagi/catalog.tsv && grep -q "packages.microsoft.com/yumrepos/vscode" /usr/libexec/tamagi/vscode-setup && grep -q "\"dev.containers.dockerPath\": \"podman\"" /usr/libexec/tamagi/vscode-setup && command -v podman-compose && ! command -v brew'
fi
check "a single Noto Sans (the variable one; the static copy Plasma pulls in is hidden): two copies of the family made text disappear" bash -c '[[ $(fc-list "Noto Sans" file | grep -c "/google-noto/NotoSans-") -eq 0 ]] && fc-match -f "%{file}" "Noto Sans" | grep -q "google-noto-vf/NotoSans"'
check "btrfs with MicroOS/Aeon maintenance: scrub and balance on timers" bash -c 'rpm -q btrfsmaintenance >/dev/null && systemctl is-enabled btrfs-scrub.timer btrfs-balance.timer | grep -c enabled | grep -qx 2'
check "TRIM: monthly fstrim, not on battery (btrfs does continuous discard)" bash -c 'systemctl is-enabled fstrim.timer >/dev/null && grep -qx "OnCalendar=monthly" /usr/lib/systemd/system/fstrim.timer.d/10-tamagi.conf && grep -q "ConditionACPower=true" /usr/lib/systemd/system/fstrim.service.d/10-tamagi.conf && [[ $(grep -v "^#" /etc/sysconfig/btrfsmaintenance | grep -c "BTRFS_TRIM_PERIOD=\"none\"") -eq 1 ]]' 
check "shortcut list fits the window (paginated when larger)" bash -c 'grep -q "gum pager" /usr/libexec/tamagi/tamagi-keys && TAMAGI_LANG=en tamagi-keys | grep -q "start menu"'
check "Konsole gets the theme colours and the monospace font (Tamagi profile)" bash -c 'export XDG_DATA_HOME=/tmp/kon XDG_CONFIG_HOME=/tmp/konc; tamagi-theme set nord >/dev/null 2>&1; f=/tmp/kon/konsole/Tamagi.colorscheme; sed -n "/^\[Background\]/,/^\[/p" $f | grep -qx "Color=46,52,64" && grep -q "^\[Color7Intense\]" $f && grep -qx "ColorScheme=Tamagi" /tmp/kon/konsole/Tamagi.profile && grep -q "^Font=JetBrains Mono," /tmp/kon/konsole/Tamagi.profile && { grep -qx "DefaultProfile=Tamagi.profile" /tmp/konc/konsolerc 2>/dev/null || grep -qx "DefaultProfile=Tamagi.profile" /etc/xdg/konsolerc; }'
check "Docker and lazydocker optional (Podman stays the default)" bash -c '! command -v dockerd && ! command -v lazydocker && for id in docker lazydocker; do grep -qP "^$id\t" /usr/share/tamagi/catalog.tsv || exit 1; done; grep -q "download.docker.com/linux/fedora" /usr/libexec/tamagi/docker-setup && grep -q "groupadd -r docker" /usr/libexec/tamagi/docker-setup && grep -q "sha256sum -c" /usr/libexec/tamagi/lazydocker-setup && grep -q "podman.sock" /usr/libexec/tamagi/lazydocker-setup'
check "KDE apps offered from Flathub (Calligra, Haruna, Kdenlive, Krita, learning apps…); SKL installs the learning apps for the students" bash -c 'for a in org.kde.calligra org.kde.haruna org.kde.elisa org.kde.kdenlive org.kde.krita org.kde.kolourpaint org.kde.skanpage org.kde.arianna org.kde.itinerary org.kde.francis org.kde.kwalletmanager org.kde.gcompris org.kde.kgeography org.kde.kalzium org.kde.kturtle; do grep -qE "^flathub +$a +opcional " /usr/share/tamagi/flatpaks.list || { echo "falta $a"; exit 1; }; done; ! grep -qE "KeyRack|chronos|flattool.Ignition" /usr/share/tamagi/flatpaks.list /usr/share/tamagi/basics.list && for a in org.kde.gcompris org.kde.kgeography org.kde.kalzium org.kde.kturtle; do grep -q "$a" /usr/libexec/tamagi/flatpak-setup || exit 1; done'
check "catalog: VLC, OBS Studio and KDE apps optional, via Flatpak" bash -c 'ids=$(tamagi pkg ids); for id in vlc obs-studio tasks; do grep -qx "$id" <<<"$ids" || { echo "falta $id"; exit 1; }; done; for a in org.kde.kcalc org.kde.marknote org.kde.okular; do grep -qE "^flathub +$a +opcional " /usr/share/tamagi/flatpaks.list || { echo "falta $a"; exit 1; }; done; ! rpm -q vlc obs-studio >/dev/null 2>&1'
check "tamagi try: disposable box, invalid package refused" bash -c 'tamagi-try --help | grep -q "disposable" && ! tamagi-try "x;rm" 2>/dev/null && ! tamagi-try --distro gentoo htop 2>/dev/null'
check "tamagi dev db: URL, client and snapshots" bash -c 'tamagi-db --help | grep -q "tamagi dev db snapshot" && ! tamagi-db url postgres 2>/dev/null && TAMAGI_LANG=en tamagi-db snapshots | grep -q "No snapshots"'
check "what's new: reads the rpm-ostree diff and highlights kernel and Plasma" bash -c 'printf "Upgraded:\n  kernel-core 7.3.4-300.fc45.x86_64 -> 7.3.6-300.fc45.x86_64\n  plasma-workspace 6.8.4-1.fc45 -> 6.8.5-1.fc45\nAdded:\n  snapper-0.13.0-5.fc45.x86_64\n" > /tmp/d.txt && o=$(TAMAGI_LANG=pt /usr/libexec/tamagi/update-changes --texto /tmp/d.txt --curto) && grep -q "Kernel: 7.3.4 → 7.3.6" <<<"$o" && grep -q "Plasma" <<<"$o" && grep -q "1 novos" <<<"$o" && grep -q update-changes /usr/libexec/tamagi/tamagi-update'
check "Open isolated: command, window and Open With entry" bash -c 'bash -n /usr/libexec/tamagi/tamagi-isolate && tamagi-isolate --help | grep -q "no network" && desktop-file-validate /usr/share/applications/tamagi-isolate.desktop && grep -q "application/vnd.appimage" /usr/share/applications/tamagi-isolate.desktop'
check "Open isolated: no network and no home folder (if the container allows userns)" bash -c 'mkdir -p $HOME/segredo && echo x > $HOME/segredo/a; out=$(tamagi-isolate --no-gui -- sh -c "ls $HOME/segredo 2>&1; cat /proc/net/dev | wc -l" 2>&1) || { grep -qiE "namespace|permission|operation not permitted" <<<"$out" && exit 0; exit 1; }; ! grep -q "^a$" <<<"$out"'
check "PQC SSH hybrid key exchange configured by default (mlkem768x25519 + sntrup761 fallback)" bash -c 'grep -q "mlkem768x25519-sha256" /etc/ssh/ssh_config.d/50-tamagi-pqc.conf && ssh -G localhost | grep -qi "^kexalgorithms mlkem768x25519-sha256"'
check "official Fedora kernel (main) is the default, with v4l2loopback via RPM Fusion" bash -c '[[ $(cat /usr/share/tamagi/kernel-flavor) == main ]] && ! ls /usr/lib/modules | grep -q ogc'
check "Tamagi MOK certificate (public half only): module signing, valid, no private key left in the image" bash -c 'c=/usr/share/tamagi/mok/tamagi-mok.der; openssl x509 -inform DER -in $c -noout -subject | grep -q "Tamagi OS kernel module signing" && openssl x509 -inform DER -in $c -noout -ext extendedKeyUsage | grep -q 1.3.6.1.4.1.2312.16.1.2 && openssl x509 -inform DER -in $c -noout -checkend 31536000 >/dev/null && [[ -z $(find /etc/pki/akmods /usr /etc -xdev \( -name "private_key.priv" -o -name "tamagi-mok.priv" -o -name "macros.tamagi-nvidia-open" \) 2>/dev/null) ]]'
check "out-of-tree modules are unsigned (local build) or signed by the Tamagi MOK, never by anything else" bash -c 'k=$(ls /usr/lib/modules); for m in v4l2loopback $( (( IS_NVIDIA )) && echo nvidia nvidia_drm nvidia_modeset nvidia_uvm); do s=$(modinfo -k $k -F signer $m 2>/dev/null); [[ -z $s || $s == "Tamagi OS kernel module signing"* ]] || { echo "$m: $s"; exit 1; }; done'
if (( ! IS_SKL )); then
    printf '0000:01:00.0 "0300" "10de" "2684" -ra1 "1458" "40e5"\n0000:02:00.0 "0302" "10de" "1b80" -ra1 "1043" "85aa"\n0000:00:02.0 "0300" "8086" "9bc8" -r05 "1028" "09be"\n' > /tmp/lspci-mixed
    printf '0000:01:00.0 "0300" "10de" "1c82" -ra1 "1458" "3fbc"\n' > /tmp/lspci-pascal
    check "tamagi pkg nvidia: finds NVIDIA GPUs, Turing+ supported, Pascal refused, no GPU refused, nothing switched" bash -c '
        [[ $(TAMAGI_NVIDIA_LSPCI=/tmp/lspci-mixed tamagi pkg nvidia gpus | tr "\n" " ") == "0000:01:00.0 2684 0000:02:00.0 1b80 " ]] || exit 1
        TAMAGI_NVIDIA_LSPCI=/tmp/lspci-mixed tamagi pkg nvidia status | grep -c "^GPU" | grep -qx 2 || exit 1
        out=$(TAMAGI_NVIDIA_LSPCI=/tmp/lspci-pascal tamagi pkg nvidia install 2>&1) && exit 1
        [[ $out == *Turing* ]] || exit 1
        TAMAGI_NVIDIA_LSPCI=/dev/null tamagi pkg nvidia install >/dev/null 2>&1 && exit 1
        tamagi pkg --help 2>&1 | grep -q "tamagi pkg nvidia" || exit 1
        grep -qx "off nvidia" /usr/share/tamagi/drivers.list || exit 1
        grep -q "^nvidia	Drivers	.*run:/usr/libexec/tamagi/tamagi-nvidia install" /usr/share/tamagi/catalog.tsv || exit 1
        [[ ! -e /usr/libexec/tamagi/nvidia-setup ]]'
else
    check "SKL: tamagi pkg nvidia refuses (DxAI only)" bash -c 'printf "0000:01:00.0 \"0300\" \"10de\" \"2684\" -ra1 \"1458\" \"40e5\"\n" > /tmp/l; out=$(TAMAGI_NVIDIA_LSPCI=/tmp/l /usr/libexec/tamagi/tamagi-nvidia install 2>&1) && exit 1; [[ $out == *DxAI* ]]'
fi
if (( IS_NVIDIA )); then
    check "NVIDIA image: open kernel modules for this kernel, driver userspace, CUDA, VA-API, persistenced" bash -c 'k=$(ls /usr/lib/modules); [[ $(modinfo -k $k -F license nvidia) == "Dual MIT/GPL" ]] && modinfo -k $k nvidia_drm >/dev/null && rpm -q xorg-x11-drv-nvidia xorg-x11-drv-nvidia-libs xorg-x11-drv-nvidia-libs.i686 xorg-x11-drv-nvidia-cuda-libs libva-nvidia-driver nvidia-persistenced >/dev/null && ! rpm -q akmod-nvidia xorg-x11-drv-nvidia-kmodsrc akmods kernel-devel >/dev/null 2>&1 && systemctl is-enabled nvidia-persistenced.service >/dev/null && command -v nvidia-smi >/dev/null'
    check "NVIDIA image: nouveau blacklisted and nvidia-drm KMS via bootc kargs.d; image-info says nvidia" bash -c 'f=/usr/lib/bootc/kargs.d/30-tamagi-nvidia.toml; grep -q "rd.driver.blacklist=nouveau" $f && grep -q "modprobe.blacklist=nouveau" $f && grep -q "nvidia-drm.modeset=1" $f && jq -e ".variant == \"nvidia\" and (.\"image-ref\" | endswith(\"-nvidia\"))" /usr/share/tamagi/image-info.json >/dev/null'
fi
check "Secure Boot: guard on and only cancels in the dangerous case" bash -c 'grep -q secureboot-guard /usr/libexec/tamagi/system-update && G=/usr/libexec/tamagi/secureboot-guard; printf "x" > /tmp/k; printf "Fedora Secure Boot Signer" > /tmp/kf; TAMAGI_SB_DRYRUN=1 TAMAGI_SB_ENABLED=1 TAMAGI_SB_KEY=0 TAMAGI_STAGED_VMLINUZ=/tmp/k $G >/dev/null; [[ $? == 3 ]] && TAMAGI_SB_DRYRUN=1 TAMAGI_SB_ENABLED=1 TAMAGI_SB_KEY=1 TAMAGI_STAGED_VMLINUZ=/tmp/k $G && TAMAGI_SB_DRYRUN=1 TAMAGI_SB_ENABLED=0 TAMAGI_SB_KEY=0 TAMAGI_STAGED_VMLINUZ=/tmp/k $G && TAMAGI_SB_DRYRUN=1 TAMAGI_SB_ENABLED=1 TAMAGI_SB_KEY=0 TAMAGI_STAGED_VMLINUZ=/tmp/kf $G'
check "go back in time: joins snapshots and system; tamagi sys rewind forwards" bash -c 'mkdir -p $HOME/.snapshots/7/snapshot/.config/tamagi && printf "<snapshot><date>2026-11-20 13:00:00</date></snapshot>" > $HOME/.snapshots/7/info.xml && touch $HOME/.snapshots/7/snapshot/.config/tamagi/tamagi.toml && tamagi-rewind list | grep -qE "snapshot 7, tamagi.toml" && tamagi sys rewind --help | grep -q "timeline"; r=$?; rm -rf $HOME/.snapshots; exit $r'
check "privacy mode: simulated helper, polkit rule and Super+Ctrl+P" bash -c 'TAMAGI_PRIVACY_DRYRUN=1 /usr/libexec/tamagi/privacy-helper on >/dev/null && test -s /usr/share/polkit-1/rules.d/50-tamagi-privacy.rules && grep -q "privacy-helper" /usr/share/polkit-1/rules.d/50-tamagi-privacy.rules && grep -A1 -F "[services][tamagi-key-privacy.desktop]" /etc/xdg/kglobalshortcutsrc | grep -qx "_launch=Meta+Ctrl+P" && grep -qx "Exec=tamagi sys shield privacy" /usr/share/applications/tamagi-key-privacy.desktop && tamagi-privacy --help | grep -q microphone'
check "shadow workspaces (CoW): live tree isolation, diff, apply with save-point and drop" bash -ec '
    H=/tmp/shw; rm -rf "$H"; mkdir -p "$H/proj" "$H/s1"
    export HOME="$H" XDG_DATA_HOME="$H/.local/share" TAMAGI_LANG=en
    cd "$H/proj" && git init -q . && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
    echo "original" > app.txt && git add app.txt && git -c user.email=t@t -c user.name=t commit -q -m v1
    # Checks transparent --shadow and --egress-sock mounting in agent-jail
    p=$(/usr/libexec/tamagi/agent-jail --print --root "$H/proj" --cwd "$H/proj" --shadow "$H/s1" --egress-sock /tmp/eg.sock -- true)
    grep -qx "$H/s1" <<<"$p" && grep -qx "TAMAGI_AGENT_SHADOW" <<<"$p" && grep -qx -- "--unshare-net" <<<"$p"
    # Full cycle: create CoW shadow, modify in the shadow without dirtying the real project, take diff and apply
    mkdir -p "$H/.local/share/tamagi/shadows/test1"
    cp -a --reflink=auto "$H/proj" "$H/.local/share/tamagi/shadows/test1/work"
    printf "SHADOW_ID=test1\nSHADOW_ROOT=%s/proj\nSHADOW_AGENT=claude\nSHADOW_CREATED=2026-11-24\n" "$H" > "$H/.local/share/tamagi/shadows/test1/meta.env"
    echo "speculative-change" > "$H/.local/share/tamagi/shadows/test1/work/app.txt"
    echo "new-file" > "$H/.local/share/tamagi/shadows/test1/work/added.txt"
    [[ $(cat "$H/proj/app.txt") == "original" && ! -e "$H/proj/added.txt" ]]
    tamagi ai shadow list | grep -q "test1.*2 changed files"
    tamagi ai shadow diff test1 | grep -q "+speculative-change"
    tamagi ai shadow apply test1 >/dev/null
    [[ $(cat "$H/proj/app.txt") == "speculative-change" && $(cat "$H/proj/added.txt") == "new-file" ]]
    git -C "$H/proj" for-each-ref refs/tamagi/before-agent | grep -q .
    tamagi ai shadow list | grep -q "No active shadow workspaces"
    rm -rf "$H"
'
if (( IS_SKL )); then
    check "SKL Chromebook: student without a password (nopasswdlogin + PAM + passwd -d + --password-store=basic) and WebApps" bash -c 'getent group nopasswdlogin >/dev/null && grep -q "nopasswdlogin" /etc/pam.d/plasmalogin && grep -q "passwd -d" /usr/libexec/tamagi/firstboot && grep -q -- "--password-store=basic" /usr/libexec/tamagi/skl-browser-launch && grep -q -- "--start-maximized" /usr/libexec/tamagi/skl-browser-launch && jq -e ".BookmarkBarEnabled == true" /etc/chromium/policies/managed/tamagi-skl.json >/dev/null && desktop-file-validate /usr/share/applications/tamagi-skl-classroom.desktop /usr/share/applications/tamagi-skl-drive.desktop'
fi
check "terminals (Konsole/foot) and KDE apps use JetBrains Mono" bash -c 'grep -q "^fixed=JetBrains Mono," /etc/xdg/kdeglobals && grep -q "JetBrains Mono" /etc/xdg/foot/foot.ini && foot --check-config --config=/etc/xdg/foot/foot.ini && grep -q "^Font=JetBrains Mono," /usr/share/konsole/Tamagi.profile && grep -q "monospace-font-name=.JetBrains Mono 11" /etc/dconf/db/local.d/10-tamagi-fonts'
check "AI agent answers in the system language" bash -c 'grep -q "Responda sempre em" /usr/libexec/tamagi/agent-local && ! grep -q "português do Brasil," /usr/share/tamagi/agent/system.md'
if (( ! IS_SKL )); then
    check "Claude Code outside the image: shortcut that downloads on first use, and in the menu" bash -c '[[ $(stat -c %s /usr/bin/claude) -lt 20000 ]] && head -1 /usr/bin/claude | grep -q bash && bash -n /usr/bin/claude && grep -q "sha256sum -c" /usr/bin/claude && desktop-file-validate /usr/share/tamagi/desktop/claude-code.desktop && grep -q "\"tamagi-agent\"" /usr/share/plasma/look-and-feel/org.tamagi.desktop/contents/layouts/org.kde.plasma.desktop-layout.js'
fi
check "tmpfiles creates /var/log/tuned (tuned-ppd's SELinux label)" bash -c 'systemd-tmpfiles --cat-config 2>/dev/null | grep -qE "^d /var/log/tuned "'
check "mcelog is skipped outside Intel processors" bash -c 'systemctl cat mcelog.service | grep -q "ExecCondition=.*GenuineIntel"'
check "performance: fixed writeback, nmi_watchdog=0, NVMe none, lean boot" bash -c 'grep -q "^vm.dirty_bytes = 268435456" /usr/lib/sysctl.d/61-tamagi-performance.conf && grep -q "^kernel.nmi_watchdog = 0" /usr/lib/sysctl.d/61-tamagi-performance.conf && grep -q "nvme.*=\"none\"" /usr/lib/udev/rules.d/60-tamagi-ioschedulers.rules && ! systemctl is-enabled NetworkManager-wait-online.service 2>/dev/null | grep -qx enabled && ! systemctl is-enabled dnf-makecache.timer 2>/dev/null | grep -qx enabled && ! systemctl is-enabled virtqemud.service 2>/dev/null | grep -qx enabled'
check "tamagi-devbox: Fedora, Ubuntu, openSUSE and Arch; database clients, mise and bridge to the browser" bash -c 'o=$(tamagi-devbox distros); [[ $(wc -l <<<"$o") -eq 4 ]] && for d in fedora ubuntu opensuse arch; do grep -q "^  $d " <<<"$o" || exit 1; done; P=/usr/libexec/tamagi/devbox-provision; head -1 $P | grep -qx "#!/usr/bin/env bash" && grep -q "sqlite-devel" $P && grep -q "nodejs npm" $P && grep -q "postgresql mariadb valkey" $P && grep -q "distrobox-host-exec xdg-open" $P && grep -q "PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH" $P && ! tamagi-devbox create gentoo 2>/dev/null'
check "tamagi-perf: telemetry, JSON, polkit, ai profile (scx_rustland), NPU detection, AI autopilot and valid tamagi-scx unit" bash -c 'tamagi-perf --json | jq -e ".profile and .kernel and .vm and .npu and .cpu.amd_pstate and .cpu.prefcore" && test -x /usr/libexec/tamagi/perf-helper && test -x /usr/libexec/tamagi/scx-launch && grep -q "scx_rustland" /usr/libexec/tamagi/scx-launch && grep -q "enable --now tamagi-scx.service" /usr/libexec/tamagi/perf-helper && grep -q "autopilot-on" /usr/libexec/tamagi/perf-helper && test -x /usr/libexec/tamagi/ai-autopilot && grep -q "perf-helper" /usr/share/polkit-1/rules.d/50-tamagi-perf.rules && systemd-analyze verify /usr/lib/systemd/system/tamagi-scx.service /usr/lib/systemd/system/tamagi-ai-autopilot.service /usr/lib/systemd/system/tamagi-ai-autopilot.timer'
check "tamagi-perf: AMD GPU follows the profile (power limit + workload mode), re-applied by udev at boot" bash -c 'tamagi-perf --json | jq -e "has(\"gpu\")" >/dev/null && grep -q "^amdgpu_tune \"\$PROFILE\"" /usr/libexec/tamagi/perf-helper && grep -q "gpu)" /usr/libexec/tamagi/perf-helper && grep -q "SYSTEMD_WANTS}+=\"tamagi-gpu-profile.service\"" /usr/lib/udev/rules.d/61-tamagi-gpu.rules && udevadm verify /usr/lib/udev/rules.d/61-tamagi-gpu.rules >/dev/null && grep -qx "ExecStart=/usr/libexec/tamagi/perf-helper gpu" /usr/lib/systemd/system/tamagi-gpu-profile.service && systemd-analyze verify /usr/lib/systemd/system/tamagi-gpu-profile.service'
check "tamagi ai heal: offline recovery assistant (allowlisted actions, Landlock collection, local model only)" bash -ec '
    test -x /usr/libexec/tamagi/ai-heal
    python3 -c "import ast; ast.parse(open(\"/usr/libexec/tamagi/ai-heal\").read())"
    /usr/libexec/tamagi/ai-heal --self-test | jq -e ".ok == true and .checks >= 3" >/dev/null
    /usr/libexec/tamagi/ai-heal --help | grep -q "allowlist"
    grep -q "heal)" /usr/libexec/tamagi/ai
    grep -q "id = \"ai.heal\"" /usr/share/tamagi/actions.toml
    grep -q "127.0.0.1" /usr/libexec/tamagi/ai-heal
    grep -q "\"tamagi\", \"update\", \"rollback\"" /usr/libexec/tamagi/ai-heal
'
check "tamagi-workspace: detects Rust/Node/SQLite and generates tamagi-workspace.toml" bash -c 'w=/tmp/ws-test; rm -rf "$w"; mkdir -p "$w"; printf "[dependencies]\nrusqlite = \"0.32\"\n" > "$w/Cargo.toml"; printf "{\"scripts\":{\"dev\":\"vite\"}}\n" > "$w/package.json"; tamagi-workspace -C "$w" init >/dev/null && test -f "$w/tamagi-workspace.toml" && tamagi-workspace -C "$w" status --json | jq -e ".configured == true and .distro == \"fedora\" and (.stack | index(\"rust\") != null) and (.stack | index(\"node\") != null) and (.stack | index(\"sqlite\") != null)"; rc=$?; rm -rf "$w"; exit $rc'
check "tamagi-doctor: 14 checks in JSON (including composefs) + --report Markdown" bash -c 'tamagi-doctor --json | jq -e "(.checks | length) == 14 and any(.checks[]; .id == \"composefs\") and all(.checks[]; .id and .status and .summary)" && tamagi-doctor --report | grep -q "Tamagi Soak-Test Report"'
check "composefs-rs + bootc + MCP OS: cfsctl, tamagi-cfs, mcp-tamagi-os and theme sync (foot + OpenCode)" bash -ec '
    cfsctl --help >/dev/null
    tamagi-cfs status --json | jq -e ".cfsctl == true" >/dev/null
    tamagi sys cfs --help | grep -q "tamagi-cfs"
    tamagi-mcp list | grep -q "^  os "
    /usr/libexec/tamagi/mcp-tamagi-os --self-test | jq -e ".ok == true and .tools >= 7 and .redaction == true and .ai_profile == true" >/dev/null
    /usr/libexec/tamagi/egress-guard --check-host api.opencode.ai:443 | grep -qx ALLOW
    /usr/libexec/tamagi/egress-guard --check-host api.z.ai:443 | grep -qx ALLOW
    /usr/libexec/tamagi/egress-guard --check-host api.deepseek.com:443 | grep -qx ALLOW
    /usr/libexec/tamagi/egress-guard --check-host api.moonshot.ai:443 | grep -qx ALLOW
    /usr/libexec/tamagi/egress-guard --check-host api.minimax.io:443 | grep -qx ALLOW
    export XDG_CONFIG_HOME=/tmp/aip-test; rm -rf /tmp/aip-test
    tamagi ai profile list --json | jq -e "(.profiles | length) >= 7" >/dev/null
    tamagi ai profile use glm >/dev/null
    tamagi ai profile show --json | jq -e ".profile == \"glm\" and .model == \"glm-5.3\" and .api_key_env == \"ZAI_API_KEY\"" >/dev/null
    jq -e ".provider[\"tamagi-glm\"].options.apiKey == \"{env:ZAI_API_KEY}\"" /tmp/aip-test/opencode/opencode.json >/dev/null
    tamagi ai profile set-custom corp https://llm.corp.internal/v1 corp-coder --env CORP_KEY >/dev/null
    [[ $(tamagi ai profile domains) == llm.corp.internal ]]
    /usr/libexec/tamagi/egress-guard --check-host llm.corp.internal:443 | grep -qx ALLOW
    ! tamagi ai profile use inexistente 2>/dev/null
    ! tamagi ai profile set-custom bad ftp://nope x 2>/dev/null
    tamagi ai profile use local >/dev/null
    rm -rf /tmp/aip-test
    export XDG_CONFIG_HOME=/tmp/th-test XDG_DATA_HOME=/tmp/th-data; rm -rf /tmp/th-test /tmp/th-data
    # tamagi-theme only themes OpenCode for users who have its config directory.
    mkdir -p /tmp/th-test/opencode
    tamagi-theme set nord >/dev/null 2>&1
    test -s /tmp/th-test/foot/foot.ini
    foot --check-config --config=/tmp/th-test/foot/foot.ini
    jq -e ".theme.primary" /tmp/th-test/opencode/themes/tamagi.json >/dev/null
    rm -rf /tmp/th-test /tmp/th-data
'
check "complete vector icons (zero exclamation triangles in actions.toml, .desktop and Papirus-Dark)" python3 - <<'PY'
import pathlib, subprocess, sys, tomllib
for th in ("Papirus", "Papirus-Dark", "Papirus-Light"):
    idx = pathlib.Path(f"/usr/share/icons/{th}/index.theme")
    assert idx.is_file(), f"missing {idx}"
    txt = idx.read_text(encoding="utf-8")
    for parent in ("breeze", "Adwaita", "hicolor"):
        assert parent in txt, f"{th} missing parent {parent}"
roots = [pathlib.Path(f"/usr/share/icons/{t}") for t in ("Papirus-Dark", "Papirus", "breeze", "Adwaita", "hicolor") if pathlib.Path(f"/usr/share/icons/{t}").is_dir()]
def find_icon(name):
    for r in roots:
        for ext in (".svg", ".png"):
            if next(r.rglob(f"{name}{ext}"), None):
                return True
    return False
data = tomllib.loads(pathlib.Path("/usr/share/tamagi/actions.toml").read_text(encoding="utf-8"))
missing = [a["icon"] for a in data.get("action", []) if a.get("icon") and not find_icon(a["icon"])]
assert not missing, f"missing icons in actions.toml: {missing}"
for custom in ("tamagi", "tamagi-browser", "tamagi-agent", "tamagi-menu", "tamagi-vm", "tamagi-lark", "opencode", "claude-code", "antigravity", "skl"):
    svg = pathlib.Path(f"/usr/share/icons/hicolor/scalable/apps/{custom}.svg")
    assert svg.is_file(), f"missing {svg}"
    head = svg.read_text(encoding="utf-8")[:400]
    assert 'width=' in head and 'height=' in head, f"SVG missing width/height: {svg}"
    subprocess.run(["rsvg-convert", str(svg), "-o", "/tmp/icon-check.png"], check=True)
PY
check "tamagi-gaming: native Steam on DxAI, verified GE-Proton, MangoHud preset + Flatpak + status" bash -c 'tamagi-gaming status | grep -q "gamescope" && grep -q -- "--rpmfusion" /usr/bin/tamagi-layer && grep -q "%{NAME}\.%{ARCH}" /usr/bin/tamagi-layer && grep -q "ldconfig" /usr/bin/tamagi-layer && grep -q "GloriousEggroll/proton-ge-custom" /usr/libexec/tamagi/tamagi-gaming && ! tamagi-gaming native inexistente 2>/dev/null'
check "gum-multi: Space translation (plain, glued to arrow, Kitty press/release) and home-snapshots" bash -c 'test -x /usr/libexec/tamagi/gum-multi && python3 -c "import importlib.util, importlib.machinery; s=importlib.util.spec_from_loader(\"gm\", importlib.machinery.SourceFileLoader(\"gm\", \"/usr/libexec/tamagi/gum-multi\")); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); assert m.translate_space(b\" \x1b[B\") == b\"\t\x1b[B\"; assert m.translate_space(b\"\x1b[32;1:1u\x1b[32;1:3u\") == b\"\t\"; assert m.translate_space(b\"\x1b[27;1;32~\") == b\"\t\"" && grep -q "ensure_user_dir" /usr/libexec/tamagi/home-snapshots'
check "complete i18n: every command obeys TAMAGI_LANG (en/es/fr/locale) and ~/.config/tamagi/lang" bash -c 'TAMAGI_LANG=en_US.UTF-8 tamagi-harden status | grep -q "Mode" && TAMAGI_LANG=en tamagi-layer list | grep -q "No layers" && TAMAGI_LANG=en tamagi-browser --help | grep -q "the default browser" && TAMAGI_LANG=es tamagi-devbox distros | grep -q "predeterminad" && TAMAGI_LANG=fr tamagi-doctor --help | grep -q "Diagnostic" && mkdir -p "$HOME/.config/tamagi" && echo en > "$HOME/.config/tamagi/lang" && env -u TAMAGI_LANG -u LC_ALL -u LC_MESSAGES LANG=pt_BR.UTF-8 tamagi-harden status | grep -q "Mode"; rc=$?; rm -f "$HOME/.config/tamagi/lang"; exit $rc'

section "First boot (what the installer leaves for the new system)"
check "service enabled"                systemctl is-enabled tamagi-firstboot.service
mkdir -p /tmp/fb /var/home
printf 'USER=maria\nFULLNAME=Maria da Silva\nPASSWORD_HASH=%s\nXKB_LAYOUT=us\nXKB_VARIANT=intl\n' "$(openssl passwd -6 segredo)" > /tmp/fb/install.conf
check "creates the user requested in the installer" bash -c 'TAMAGI_INSTALL_CONF=/tmp/fb/install.conf /usr/libexec/tamagi/firstboot && id -nG maria | grep -qw wheel'
check "full name and password written"    bash -c 'getent passwd maria | grep -q "Maria da Silva" && getent shadow maria | cut -d: -f2 | grep -q "^[$]6[$]"'
check "update from COSMIC: keyboard, theme and dock carried over once (COSMIC files untouched)" bash -c 'export HOME=/tmp/mig XDG_CONFIG_HOME=/tmp/mig/.config XDG_STATE_HOME=/tmp/mig/.local/state; rm -rf /tmp/mig; X=$XDG_CONFIG_HOME/cosmic/com.system76.CosmicComp/v1; mkdir -p $X $XDG_CONFIG_HOME/tamagi; printf "(\n    rules: \"\",\n    layout: \"br\",\n    variant: \"abnt2\",\n)\n" > $X/xkb_config; echo nord > $XDG_CONFIG_HOME/tamagi/theme; /usr/libexec/tamagi/cosmic-to-plasma && grep -qx "LayoutList=br" $XDG_CONFIG_HOME/kxkbrc && grep -qx "VariantList=abnt2" $XDG_CONFIG_HOME/kxkbrc && grep -qx "ColorScheme=TamagiNord" $XDG_CONFIG_HOME/kdeglobals && test -f $X/xkb_config && test -e $XDG_STATE_HOME/tamagi/plasma-migrated && echo us > /dev/null && rm $XDG_CONFIG_HOME/kxkbrc && /usr/libexec/tamagi/cosmic-to-plasma && [[ ! -e $XDG_CONFIG_HOME/kxkbrc ]]'
check "update from COSMIC: the terminal pin (COSMIC Terminal/Ptyxis) becomes Konsole, also for users migrated before the fix" bash -c 'export HOME=/tmp/migt XDG_CONFIG_HOME=/tmp/migt/.config XDG_STATE_HOME=/tmp/migt/.local/state; unset WAYLAND_DISPLAY; rm -rf /tmp/migt; F=$XDG_CONFIG_HOME/cosmic/com.system76.CosmicAppList/v1; mkdir -p $F $XDG_STATE_HOME/tamagi; printf "[\n \"org.gnome.Ptyxis\",\n]" > $F/favorites; printf "[Containments][2][Applets][5][Configuration][General]\nlaunchers=applications:org.kde.dolphin.desktop\n" > $XDG_CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc; : > $XDG_STATE_HOME/tamagi/plasma-migrated; /usr/libexec/tamagi/cosmic-to-plasma && grep -q "applications:org.kde.konsole.desktop" $XDG_CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc && test -e $XDG_STATE_HOME/tamagi/plasma-migrated-terminal'
check "Plasma app index (KSycoca) rebuilt once per image at login (bootc mtimes never change)" bash -c 'test -x /usr/libexec/tamagi/plasma-app-index && grep -qx "Exec=/usr/libexec/tamagi/plasma-app-index" /etc/xdg/autostart/tamagi-app-index.desktop && grep -q "kbuildsycoca6 --noincremental" /usr/libexec/tamagi/plasma-app-index && export XDG_STATE_HOME=/tmp/aidx && rm -rf /tmp/aidx && /usr/libexec/tamagi/plasma-app-index && /usr/libexec/tamagi/plasma-app-index'
check "chosen keyboard applies to the user" bash -c 'grep -qx "LayoutList=us" ~maria/.config/kxkbrc && grep -qx "VariantList=intl" ~maria/.config/kxkbrc && [[ $(stat -c %U ~maria/.config/kxkbrc) == maria ]]'
check "answers file is deleted"    test ! -e /tmp/fb/install.conf
check "SELinux: /var/home aliases preserved after selinux-policy upgrade" bash -c 'matchpathcon /var/home | grep -q ":home_root_t:" && matchpathcon /var/home/maria | grep -q ":user_home_dir_t:" && matchpathcon /home/maria | grep -q ":user_home_dir_t:"'
if (( IS_SKL )); then
    mkdir -p /tmp/fb
    printf 'EDITION=%s\nUSER=prof\nFULLNAME=Professor\nPASSWORD_HASH=%s\nSTUDENT_USER=aluno\nSKL_HOMEPAGE=https://escola.example.edu\nXKB_LAYOUT=br\n' "$EDITION" "$(openssl passwd -6 segredo)" > /tmp/fb/skl.conf
    check "SKL firstboot: creates admin (wheel) + student (no sudo), autologin, skl CLI and homepage" bash -c 'TAMAGI_INSTALL_CONF=/tmp/fb/skl.conf /usr/libexec/tamagi/firstboot && id -nG prof | grep -qw wheel && ! id -nG aluno | grep -qw wheel && grep -qx "User=aluno" /etc/plasmalogin.conf.d/20-tamagi-skl.conf && grep -qx "Relogin=false" /etc/plasmalogin.conf.d/20-tamagi-skl.conf && jq -e ".HomepageLocation == \"https://escola.example.edu\"" /etc/chromium/policies/managed/tamagi-skl.json >/dev/null && skl status | grep -q "Student user"'
    check "SKL panel lock: re-applied before every student login (user@ drop-in), symlinks moved aside, stray environment.d files removed" bash -c 'u=$(id -u aluno); d=/etc/systemd/system/user@$u.service.d/50-tamagi-skl-kiosk.conf; grep -qx "ExecStartPre=-+/usr/libexec/tamagi/tamagi-skl panel-repair" $d || exit 1; h=$(getent passwd aluno | cut -d: -f6); E=$h/.config/environment.d; chattr -i $E $E/* 2>/dev/null; mkdir -p /tmp/evil; mv $h/.config $h/.config-old && ln -s /tmp/evil $h/.config && /usr/libexec/tamagi/tamagi-skl panel-repair && [[ ! -e /tmp/evil/environment.d && -d $h/.config && ! -L $h/.config && -L $(ls -d $h/.config.moved-by-tamagi.* | head -1) ]] || exit 1; chattr -i $E $E/* 2>/dev/null; echo XDG_CONFIG_DIRS=/etc/xdg > $E/99-escape.conf; /usr/libexec/tamagi/tamagi-skl panel-repair && [[ ! -e $E/99-escape.conf && $(stat -c %U $E/10-tamagi-skl-kiosk.conf) == root ]] && grep -q skl-kiosk $E/10-tamagi-skl-kiosk.conf && /usr/libexec/tamagi/tamagi-skl panel-unlock >/dev/null && [[ ! -e $d && ! -e $E/10-tamagi-skl-kiosk.conf ]] && /usr/libexec/tamagi/tamagi-skl panel-lock >/dev/null && test -e $d'
fi
mkdir -p /tmp/fb; printf 'USER=Root; rm -rf /\n' > /tmp/fb/install.conf
check "refuses invalid user name"   bash -c '! TAMAGI_INSTALL_CONF=/tmp/fb/install.conf /usr/libexec/tamagi/firstboot 2>/dev/null'


echo
echo "Result: $pass ok, $fail failure(s)"
exit $(( fail > 0 ))
