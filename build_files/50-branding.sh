#!/usr/bin/bash
# Image identity (Tamagi-DxAI or SKL, the school edition). ID=fedora and VERSION_ID are
# kept on purpose for bootc, distrobox and repositories.

OS_RELEASE=/usr/lib/os-release
BUILD_DATE=$(date -u ${SOURCE_DATE_EPOCH:+-d "@$SOURCE_DATE_EPOCH"} +%Y%m%d)
TAMAGI_URL=https://github.com/wes-tamagi/tamagi-OS
EDITION=${TAMAGI_EDITION:-dxai}

case "$EDITION" in
    dxai)
        PRODUCT_NAME="Tamagi-DxAI"
        PRODUCT_VARIANT="Tamagi-DxAI"
        PRODUCT_VARIANT_ID="tamagi-dxai"
        PRODUCT_HOST="tamagi-dxai"
        LOGO_NAME="tamagi"
        ;;
    skl)
        # SKL = school + skills: the single school edition, on Tamagi's version.
        PRODUCT_NAME="SKL"
        PRODUCT_VARIANT="SKL"
        PRODUCT_VARIANT_ID="skl"
        PRODUCT_HOST="skl"
        LOGO_NAME="skl"
        ;;
    *)
        echo "invalid TAMAGI_EDITION: $EDITION" >&2
        exit 1
        ;;
esac

mkdir -p /usr/share/tamagi
echo "$EDITION" > /usr/share/tamagi/edition

dnf5 -y swap fedora-logos generic-logos 2>/dev/null || true
dnf5 -y remove fedora-workstation-backgrounds 2>/dev/null || true
rpm -q fedora-logos >/dev/null 2>&1 && { echo "fedora-logos is still in the image" >&2; exit 1; }

sed -i \
    -e "s|^NAME=.*|NAME=\"${PRODUCT_NAME}\"|" \
    -e "s|^PRETTY_NAME=.*|PRETTY_NAME=\"${PRODUCT_NAME} ${TAMAGI_VERSION} (${TAMAGI_CODENAME})\"|" \
    -e "s|^VERSION=.*|VERSION=\"${TAMAGI_VERSION} (${TAMAGI_CODENAME})\"|" \
    -e "s|^VERSION_CODENAME=.*|VERSION_CODENAME=\"${TAMAGI_CODENAME}\"|" \
    -e '/^VARIANT=/d' -e '/^VARIANT_ID=/d' \
    -e "s|^DEFAULT_HOSTNAME=.*|DEFAULT_HOSTNAME=\"${PRODUCT_HOST}\"|" \
    -e '/^BUG_REPORT_URL=/d' \
    -e "s|^LOGO=.*|LOGO=${LOGO_NAME}|" \
    -e "s|^HOME_URL=.*|HOME_URL=\"${TAMAGI_URL}\"|" \
    -e "s|^DOCUMENTATION_URL=.*|DOCUMENTATION_URL=\"${TAMAGI_URL}#readme\"|" \
    -e "s|^SUPPORT_URL=.*|SUPPORT_URL=\"${TAMAGI_URL}/issues\"|" \
    -e '/^REDHAT_BUGZILLA_PRODUCT/d' -e '/^REDHAT_SUPPORT_PRODUCT/d' \
    -e 's|^ANSI_COLOR=.*|ANSI_COLOR="0;38;2;242;193;78"|' \
    -e '/^IMAGE_ID=/d' -e '/^IMAGE_VERSION=/d' \
    "$OS_RELEASE"
{
    echo "VARIANT=\"${PRODUCT_VARIANT}\""
    echo "VARIANT_ID=${PRODUCT_VARIANT_ID}"
    echo "IMAGE_ID=\"${IMAGE_NAME}\""
    echo "IMAGE_VERSION=\"${TAMAGI_VERSION}.${BUILD_DATE}\""
} >> "$OS_RELEASE"

mkdir -p /usr/share/tamagi
cat > /usr/share/tamagi/image-info.json <<JSON
{
  "image-name": "${IMAGE_NAME}",
  "edition": "${EDITION}",
  "variant": "${TAMAGI_VARIANT:-standard}",
  "product-name": "${PRODUCT_NAME}",
  "image-vendor": "${IMAGE_VENDOR}",
  "image-ref": "${IMAGE_REF}",
  "image-tag": "latest",
  "base-image-name": "fedora-bootc",
  "desktop": "plasma",
  "version": "${TAMAGI_VERSION}",
  "codename": "${TAMAGI_CODENAME}",
  "fedora-version": "${FEDORA_VERSION}",
  "build-date": "${BUILD_DATE}"
}
JSON

