#!/usr/bin/bash
# Official Fedora kernel (from the fedora-bootc base, signed by Fedora for
# factory Secure Boot) + v4l2loopback module built via RPM Fusion Free
# (akmod-v4l2loopback) for the image's exact kernel, with no dependency on
# Universal Blue (ublue-os/akmods).
#
# Extra modules in the base:
#   v4l2loopback     virtual camera (OBS, share the screen as a webcam)
# Variant nvidia (TAMAGI_VARIANT=nvidia, Tamagi-DxAI only):
#   nvidia           NVIDIA open kernel modules (Turing and newer) from RPM
#                    Fusion Nonfree akmod-nvidia, plus the driver userspace and CUDA
#
# Signing: when the build gets the tamagi_mok_key secret, akmods signs every
# module it builds with the Tamagi MOK (public certificate in
# /usr/share/tamagi/mok/tamagi-mok.der), so they load with Secure Boot on once
# the user enrolls that certificate (`tamagi pkg nvidia`). The private key
# exists only during this script.

VARIANT=${TAMAGI_VARIANT:-standard}
EDITION=${TAMAGI_EDITION:-dxai}
case "$VARIANT" in
    standard) ;;
    nvidia) [[ $EDITION == dxai ]] || { echo "the nvidia variant is Tamagi-DxAI only (edition: $EDITION)" >&2; exit 1; } ;;
    *) echo "invalid TAMAGI_VARIANT: $VARIANT (standard or nvidia)" >&2; exit 1 ;;
esac

FLAVOR=${KERNEL_FLAVOR:-main}
case "$FLAVOR" in
    main) ;;
    *) echo "invalid KERNEL_FLAVOR: $FLAVOR (Tamagi uses the official Fedora kernel: main)" >&2; exit 1 ;;
esac

kver=$(ls /usr/lib/modules)
[[ $(wc -w <<<"$kver") -eq 1 ]] || { echo "expected one kernel in the base, found: $kver" >&2; exit 1; }
[[ -f /usr/lib/modules/$kver/vmlinuz ]] || { echo "no vmlinuz in /usr/lib/modules/$kver" >&2; exit 1; }

# Always the newest kernel Fedora ships (owner decision 2026-12-07). The base
# image can be a day or two behind the updates repository; its kernel's headers
# then leave the main mirrors before updates-archive has them, so following
# the base would stall the build (BUG-27). The newest kernel and its headers
# are published together. Same Fedora signature for Secure Boot.
latest=$(dnf5 -q repoquery --latest-limit=1 --arch x86_64 --qf '%{version}-%{release}.%{arch}\n' kernel-core 2>/dev/null | tail -1)
[[ -n $latest ]] || { echo "could not query the newest Fedora kernel" >&2; exit 1; }
if [[ $latest != "$kver" ]]; then
    echo "kernel: base $kver -> newest Fedora $latest"
    # 50-branding.sh checks that the rebuilt initramfs keeps every dracut module
    # of the base one; with a new kernel that initramfs is gone, so keep its
    # list (in /run: tmpfs, never part of the image).
    lsinitrd -m "/usr/lib/modules/$kver/initramfs.img" > /run/tamagi-base-initramfs-modules
    mapfile -t kpkgs < <(rpm -qa --qf '%{name}\n' 'kernel*' | grep -xE 'kernel|kernel-core|kernel-modules(-core|-extra)?' | sort -u)
    # Without scriptlets: the rpm-ostree kernel-install plugin would run dracut
    # inside the container and fail (EXDEV); depmod runs below and 50-branding.sh
    # builds the initramfs.
    dnf5 -y install --setopt=install_weak_deps=False --setopt=tsflags=noscripts \
        "${kpkgs[@]/%/-$latest}"
    for old in $(rpm -q --qf '%{version}-%{release}.%{arch}\n' kernel-core | grep -vx "$latest"); do
        dnf5 -y remove --setopt=tsflags=noscripts --no-autoremove "${kpkgs[@]/%/-$old}"
    done
    rm -rf "/usr/lib/modules/$kver"
    kver=$latest
    [[ $(ls /usr/lib/modules) == "$kver" && -f /usr/lib/modules/$kver/vmlinuz ]] \
        || { echo "kernel swap failed: $(ls /usr/lib/modules | tr '\n' ' ')" >&2; exit 1; }
    depmod -a "$kver"
