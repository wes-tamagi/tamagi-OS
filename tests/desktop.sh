#!/usr/bin/bash
# Desktop test, INSIDE the image container: starts the COSMIC session on a
# virtual X server, checks the components and saves /out/desktop.png.
#   just test-desktop
# Without logind or a GPU COSMIC shows the lock screen; the test proves that
# the compositor and the session components come up with Tamagi defaults.
set -uo pipefail

dnf5 -y -q install xorg-x11-server-Xvfb dbus-daemon ImageMagick libxkbcommon-x11 >/dev/null 2>&1 \
    || { echo "could not install the test dependencies"; exit 1; }
useradd -m tester 2>/dev/null || true
mkdir -p /out /run/dbus && chmod 777 /out
[[ -e /var/run ]] || ln -s ../run /var/run
dbus-daemon --system --fork

cat > /tmp/session.sh <<'SESSION'
export XDG_RUNTIME_DIR=/tmp/xdg-tester DISPLAY=:9 XDG_CURRENT_DESKTOP=COSMIC \
       XDG_SESSION_TYPE=wayland LIBGL_ALWAYS_SOFTWARE=1
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
Xvfb :9 -screen 0 1920x1080x24 >/dev/null 2>&1 &
sleep 2
cosmic-session >/tmp/cosmic.log 2>&1 &
sleep 30
fail=0
for proc in cosmic-comp cosmic-panel cosmic-bg cosmic-launcher cosmic-settings-daemon cosmic-notifications; do
    # -f, not -x: the kernel truncates the process name to 15 characters
    if pgrep -f "(^|/)$proc( |$)" >/dev/null; then echo "  $proc: running"; else echo "  $proc: did NOT start"; fail=1; fi
done
import -window root /out/desktop.png 2>/dev/null && echo "  screenshot: /out/desktop.png"
sed 's/\x1b\[[0-9;]*m//g' /tmp/cosmic.log | grep -iE 'panic|shortcuts.*(error|invalid)' | head -5
exit $fail
SESSION
runuser -u tester -- dbus-run-session -- bash /tmp/session.sh 2>/dev/null
rc=$?
echo
[[ $rc -eq 0 ]] && echo "RESULT: ok — the COSMIC session comes up with Tamagi defaults" || echo "RESULT: FAIL"
exit $rc
