#!/usr/bin/bash
# Runs inside a container of the live image (called by build-iso.sh), with
# the live image itself mounted at /live and the output folder at /out.
set -euo pipefail

: "${LABEL:?}" "${OUT_NAME:?}"
TREE=/out/iso-work/tree
EFI_IMG=/out/iso-work/efiboot.img
kver=$(ls /live/usr/lib/modules | head -1)

mkdir -p "$TREE/LiveOS" "$TREE/boot"
cp "/live/usr/lib/modules/$kver/vmlinuz" "$TREE/boot/vmlinuz"
cp "/live/usr/lib/modules/$kver/initramfs-live.img" "$TREE/boot/initrd.img"

echo "live environment squashfs (kernel $kver)…"
# /live is the image root: no /proc, /sys, /dev mounted, nothing to exclude.
if [[ ${SQUASH_COMP:-zstd} == xz ]]; then
    comp=(-comp xz -Xbcj x86 -Xdict-size 1M)
else
    comp=(-comp zstd -Xcompression-level 15)
fi
# Left out of the live environment is whatever is not needed to install or to
# try the desktop (the INSTALLED system comes from the embedded tamagi-oci/
# image and stays complete): both initramfs (the live one is already in the
# ISO's /boot), virtual machine ROMs/binaries, documentation and manuals.
exclude=(
    'usr/lib/modules/*/initramfs.img' 'usr/lib/modules/*/initramfs-live.img'
    usr/bin/claude usr/bin/opencode
    usr/share/edk2 usr/share/qemu usr/lib64/qemu
    usr/share/doc usr/share/man
)
mksquashfs /live "$TREE/LiveOS/squashfs.img" -noappend -no-progress -b 1M "${comp[@]}" \
    -wildcards -e "${exclude[@]}"
ls -lh "$TREE/LiveOS/squashfs.img"

# ── GRUB (UEFI). The shim and GRUB are Fedora's signed binaries that already
#    ship in the image; grub.cfg lives in the ISO's EFI partition. ──
shim=$(find /live/usr/lib/efi/shim -name BOOTX64.EFI | head -1)
mm=$(find /live/usr/lib/efi/shim -name mmx64.efi | head -1)
grub=$(find /live/usr/lib/efi/grub2 -name grubx64.efi | head -1)
[[ -f $shim && -f $grub ]] || { echo "shim/GRUB not found in /live/usr/lib/efi" >&2; exit 1; }

BASE="root=live:CDLABEL=$LABEL rd.live.image rd.overlay=1 rd.luks=0 rd.lvm=0 rd.md=0 rd.multipath=0 enforcing=0 rootdelay=5"
cat > /tmp/grub.cfg <<CFG
set default=0
set timeout=8
search --no-floppy --set=root --label $LABEL

menuentry "Tamagi-DxAI — Install or Try (Regular / AI, Dev & Gaming)" {
    linux /boot/vmlinuz $BASE tamagi.edition=dxai quiet
    initrd /boot/initrd.img
}
menuentry "SKL — Install or Try (School / Institutional Fork)" {
    linux /boot/vmlinuz $BASE tamagi.edition=skl-os quiet
    initrd /boot/initrd.img
}
menuentry "Tamagi-SKL — Install or Try (School)" {
    linux /boot/vmlinuz $BASE tamagi.edition=skl quiet
    initrd /boot/initrd.img
}
menuentry "Tamagi-DxAI — Safe Graphics Mode (nomodeset)" {
    linux /boot/vmlinuz $BASE tamagi.edition=dxai nomodeset
    initrd /boot/initrd.img
}
menuentry "SKL — Safe Graphics Mode (nomodeset)" {
    linux /boot/vmlinuz $BASE tamagi.edition=skl-os nomodeset
    initrd /boot/initrd.img
}
menuentry "Tamagi — Boot Diagnostics (verbose)" {
    linux /boot/vmlinuz $BASE tamagi.edition=dxai rd.live.debug=1
    initrd /boot/initrd.img
}
CFG

# FAT image of the EFI partition, assembled without root using mtools.
truncate -s 16M "$EFI_IMG"
mkfs.vfat -n TAMAGI_EFI "$EFI_IMG" >/dev/null
mmd -i "$EFI_IMG" ::/EFI ::/EFI/BOOT ::/EFI/fedora
mcopy -i "$EFI_IMG" "$shim" ::/EFI/BOOT/BOOTX64.EFI
mcopy -i "$EFI_IMG" "$grub" ::/EFI/BOOT/grubx64.efi
[[ -f $mm ]] && mcopy -i "$EFI_IMG" "$mm" ::/EFI/BOOT/mmx64.efi
# Universal Blue's key, which signs Tamagi's kernel (Bazzite's): with Secure
# Boot on, the shim refuses the kernel and opens MokManager; there,
# "Enroll key from disk" → TAMAGI_EFI → universalblue.der enrolls the key, once,
# and the ISO boots. (Or turn Secure Boot off.)
key=/live/etc/pki/akmods/certs/akmods-ublue.der
if [[ -f $key ]]; then
    mcopy -i "$EFI_IMG" "$key" ::/universalblue.der
    cp "$key" "$TREE/universalblue.der"
fi
# Fedora's GRUB looks for the config in EFI/fedora; EFI/BOOT is the fallback.
mcopy -i "$EFI_IMG" /tmp/grub.cfg ::/EFI/fedora/grub.cfg
mcopy -i "$EFI_IMG" /tmp/grub.cfg ::/EFI/BOOT/grub.cfg
mkdir -p "$TREE/EFI/BOOT"
cp /tmp/grub.cfg "$TREE/EFI/BOOT/grub.cfg"

echo "building the ISO…"
# ISO 9660 level 3 (files > 4 GB) with the EFI partition appended: boots from
# a USB stick (hybrid GPT/MBR) and from CD/DVD or VM (El Torito), always UEFI.
# -partition_offset 16 writes a second set of ISO 9660 superblocks at
# partition 1 (sector 64 = 32 KiB): so both the whole disk (/dev/sdX) and the
# partition (/dev/sdX1) have a valid iso9660 filesystem with LABEL=TAMAGI_LIVE,
# preventing dracut-initqueue from stalling when udev scans the partitions.
xorriso -as mkisofs \
    -o "/out/$OUT_NAME" \
    -V "$LABEL" -iso-level 3 -R -J -joliet-long \
    -partition_offset 16 \
    -append_partition 2 C12A7328-F81F-11D2-BA4B-00A0C93EC93B "$EFI_IMG" \
    -appended_part_as_gpt \
    -e --interval:appended_partition_2:all:: -no-emul-boot \
    "$TREE" 2>&1 | tail -4
