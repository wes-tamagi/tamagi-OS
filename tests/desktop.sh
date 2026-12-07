#!/usr/bin/bash
# Desktop test, INSIDE the image container: starts KWin (virtual backend, no
# GPU) with plasmashell for a brand-new user, checks that the session
# components come up and that Plasma applied Tamagi's look-and-feel layout
# (start menu icon, pinned apps), and saves /out/desktop.png.
#   just test-desktop
set -uo pipefail

dnf5 -y -q install dbus-daemon >/dev/null 2>&1 \
    || { echo "could not install the test dependencies"; exit 1; }
useradd -m tester 2>/dev/null || true
mkdir -p /out /run/dbus && chmod 777 /out && rm -f /out/desktop.png
[[ -e /var/run ]] || ln -s ../run /var/run
dbus-daemon --system --fork

cat > /tmp/session.sh <<'SESSION'
export XDG_RUNTIME_DIR=/tmp/xdg-tester XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=wayland \
       KDE_FULL_SESSION=true LIBGL_ALWAYS_SOFTWARE=1 QT_QPA_PLATFORM=wayland WAYLAND_DISPLAY=wayland-tamagi
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
# As startplasma does: D-Bus-activated services (kactivitymanagerd, kded) need
# the session's display, or they abort and plasmashell never builds the panel.
dbus-update-activation-environment XDG_RUNTIME_DIR XDG_CURRENT_DESKTOP XDG_SESSION_TYPE \
    KDE_FULL_SESSION LIBGL_ALWAYS_SOFTWARE QT_QPA_PLATFORM WAYLAND_DISPLAY
kwin_wayland --virtual --width 1920 --height 1080 --socket wayland-tamagi >/tmp/kwin.log 2>&1 &
sleep 8
plasmashell >/tmp/plasmashell.log 2>&1 &
sleep 30
fail=0
for proc in kwin_wayland plasmashell; do
    if pgrep -f "(^|/)$proc( |$)" >/dev/null; then echo "  $proc: running"; else echo "  $proc: did NOT start"; fail=1; fi
done
A=$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc
if grep -q "^icon=/usr/share/tamagi/menu/tamagi-start-symbolic.svg" "$A" 2>/dev/null; then
    echo "  start menu: Tamagi icon"
else
    echo "  start menu: Tamagi layout NOT applied"; fail=1
fi
if grep -q "^launchers=applications:tamagi-browser.desktop,applications:org.kde.dolphin.desktop" "$A" 2>/dev/null; then
    echo "  panel: Tamagi apps pinned"
else
    echo "  panel: pinned apps missing"; fail=1
fi
# The Local AI widget sits on the DxAI panel and its QML loads cleanly.
if [[ $(cat /usr/share/tamagi/edition 2>/dev/null) != skl ]]; then
    if grep -q "^plugin=org.tamagi.aistatus" "$A" 2>/dev/null && ! grep -E "org.tamagi.aistatus.*(rror|is not a type|not installed)" /tmp/plasmashell.log; then
        echo "  panel: Local AI widget loaded"
    else
        echo "  panel: Local AI widget missing or broken"; grep -i "aistatus" /tmp/plasmashell.log | head -5; fail=1
    fi
fi
# Update from COSMIC, in the live session: the old dock's apps join the panel
# (COSMIC ids mapped, unknown apps skipped) and the migration runs only once.
F=$HOME/.config/cosmic/com.system76.CosmicAppList/v1
mkdir -p "$F" && printf '[\n    "com.system76.CosmicFiles",\n    "org.kde.spectacle",\n    "no.such.app",\n]\n' > "$F/favorites"
rm -f "$HOME/.local/state/tamagi/plasma-migrated"
/usr/libexec/tamagi/cosmic-to-plasma
pins=""
for _ in $(seq 15); do
    pins=$(/usr/libexec/tamagi/plasma-pin list | tr '\n' ' ')
    [[ $pins == *org.kde.spectacle* ]] && break
    sleep 2
done
if [[ $pins == *org.kde.spectacle* && $pins != *no.such.app* && $(grep -o 'org.kde.dolphin' <<<"$pins" | wc -l) -eq 1 \
      && -e $HOME/.local/state/tamagi/plasma-migrated ]]; then
    echo "  update from COSMIC: dock apps pinned in the live panel"
else
    echo "  update from COSMIC: dock NOT carried over [$pins]"; fail=1
fi
# The installer's keyboard choice (welcome apply_keyboard): kwriteconfig6
# --notify on kxkbrc must switch KWin's layout at once, also back to the
# system default, so passwords are typed with the layout the installed
# system will use.
kb() {
    kwriteconfig6 --notify --file kxkbrc --group Layout --key LayoutList "$1"
    kwriteconfig6 --notify --file kxkbrc --group Layout --key VariantList "$2"
    kwriteconfig6 --notify --file kxkbrc --group Layout --key Use true
    sleep 3
    busctl --user call org.kde.keyboard /Layouts org.kde.KeyboardLayouts getLayoutsList 2>&1
}
to_br=$(kb br "") to_intl=$(kb us intl) back=$(kb us "")
if [[ $to_br == *'"br"'* && $to_intl == *intl* && $back == *'"English (US)"'* ]]; then
    echo "  keyboard: installer choice applied live (br, us intl, back to us)"
else
    echo "  keyboard: installer choice NOT applied [$to_br | $to_intl | $back]"; fail=1
fi
timeout 20 spectacle --background --nonotify --fullscreen --output /out/desktop.png >/dev/null 2>&1 \
    && echo "  screenshot: /out/desktop.png"
grep -iE 'error.*(layout|look.?and.?feel)|ReferenceError|TypeError' /tmp/plasmashell.log | head -5
exit $fail
SESSION
runuser -u tester -- dbus-run-session -- bash /tmp/session.sh 2>/dev/null
rc=$?
echo
[[ $rc -eq 0 ]] && echo "RESULT: ok — the Plasma session comes up with Tamagi defaults" || echo "RESULT: FAIL"
exit $rc
