#!/usr/bin/bash
# Walks the installer window (tamagi-welcome --install) or the first-login
# window without a monitor, in the dark and in the light Ipê theme, with the
# stub back ends: every page must render without QML warnings and the
# answers must hold what was typed. The PNGs stay in
# output/{installer,firstrun}-shots/{dark,light}/ for a visual review.
#   just test-installer-ui            (needs the image: just build)
#   just test-firstrun-ui             (the first-login window, same harness)
# The window is the image's own /usr/bin/tamagi-welcome, run inside the image:
# what is tested is what ships, with the image's Qt, Kirigami, icons, fonts
# and translations.
set -euo pipefail
cd "$(dirname "$0")/../.."
IMAGE=${1:-localhost/tamagi:latest}
MODE=${2:-installer}
case $MODE in
    installer) OUT=output/installer-shots SCENARIOS=installer PAGES=16 ;;
    firstrun)  OUT=output/firstrun-shots  SCENARIOS="pages defaults laptop pt failure skip askpass" PAGES=22 ;;
    *) echo "usage: $0 [image] [installer|firstrun]" >&2; exit 2 ;;
esac
rm -rf "${OUT:?}/dark" "${OUT:?}/light"
mkdir -p "$OUT/dark" "$OUT/light"

for theme in dark light; do
    echo "── $theme"
    # shellcheck disable=SC2086 # the scenario names are words
    podman run --rm --network=none \
        -v ./welcome/tools:/tools:ro,z -v "./$OUT/$theme:/shots:z" \
        -e THEME="$theme" "$IMAGE" bash /tools/screenshots.sh $SCENARIOS
done

for theme in dark light; do
    n=$(find "$OUT/$theme" -name '*.png' -size +10k | wc -l)
    [[ $n -eq $PAGES ]] || { echo "FAILED: $theme has $n of $PAGES screenshots"; exit 1; }
done
echo "$MODE ui ok: $PAGES pages in the dark and in the light theme ($OUT)"
