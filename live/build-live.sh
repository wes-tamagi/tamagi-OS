#!/usr/bin/bash
# Turns the Tamagi image into the live environment of the install media.
# Runs inside the build (live/Containerfile). The live environment is the
# system itself, with: the installer (tamagi-welcome --install, the same
# libcosmic window as the first login), an initramfs that knows how to boot
# from an ISO, and a passwordless "live" user that logs straight into Plasma.
set -euo pipefail

CTX=/ctx/live

# ── Media-only packages: dracut-live (boot from the ISO), xorriso and mtools
#    (the ISO generator runs inside this same image) ──
dnf5 -y install --setopt=install_weak_deps=False dracut-live xorriso mtools
command -v tamagi-welcome >/dev/null || { echo "the installer window (tamagi-welcome) is not in the image" >&2; exit 1; }

# ── Live session files ──────────────────────────────────────────────────
cp -a "$CTX/files/." /
chmod 755 /usr/libexec/tamagi-install /usr/libexec/tamagi-autoinstall /usr/libexec/tamagi-installer-launch /usr/libexec/tamagi-installer-session /usr/libexec/tamagi-verify-media /usr/libexec/tamagi-detect-home
desktop-file-validate /usr/share/applications/tamagi-installer.desktop
# A session file (DesktopNames, like Plasma's own) is not an app entry: check its Exec only.
grep -qx "Exec=/usr/libexec/tamagi-installer-session" /usr/share/wayland-sessions/tamagi-installer.desktop
cat > /etc/tamagi-live.conf <<CONF
# Where the installer takes the system from and where the installed system looks.
PAYLOAD_DIR=/run/initramfs/live/tamagi-oci
TARGET_IMGREF=${TARGET_IMGREF:-}
SKL_TARGET_IMGREF=${SKL_TARGET_IMGREF:-}
CONF
# "We are on the media" marker: the first-login assistant does not appear here.
echo 'f /run/tamagi-live 0644 root root -' > /usr/lib/tmpfiles.d/tamagi-live.conf
systemctl enable tamagi-autoinstall.service

# ── Live user: no password, logs straight into the installer session ────
useradd --create-home --comment "Tamagi Live" --groups wheel live
passwd -d live >/dev/null
echo 'live ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/tamagi-live
chmod 440 /etc/sudoers.d/tamagi-live
install -Dm644 /dev/stdin /etc/plasmalogin.conf.d/10-tamagi-live.conf <<'INI'
# Install media: the installer alone in KWin (tamagi-installer-session);
# closing it opens Plasma.
[Autologin]
User=live
Session=tamagi-installer
INI
# The live session (panel, installer window) in English with a US keyboard,
# Tamagi's default language; the installer asks for the language right at the
# start and the installed system gets whatever is chosen.
if [ "$(cat /usr/share/tamagi/default-lang 2>/dev/null)" = pt ]; then
    echo 'LANG=pt_BR.UTF-8' > /etc/locale.conf
    echo 'KEYMAP=br-abnt2' > /etc/vconsole.conf
else
    echo 'LANG=en_US.UTF-8' > /etc/locale.conf
    echo 'KEYMAP=us' > /etc/vconsole.conf
fi
# On the media, Tamagi's first-login assistant does not appear.
install -d -o live -g live /var/home/live/.config /var/home/live/.config/tamagi
touch /var/home/live/.config/tamagi/firstrun-done
chown -R live:live /var/home/live

