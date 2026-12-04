#!/usr/bin/bash
# Writes Tamagi's ISO to a USB stick and verifies the write. ERASES the stick.
#
#   sudo bash live/write-usb.sh <device> [iso] --yes
#   e.g.: sudo bash live/write-usb.sh /dev/disk/by-id/usb-Brand_Model-0:0 --yes
#
# Only accepts a whole removable USB disk (never a partition or an internal
# disk) and verifies, by reading back, that what landed on the stick matches
# the ISO.
set -euo pipefail

DEV="" ISO="$(cd "$(dirname "$0")/.." && pwd)/output/imagens_iso/tamagi.iso" YES=0
for arg in "$@"; do
    case "$arg" in
        --yes) YES=1 ;;
        *.iso) ISO=$arg ;;
        *)     DEV=$arg ;;
    esac
done
die() { echo "error: $*" >&2; exit 1; }

[[ $(id -u) == 0 ]] || die "run with sudo"
[[ -n $DEV && -b $DEV ]] || die "give the USB stick device (see: lsblk -o NAME,SIZE,TRAN,MODEL)"
[[ -f $ISO ]] || die "ISO not found: $ISO"
DEV=$(realpath "$DEV")
name=$(basename "$DEV")
[[ $(lsblk -dno TYPE "$DEV") == disk ]] || die "$DEV is not a whole disk"
[[ $(lsblk -dno TRAN "$DEV") == usb ]] || die "$DEV is not USB"
[[ $(cat "/sys/block/$name/removable") == 1 ]] || die "$DEV is not removable (looks like an external disk, not a USB stick)"
iso_size=$(stat -c %s "$ISO")
(( $(lsblk -bdno SIZE "$DEV") >= iso_size )) || die "the ISO does not fit on $DEV"

echo "USB stick: $DEV — $(lsblk -dno SIZE,MODEL "$DEV" | sed -E 's/ +/ /g')"
lsblk -no NAME,SIZE,FSTYPE,LABEL "$DEV" | sed 's/^/    /'
echo "ISO     : $ISO ($(( iso_size / 1024 / 1024 )) MiB)"
(( YES )) || die "this ERASES the USB stick above. To confirm, repeat the command with --yes"

for part in $(lsblk -nrpo NAME "$DEV" | tail -n +2); do umount "$part" 2>/dev/null || true; done
echo "Wiping old signatures from the USB stick…"
wipefs -af "$DEV" >/dev/null 2>&1 || true
echo "Writing…"
dd if="$ISO" of="$DEV" bs=4M oflag=direct status=progress conv=fsync
sync
blockdev --flushbufs "$DEV" 2>/dev/null || true
partprobe "$DEV" 2>/dev/null || true
udevadm settle 2>/dev/null || true
echo "Verifying the write (reading from hardware, bypassing the cache)…"
if cmp -n "$iso_size" "$ISO" <(dd if="$DEV" iflag=direct bs=4M status=none); then
    echo "Done: the ISO was written and verified bit for bit. You can remove the USB stick."
else
    die "the USB stick content does NOT match the ISO (faulty stick or USB port?)"
fi