fi
echo "kernel: official Fedora ($kver, flavor $FLAVOR)"

# Build kmod-v4l2loopback for the image's exact kernel using RPM Fusion Free
# (the repo was already installed and disabled in 10-packages.sh) and remove the
# build dependencies (gcc, kernel-devel, akmods) right after to
# keep the image lean and free of compilers.
# Headers for EXACTLY the image's kernel. akmods requires
# "(kernel-devel-matched if kernel-core)"; pinned to $kver so dnf never pulls
# another kernel mid-build (05-latest.sh excludes kernel* on purpose).
dnf5 -q repoquery "kernel-devel-$kver" | grep -q . || {
    echo "kernel-devel-$kver is not on the mirrors yet (Fedora is publishing it); retry shortly." >&2
    exit 1
}
dnf5 -y install --setopt=install_weak_deps=False \
    --enablerepo=rpmfusion-free,rpmfusion-free-updates \
    "kernel-devel-$kver" "kernel-devel-matched-$kver" akmods

# The signing key, where kmodtool's macros look for it (macros.kmodtool).
AKMODS_KEY=/etc/pki/akmods/private/private_key.priv
AKMODS_CERT=/etc/pki/akmods/certs/public_key.der
MOK_CERT=/usr/share/tamagi/mok/tamagi-mok.der
SIGNED=0
cleanup_key() { rm -f "$AKMODS_KEY" "$AKMODS_CERT"; }
trap cleanup_key EXIT
if [[ -s /run/secrets/tamagi_mok_key ]]; then
    # akmods builds as the akmods user: the key is readable by its group only
    # (the package's own layout), and only for the length of this script.
    install -d -m 750 -g akmods /etc/pki/akmods/private /etc/pki/akmods/certs
    install -m 640 -g akmods /run/secrets/tamagi_mok_key "$AKMODS_KEY"
    install -m 644 "$MOK_CERT" "$AKMODS_CERT"
    # The key must be the private half of the certificate shipped in the image.
    [[ $(openssl pkey -in "$AKMODS_KEY" -pubout 2>/dev/null | sha256sum) == \
       $(openssl x509 -inform DER -in "$MOK_CERT" -pubkey -noout 2>/dev/null | sha256sum) ]] \
        || { echo "tamagi_mok_key does not match $MOK_CERT" >&2; exit 1; }
    SIGNED=1
    echo "kernel modules: signed with the Tamagi MOK"
else
    echo "kernel modules: UNSIGNED (no tamagi_mok_key secret; they load only with Secure Boot off)"
fi
# The module packages without their scriptlets: on a base that ships rpm-ostree
# (fedora-kinoite) the akmod's %post calls akmods-ostree-post, which builds as
# root and fails since Fedora 44. The explicit akmods run below builds it.
dnf5 -y install --setopt=install_weak_deps=False --setopt=tsflags=noscripts \
    --enablerepo=rpmfusion-free,rpmfusion-free-updates akmod-v4l2loopback v4l2loopback
[[ $(ls /usr/lib/modules) == "$kver" ]] \
    || { echo "the kernel changed during the build: $(ls /usr/lib/modules | tr '\n' ' ')" >&2; exit 1; }

akmods --force --kernels "$kver" --kmod v4l2loopback

if [[ $VARIANT == nvidia ]]; then
    # Open kernel modules only (Turing and newer): no build-time GPU detection,
    # the same module on every machine. Older GPUs keep nouveau (standard image).
    echo '%_with_kmod_nvidia_open 1' > /etc/rpm/macros.tamagi-nvidia-open
    dnf5 -y install --setopt=install_weak_deps=False --setopt=tsflags=noscripts \
        --enablerepo=rpmfusion-nonfree,rpmfusion-nonfree-updates akmod-nvidia
    akmods --force --kernels "$kver" --kmod nvidia
    rm -f /etc/rpm/macros.tamagi-nvidia-open
    # Driver userspace (Wayland/Vulkan/NVENC/VA-API, 32-bit for Steam) and CUDA.
    dnf5 -y install --setopt=install_weak_deps=False \
        --enablerepo=rpmfusion-nonfree,rpmfusion-nonfree-updates \
        xorg-x11-drv-nvidia xorg-x11-drv-nvidia-libs xorg-x11-drv-nvidia-libs.i686 \
        xorg-x11-drv-nvidia-cuda xorg-x11-drv-nvidia-cuda-libs \
        nvidia-persistenced libva-nvidia-driver
    [[ $(ls /usr/lib/modules) == "$kver" ]] \
        || { echo "the kernel changed during the NVIDIA build: $(ls /usr/lib/modules | tr '\n' ' ')" >&2; exit 1; }
    # nouveau never binds the card; KMS through nvidia-drm (Wayland).
    install -Dm644 /dev/stdin /usr/lib/bootc/kargs.d/30-tamagi-nvidia.toml <<'TOML'
