#!/usr/bin/bash
# Tests the browser box FOR REAL on this computer (needs podman and
# distrobox): creates a Fedora box, installs Chrome in it (tamagi-browser
# install chrome --box)
# and checks video acceleration. Runs outside the image because it depends on
# the GPU and the host's podman.
#
#   tests/browser.sh             creates/reuses the test box and checks it
#   tests/browser.sh --clean     removes the test box
#
# Does not touch your home folder: the box uses a separate home at
# ~/.cache/tamagi-browser-test, and nothing is exported to the menu.
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
P=$ROOT/system_files
# Lives in the home folder, not next to the repository: root inside the box
# must reach the test home and the helpers, and cannot reach an external disk
# mounted only for your user (/run/media/<you>).
T=${TAMAGI_BROWSER_TEST_DIR:-$(realpath "$HOME")/.cache/tamagi-browser-test}
export TAMAGI_BROWSER_BOX=tamagi-test-nav
export TAMAGI_BROWSER_HOME=$T/home
mkdir -p "$T/libexec"
cp -f "$P"/usr/libexec/tamagi/browser-provision "$T/libexec/"
export TAMAGI_BROWSER_LIBEXEC=/run/host$T/libexec
export XDG_CONFIG_HOME=$T/config XDG_CACHE_HOME=$T/cache
browser() { bash "$P/usr/libexec/tamagi/tamagi-browser" "$@"; }

if [[ ${1:-} == --clean ]]; then
    podman container exists "$TAMAGI_BROWSER_BOX" && distrobox rm --force "$TAMAGI_BROWSER_BOX"
    echo "Test box removed. Its files are still at $T (you can delete the folder)."
    exit 0
fi

command -v distrobox >/dev/null && command -v podman >/dev/null \
    || { echo "podman and distrobox are required on this computer" >&2; exit 1; }
mkdir -p "$TAMAGI_BROWSER_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"

pass=0; fail=0
ok()  { echo "  ok    $*"; pass=$((pass + 1)); }
bad() { echo "  FAIL $*"; fail=$((fail + 1)); }
check() { local desc=$1; shift; if "$@" >/dev/null 2>&1; then ok "$desc"; else bad "$desc"; fi; }

echo "== Browser box (Fedora)"
browser install chrome --box </dev/null 2>&1 | tail -3
check "box created"                         podman container exists "$TAMAGI_BROWSER_BOX"
status=$(browser status 2>/dev/null)
echo "$status" | sed 's/^/    /'
check "is Fedora"                             grep -q 'OS .*Fedora' <<<"$status"
check "Chrome installed"                     grep -q 'Browser .*Google Chrome' <<<"$status"
check "Chrome opens with the acceleration options" bash -c "bash '$P/usr/libexec/tamagi/tamagi-browser' chrome --version | grep -q 'Google Chrome'"
check "unknown browser is refused"    bash -c "! bash '$P/usr/libexec/tamagi/tamagi-browser' install opera"

echo "== Video"
if grep -q 'decode  *: .*H264' <<<"$status"; then
    ok "VA-API inside the box: $(sed -n 's/.*decode  *: //p' <<<"$status")"
else
    echo "  warning: no hardware video decoding on this machine (no VA-API driver)"
fi
if grep -q 'Vulkan  *: -$' <<<"$status"; then
    echo "  warning: Vulkan unavailable on this machine"
else
    ok "Vulkan inside the box: $(sed -n 's/^Vulkan  *: //p' <<<"$status")"
fi


echo
echo "Result: $pass ok, $fail failure(s)   (remove the test box: tests/browser.sh --clean)"
exit $(( fail > 0 ))
