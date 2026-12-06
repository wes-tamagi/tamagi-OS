#!/usr/bin/bash
# Walks the installer window (tamagi-welcome --install) without a monitor, in
# the dark and in the light theme, with the stub back ends: every page must
# render and the answers file must hold what was typed. The PNGs stay in
# output/installer-shots/{dark,light}/ for a visual review.
#   just test-installer-ui            (needs the image: just build)
#   just test-firstrun-ui             (the first-login window, same harness)
# Runs tamagi-welcome in a Fedora container; the COSMIC theme files come from
# the image, so the screenshots show the theme and the interface font the
# live media really has.
set -euo pipefail
cd "$(dirname "$0")/../.."
IMAGE=${1:-localhost/tamagi:latest}
MODE=${2:-installer}
FEDORA=${FEDORA_VERSION:-45}
CACHE=.cache/installer-ui
case $MODE in
    installer) OUT=output/installer-shots SCENARIO=installer PAGES=19 GLOB='i*.png' ;;
    firstrun)  OUT=output/firstrun-shots  SCENARIO=pages     PAGES=10 GLOB='[0-9]*.png' ;;
    *) echo "usage: $0 [image] [installer|firstrun]" >&2; exit 2 ;;
esac
mkdir -p "$OUT" "$CACHE/cargo" "$CACHE/target"
rm -rf "$CACHE/cosmic" "$CACHE/fonts" "${OUT:?}/dark" "${OUT:?}/light"

cid=$(podman create "$IMAGE")
trap 'podman rm -f "$cid" >/dev/null 2>&1 || true' EXIT
podman cp "$cid:/usr/share/cosmic" "$CACHE/cosmic"
# The interface font (Roboto Flex) also comes from the image.
podman cp "$cid:/usr/share/fonts/roboto-flex" "$CACHE/fonts"

podman run --rm \
    -v .:/src:ro,z -v "./$CACHE/cargo:/cargo:z" -v "./$CACHE/target:/target:z" \
    -v "./$CACHE/cosmic:/usr/share/cosmic:ro,z" -v "./$CACHE/fonts:/usr/share/fonts/roboto-flex:ro,z" -v "./$OUT:/shots:z" \
    -e CARGO_HOME=/cargo -e CARGO_TARGET_DIR=/target -e CARGO_NET_GIT_FETCH_WITH_CLI=true \
    -e SCENARIO="$SCENARIO" -w /src/welcome "quay.io/fedora/fedora:$FEDORA" bash -c '
set -euo pipefail
dnf -y -q install --setopt=install_weak_deps=False git-core cargo rust gcc pkgconf-pkg-config \
    libxkbcommon-devel wayland-devel fontconfig-devel freetype-devel sway grim wtype \
    wlr-protocols-devel dbus-daemon cosmic-icon-theme google-noto-sans-fonts \
    google-noto-sans-mono-fonts openssl >/dev/null
cargo build --release --locked 2>&1 | tail -1
# Tamagi'"'"'s own icons (tamagi-menu, …) as the image has them, so the shots are faithful.
cp -a /src/system_files/usr/share/icons/hicolor/. /usr/share/icons/hicolor/
for theme in dark light; do
    mkdir -p /shots/$theme
    log=$(OUT=/shots/$theme THEME=$theme BIN=/target/release/tamagi-welcome SHARE=/src/system_files/usr/share/tamagi \
        APP_WAIT=3 dbus-run-session tools/screenshots.sh "$SCENARIO" 2>&1)
    [[ $SCENARIO == installer ]] || { echo "$theme: rendered"; continue; }
    for want in LOCALE=pt_BR.UTF-8 KEYMAP=br-abnt2 TIMEZONE=America/Sao_Paulo USER=ana "FULLNAME=Ana Lima" LUKS_KEYFILE= LUKS_TPM=pin LUKS_TPM_PINFILE= PRESERVE_LUKS=1; do
        grep -q "^$want" <<<"$log" || { echo "$theme: the answers lack $want"; echo "$log" | tail -30; exit 1; }
    done
    echo "$theme: answers ok"
done'

for theme in dark light; do
    n=$(find "$OUT/$theme" -name "$GLOB" -size +10k | wc -l)
    [[ $n -eq $PAGES ]] || { echo "FAILED: $theme has $n of $PAGES screenshots"; exit 1; }
done
echo "$MODE ui ok: $PAGES pages in the dark and in the light theme ($OUT)"