# ── Services that only make sense on the installed system ───────────────
# On the live media (USB stick + squashfs), rebuilding caches at boot time
# (ldconfig, hwdb, journal catalog, appstream, mandb) or starting host sockets
# (VMs, Cockpit, printing, Snapper) competes for random reads on the USB stick
# and stalls sysinit.target. The caches are pre-generated here at build time.
systemctl disable \
    tamagi-flatpak-setup.service tamagi-firstboot.service tamagi-combustion.service \
    tamagi-layer-rebuild.service tamagi-layer-units.service \
    cockpit.socket virtqemud.socket virtnetworkd.socket virtstoraged.socket \
    virtnodedevd.socket virtsecretd.socket virtinterfaced.socket virtnwfilterd.socket \
    virtlogd.socket virtlockd.socket virtproxyd.socket \
    cups.socket cups.path avahi-daemon.socket avahi-daemon.service \
    iscsid.socket iscsiuio.socket \
    snapper-timeline.timer snapper-cleanup.timer \
    btrfs-scrub.timer btrfs-balance.timer fstrim.timer 2>/dev/null || true

systemctl mask \
    ldconfig.service systemd-hwdb-update.service systemd-journal-catalog-update.service \
    systemd-update-done.service \
    fedora-atomic-desktop-appstream-cache-refresh.service \
    fedora-atomic-desktop-mandb-update.service \
    plymouth-start.service plymouth-read-write.service \
    plymouth-quit.service plymouth-quit-wait.service \
    rpm-ostreed-automatic.timer rpm-ostreed-automatic.service \
    bootc-fetch-apply-updates.timer bootloader-update.service \
    ostree-remount.service systemd-remount-fs.service \
    tamagi-boot-check.service tamagi-tpm-seal.service \
    tamagi-home-snapshots.service tamagi-lease-expire.service \
    tamagi-flatpak-cleanup.service tamagi-loader-conf.service \
    tamagi-system-status.service tamagi-system-update.timer tamagi-system-update.service \
    systemd-sysext.service \
    lvm2-monitor.service lvm-devices-import.service lvm-devices-import.path \
    raid-check.timer 2>/dev/null || true
# The screen does not turn off and the computer does not suspend mid-install.
install -Dm644 /dev/stdin /etc/xdg/powerdevilrc <<'INI'
[AC][Display]
TurnOffDisplayWhenIdle=false
DimDisplayWhenIdle=false

[AC][SuspendAndShutdown]
AutoSuspendAction=0

[Battery][Display]
TurnOffDisplayWhenIdle=false
DimDisplayWhenIdle=false

[Battery][SuspendAndShutdown]
AutoSuspendAction=0
INI
install -Dm644 /dev/stdin /etc/xdg/kscreenlockerrc <<'INI'
[Daemon]
Autolock=false
LockOnResume=false
INI

# ── Live initramfs: lean (without the installed-system modules that balloon to
#    270+ MB and slow down dracut-initqueue on USB 2.0 sticks) and with explicit
#    USB/live drivers to find the ISO and mount the squashfs with overlay ────
kver=$(ls /usr/lib/modules | head -1)
dracut --force --no-hostonly --reproducible --zstd \
    --add "dmsquash-live pollcdrom" \
    --add-drivers "usb-storage uas sd_mod sr_mod isofs squashfs overlay loop" \
    --omit "ostree bootc plymouth drm network network-manager nfs cifs nvmf iscsi fcoe fcoe-uefi \
            crypt systemd-cryptsetup fido2 pcsc pkcs11 tpm2-tss systemd-pcrextend \
            clevis clevis-pin-file clevis-pin-null clevis-pin-sss clevis-pin-tang clevis-pin-tpm2 \
            fips fips-crypto-policies nss-softokn lvm mdraid resume lunmask nvdimm" \
    --kver "$kver" "/usr/lib/modules/$kver/initramfs-live.img"
ls -lh "/usr/lib/modules/$kver/initramfs-live.img"

dnf5 clean all
ldconfig -X
[[ -s /etc/ld.so.cache ]] || { echo "live: /etc/ld.so.cache was not generated" >&2; exit 1; }
systemd-hwdb update 2>/dev/null || true
journalctl --update-catalog 2>/dev/null || true
find /var -mindepth 1 -maxdepth 1 ! -name tmp ! -name cache ! -name home -exec rm -rf {} +
rm -rf /var/tmp/* /run/dnf 2>/dev/null || true
echo "Live environment ready (kernel $kver)."
