#!/usr/bin/bash
# Official Fedora kernel (from the fedora-bootc base, signed by Fedora for
# factory Secure Boot) + v4l2loopback module built via RPM Fusion Free
# (akmod-v4l2loopback) for the image's exact kernel, with no dependency on
# Universal Blue (ublue-os/akmods).
#
# Extra modules in the base:
#   v4l2loopback     virtual camera (OBS, share the screen as a webcam)

FLAVOR=${KERNEL_FLAVOR:-main}
case "$FLAVOR" in
    main) ;;
    *) echo "invalid KERNEL_FLAVOR: $FLAVOR (Tamagi uses the official Fedora kernel: main)" >&2; exit 1 ;;
esac

kver=$(ls /usr/lib/modules)
[[ $(wc -w <<<"$kver") -eq 1 ]] || { echo "expected one kernel in the base, found: $kver" >&2; exit 1; }
[[ -f /usr/lib/modules/$kver/vmlinuz ]] || { echo "no vmlinuz in /usr/lib/modules/$kver" >&2; exit 1; }
echo "kernel: official Fedora ($kver, flavor $FLAVOR)"

# Build kmod-v4l2loopback for the image's exact kernel using RPM Fusion Free
# (the repo was already installed and disabled in 10-packages.sh) and remove the
# build dependencies (gcc, kernel-devel, akmods) right after to
# keep the image lean and free of compilers.
# Headers for EXACTLY the base kernel (served by updates or updates-archive).
# akmods requires "(kernel-devel-matched if kernel-core)"; left unversioned,
# dnf picks the newest kernel-devel-matched, which requires the newest kernel, so
# a mirror already carrying a newer kernel would upgrade the image's kernel
# mid-build (05-latest.sh excludes kernel* on purpose) and break akmods.
dnf5 -q repoquery "kernel-devel-$kver" | grep -q . || {
    echo "kernel-devel-$kver is not on the mirrors: Fedora published a newer kernel and" >&2
    echo "updates-archive has not synced yet. Retry in a few hours, or once the" >&2
    echo "fedora-bootc base image ships the new kernel." >&2
    exit 1
}
dnf5 -y install --setopt=install_weak_deps=False \
    --enablerepo=rpmfusion-free,rpmfusion-free-updates \
    "kernel-devel-$kver" "kernel-devel-matched-$kver" akmods
# The module packages without their scriptlets: on a base that ships rpm-ostree
# (fedora-kinoite) the akmod's %post calls akmods-ostree-post, which builds as
# root and fails since Fedora 44. The explicit akmods run below builds it.
dnf5 -y install --setopt=install_weak_deps=False --setopt=tsflags=noscripts \
    --enablerepo=rpmfusion-free,rpmfusion-free-updates akmod-v4l2loopback v4l2loopback
[[ $(ls /usr/lib/modules) == "$kver" ]] \
    || { echo "the kernel changed during the build: $(ls /usr/lib/modules | tr '\n' ' ')" >&2; exit 1; }

akmods --force --kernels "$kver" --kmod v4l2loopback
depmod -a "$kver"

# Remove the kmod build toolchain, preserving v4l2loopback and the generated kmod.
dnf5 -y remove akmods akmod-v4l2loopback kernel-devel-matched kernel-devel
rm -rf /var/cache/akmods /tmp/akmodsbuild.* 2>/dev/null || true

find "/usr/lib/modules/$kver" -name 'v4l2loopback.ko*' | grep -q . \
    || { echo "v4l2loopback.ko missing in /usr/lib/modules/$kver" >&2; exit 1; }
rpm -q v4l2loopback >/dev/null || { echo "v4l2loopback did not stay installed" >&2; exit 1; }

# What Tamagi expects from the kernel (the same points as tests/image.sh).
conf=/usr/lib/modules/$kver/config
for opt in CONFIG_SCHED_CLASS_EXT=y CONFIG_SECURITY_SELINUX=y CONFIG_RUST=y CONFIG_DRM_ACCEL=y; do
    grep -qx "$opt" "$conf" || { echo "kernel $kver missing $opt" >&2; exit 1; }
done
# Binder (Android in a container): in C or in Rust.
grep -qxE 'CONFIG_ANDROID_BINDER_IPC(_RUST)?=y' "$conf" || { echo "kernel $kver missing binder" >&2; exit 1; }

mkdir -p /usr/share/tamagi
echo "$FLAVOR" > /usr/share/tamagi/kernel-flavor
echo "kernel $kver ($FLAVOR) with v4l2loopback via RPM Fusion Free"