kargs = ["rd.driver.blacklist=nouveau", "modprobe.blacklist=nouveau", "nvidia-drm.modeset=1"]
TOML
    systemctl enable nvidia-persistenced.service 2>/dev/null || true
fi
depmod -a "$kver"

# Remove the kmod build toolchain, preserving the generated kmods.
dnf5 -y remove akmods akmod-v4l2loopback kernel-devel-matched kernel-devel
if [[ $VARIANT == nvidia ]]; then
    dnf5 -y remove akmod-nvidia xorg-x11-drv-nvidia-kmodsrc 2>/dev/null || true
fi
rm -rf /var/cache/akmods /tmp/akmodsbuild.* 2>/dev/null || true
cleanup_key
[[ ! -e $AKMODS_KEY ]] || { echo "the signing key is still in the image" >&2; exit 1; }

find "/usr/lib/modules/$kver" -name 'v4l2loopback.ko*' | grep -q . \
    || { echo "v4l2loopback.ko missing in /usr/lib/modules/$kver" >&2; exit 1; }
rpm -q v4l2loopback >/dev/null || { echo "v4l2loopback did not stay installed" >&2; exit 1; }
# Every module built here carries the Tamagi signature when the key was given.
check_signed() { # check_signed <module>
    local signer
    signer=$(modinfo -k "$kver" -F signer "$1" 2>/dev/null || true)
    if (( SIGNED )); then
        [[ $signer == "Tamagi OS kernel module signing"* ]] \
            || { echo "$1 is not signed by the Tamagi MOK (signer: '${signer:-none}')" >&2; exit 1; }
    fi
}
check_signed v4l2loopback
if [[ $VARIANT == nvidia ]]; then
    for m in nvidia nvidia_modeset nvidia_uvm nvidia_drm; do
        # Module names use "_", the NVIDIA files "-" (nvidia-modeset.ko).
        find "/usr/lib/modules/$kver" \( -name "$m.ko*" -o -name "${m//_/-}.ko*" \) | grep -q . \
            || { echo "$m.ko missing in /usr/lib/modules/$kver" >&2; exit 1; }
        check_signed "$m"
    done
    [[ $(modinfo -k "$kver" -F license nvidia) == "Dual MIT/GPL" ]] \
        || { echo "nvidia.ko is not the open kernel module" >&2; exit 1; }
fi

# What Tamagi expects from the kernel (the same points as tests/image.sh).
conf=/usr/lib/modules/$kver/config
for opt in CONFIG_SCHED_CLASS_EXT=y CONFIG_SECURITY_SELINUX=y CONFIG_RUST=y CONFIG_DRM_ACCEL=y; do
    grep -qx "$opt" "$conf" || { echo "kernel $kver missing $opt" >&2; exit 1; }
done
# Binder (Android in a container): in C or in Rust.
grep -qxE 'CONFIG_ANDROID_BINDER_IPC(_RUST)?=y' "$conf" || { echo "kernel $kver missing binder" >&2; exit 1; }

mkdir -p /usr/share/tamagi
echo "$FLAVOR" > /usr/share/tamagi/kernel-flavor
echo "kernel $kver ($FLAVOR) with v4l2loopback via RPM Fusion Free$([[ $VARIANT == nvidia ]] && echo ' + NVIDIA open modules via RPM Fusion Nonfree')$( (( SIGNED )) && echo ', signed with the Tamagi MOK')"