install -Dm644 /ctx/README.md /usr/share/doc/tamagi/README.md
install -Dm644 /ctx/NOTICE /usr/share/doc/tamagi/NOTICE
grep -q "^LOGO=${LOGO_NAME}\$" "$OS_RELEASE" && [[ -f /usr/share/icons/hicolor/scalable/apps/${LOGO_NAME}.svg ]] \
    || { echo "os-release missing the logo (${LOGO_NAME})" >&2; exit 1; }
grep -qi 'fedoraproject' <(grep -E '^(HOME|DOCUMENTATION|SUPPORT)_URL=' "$OS_RELEASE") \
    && { echo "os-release still points to Fedora" >&2; exit 1; } || true

# ── Minimal Plymouth: the firmware logo (bgrt), a spinner and a graphical ──
# ── password box for the encrypted disk; no animation frames of our own ──
# (1.7.1 removed Plymouth for speed; the bare text prompt on a black screen
# was the worse trade for a non-technical user, owner decision 2026-12-06.)
dnf5 -y install --setopt=install_weak_deps=False plymouth plymouth-theme-spinner
plymouth-set-default-theme bgrt
[[ $(plymouth-set-default-theme) == bgrt ]] || { echo "Plymouth theme is not bgrt" >&2; exit 1; }

kver=$(ls /usr/lib/modules)
img="/usr/lib/modules/$kver/initramfs.img"
# drm only rides along with Plymouth (a base with a splash, e.g. fedora-kinoite).
# The base initramfs, or its module list saved by 12-kernel.sh when the kernel
# was moved to the newest Fedora one.
if [[ -s /run/tamagi-base-initramfs-modules ]]; then base_list=$(cat /run/tamagi-base-initramfs-modules); else base_list=$(lsinitrd -m "$img" 2>/dev/null); fi
before=$(echo "$base_list" | sed -n '/^dracut modules:/,/^=/p' | grep -vE '^(dracut modules:|=|plymouth$|drm$)' | sort)
[[ $(wc -l <<<"$before") -gt 20 ]] || { echo "could not read the base initramfs modules" >&2; exit 1; }
dracut --force --no-hostonly --reproducible --zstd --add "ostree plymouth" --kver "$kver" "$img"
chmod 0600 "$img"
after=$(lsinitrd -m "$img" | sed -n '/^dracut modules:/,/^=/p' | grep -vE '^(dracut modules:|=)' | sort)
missing=$(comm -23 <(echo "$before") <(echo "$after"))
[[ -z $missing ]] || { echo "new initramfs lost modules: $missing" >&2; exit 1; }
grep -qx plymouth <<<"$after" || { echo "Plymouth is missing from the initramfs" >&2; exit 1; }
# Read the whole listing first: grep -q would close the pipe early and, with
# pipefail, the SIGPIPE of lsinitrd would look like a missing file.
contents=$(lsinitrd "$img")
grep -q 'plymouth/themes/bgrt/bgrt.plymouth' <<<"$contents" || { echo "the bgrt theme is missing from the initramfs" >&2; exit 1; }
echo "Initramfs: minimal Plymouth (bgrt) ($(wc -l <<<"$after") dracut modules)"

# ── Only signed Tamagi images ──
POLICY=/etc/containers/policy.json
if [[ ! -f $POLICY ]]; then
    install -d /etc/containers
    if [[ -f /usr/share/containers/policy.json ]]; then
        cp /usr/share/containers/policy.json "$POLICY"
    else
        printf '{"default":[{"type":"insecureAcceptAnything"}],"transports":{"docker":{}}}\n' > "$POLICY"
    fi
fi
jq '.transports //= {} | .transports.docker //= {} | .transports.docker["ghcr.io/wes-tamagi"] = [{"type": "sigstoreSigned", "keyPaths": ["/etc/pki/containers/tamagi.pub", "/etc/pki/containers/tamagi-2.pub"], "signedIdentity": {"type": "matchRepository"}}]' \
    "$POLICY" > "$POLICY.new"
mv "$POLICY.new" "$POLICY"
jq -e '.transports.docker["ghcr.io/wes-tamagi"][0].type == "sigstoreSigned"' "$POLICY" >/dev/null
grep -q "BEGIN PUBLIC KEY" /etc/pki/containers/tamagi.pub
grep -q "BEGIN PUBLIC KEY" /etc/pki/containers/tamagi-2.pub
