#!/usr/bin/bash
# Builds Tamagi's multi-edition install ISO (Tamagi-DxAI + Tamagi-SKL).
# All rootless: nothing here asks for sudo.
#
#   live/build-iso.sh <dxai-image> <live-image> <output.iso> [skl-image]
set -euo pipefail

IMAGE=${1:?Tamagi-DxAI image}
LIVE=${2:?live image}
OUT=${3:?output .iso file}
SKL_IMAGE=${4:-}
SKL_FORK_IMAGE=${5:-}
LABEL=TAMAGI_LIVE

mkdir -p "$(dirname "$OUT")"
OUT_DIR=$(cd "$(dirname "$OUT")" && pwd)
OUT_NAME=$(basename "$OUT")
WORK="$OUT_DIR/iso-work"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)

step() { echo; echo -e "\033[1;34m── $*\033[0m"; }

podman image exists "$IMAGE" || { echo "image $IMAGE does not exist (run: just build)" >&2; exit 1; }
podman image exists "$LIVE" || { echo "image $LIVE does not exist (run: just build-live)" >&2; exit 1; }

mkdir -p "$WORK"
rm -f -- "$OUT" 2>/dev/null || { echo "could not delete the old ISO $OUT (owner: $(stat -c %U "$OUT")); delete it and run again" >&2; exit 1; }
podman run --rm -v "$OUT_DIR":/out:Z "$LIVE" bash -c 'rm -rf /out/iso-work && mkdir -p /out/iso-work/tree'

if [[ ${TAMAGI_ISO_NO_PAYLOAD:-0} != 1 ]]; then
    step "Tamagi-DxAI image in OCI format (tag :dxai)"
    podman push --quiet --compression-format zstd --compression-level "${TAMAGI_ISO_ZSTD_LEVEL:-19}" \
        "$IMAGE" "oci:$WORK/tree/tamagi-oci:dxai"
    if [[ -n $SKL_IMAGE ]] && podman image exists "$SKL_IMAGE"; then
        step "Tamagi-SKL image in OCI format (tag :skl, shared layers deduplicated)"
        podman push --quiet --compression-format zstd --compression-level "${TAMAGI_ISO_ZSTD_LEVEL:-19}" \
            "$SKL_IMAGE" "oci:$WORK/tree/tamagi-oci:skl"
    else
        echo "warning: Tamagi-SKL image ($SKL_IMAGE) not found; skipping tag :skl" >&2
    fi
    if [[ -n $SKL_FORK_IMAGE ]] && podman image exists "$SKL_FORK_IMAGE"; then
        step "SKL (fork) image in OCI format (tag :skl-os, shared layers deduplicated)"
        podman push --quiet --compression-format zstd --compression-level "${TAMAGI_ISO_ZSTD_LEVEL:-19}" \
            "$SKL_FORK_IMAGE" "oci:$WORK/tree/tamagi-oci:skl-os"
    else
        echo "warning: SKL fork image ($SKL_FORK_IMAGE) not found; skipping tag :skl-os" >&2
    fi
    du -sh "$WORK/tree/tamagi-oci"
fi

step "Live environment in squashfs, kernel, initramfs and GRUB (Tamagi-DxAI / Tamagi-SKL)"
podman run --rm \
    --mount "type=image,source=$LIVE,destination=/live" \
    -v "$OUT_DIR":/out:Z -v "$SCRIPT_DIR":/ctx:ro,Z \
    -e LABEL="$LABEL" -e OUT_NAME="$OUT_NAME" -e SQUASH_COMP="${TAMAGI_ISO_SQUASH:-zstd}" \
    "$LIVE" bash /ctx/mkiso-inner.sh

step "Done"
( cd "$OUT_DIR" && sha256sum "$OUT_NAME" > "$OUT_NAME.sha256" )
ls -lh "$OUT_DIR/$OUT_NAME" "$OUT_DIR/$OUT_NAME.sha256"
cat "$OUT_DIR/$OUT_NAME.sha256"
echo "Write to a USB stick: sudo bash live/write-usb.sh /dev/disk/by-id/usb-<your-usb-stick> --yes"
echo "Test in a VM:         just test-iso  (DxAI)  or  just test-iso-skl  (SKL)"
