#!/usr/bin/bash
# Kernel oficial do Fedora (da base fedora-bootc, assinado pelo Fedora para
# Secure Boot de fábrica) + módulo v4l2loopback compilado via RPM Fusion Free
# (akmod-v4l2loopback) para o kernel exato da imagem, sem dependência do
# Universal Blue (ublue-os/akmods).
#
# Módulos extras na base:
#   v4l2loopback     câmera virtual (OBS, compartilhar a tela como webcam)

FLAVOR=${KERNEL_FLAVOR:-main}
case "$FLAVOR" in
    main) ;;
    *) echo "KERNEL_FLAVOR inválido: $FLAVOR (o Tamagi usa o kernel oficial do Fedora: main)" >&2; exit 1 ;;
esac

kver=$(ls /usr/lib/modules)
[[ $(wc -w <<<"$kver") -eq 1 ]] || { echo "esperava um kernel na base, achei: $kver" >&2; exit 1; }
[[ -f /usr/lib/modules/$kver/vmlinuz ]] || { echo "sem vmlinuz em /usr/lib/modules/$kver" >&2; exit 1; }
echo "kernel: oficial do Fedora ($kver, sabor $FLAVOR)"

# Compila kmod-v4l2loopback para o kernel exato da imagem usando RPM Fusion Free
# (o repo já foi instalado e desabilitado em 10-packages.sh) e remove as
# dependências de compilação (gcc, kernel-devel, akmods) logo em seguida para
# manter a imagem enxuta e livre de compiladores.
dnf5 -y install --setopt=install_weak_deps=False \
    --enablerepo=rpmfusion-free,rpmfusion-free-updates \
    kernel-devel-matched akmods akmod-v4l2loopback v4l2loopback

akmods --force --kernels "$kver" --kmod v4l2loopback
depmod -a "$kver"

# Remove toolchain de compilação do kmod, preservando v4l2loopback e o kmod gerado.
dnf5 -y remove akmods akmod-v4l2loopback kernel-devel-matched kernel-devel
rm -rf /var/cache/akmods /tmp/akmodsbuild.* 2>/dev/null || true

find "/usr/lib/modules/$kver" -name 'v4l2loopback.ko*' | grep -q . \
    || { echo "v4l2loopback.ko ausente em /usr/lib/modules/$kver" >&2; exit 1; }
rpm -q v4l2loopback >/dev/null || { echo "v4l2loopback não ficou instalado" >&2; exit 1; }

# O que o Tamagi espera do kernel (os mesmos pontos de tests/image.sh).
conf=/usr/lib/modules/$kver/config
for opt in CONFIG_SCHED_CLASS_EXT=y CONFIG_SECURITY_SELINUX=y CONFIG_RUST=y CONFIG_DRM_ACCEL=y; do
    grep -qx "$opt" "$conf" || { echo "kernel $kver sem $opt" >&2; exit 1; }
done
# Binder (Android em contêiner): em C ou em Rust.
grep -qxE 'CONFIG_ANDROID_BINDER_IPC(_RUST)?=y' "$conf" || { echo "kernel $kver sem binder" >&2; exit 1; }

mkdir -p /usr/share/tamagi
echo "$FLAVOR" > /usr/share/tamagi/kernel-flavor
echo "kernel $kver ($FLAVOR) com v4l2loopback via RPM Fusion Free"
