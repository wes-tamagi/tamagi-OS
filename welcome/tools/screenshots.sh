#!/usr/bin/bash
# Walks tamagi-welcome without a monitor (Qt offscreen) and saves a PNG of
# each page. Runs inside the Tamagi image itself, so the windows use the Qt,
# Kirigami, Breeze icons, fonts, colour schemes and translations the system
# really has:
#   podman run --rm -v ./welcome/tools:/tools:ro -v ./out:/shots:z IMAGE \
#       bash /tools/screenshots.sh [scenario…]
# Each scenario is a script the window runs itself (src/script_qobject.rs:
# act / type / click / size / shot / wait / state / quit): no compositor, no
# pointer coordinates. The back ends are the stubs in tools/stubs: nothing is
# installed.
#   THEME=dark|light   the Ipê colour scheme, dark (the default) or light
#   BIN                the binary (default: the image's /usr/bin/tamagi-welcome)
#   OUT                where the PNGs go (default: /shots)
set -u
TOOLS=$(cd "$(dirname "$0")" && pwd)
: "${BIN:=/usr/bin/tamagi-welcome}" "${OUT:=/shots}" "${THEME:=dark}"
STUBS=$TOOLS/stubs
ORIGINAL_PATH=$PATH
FAILED=0

fail() { echo "  FAIL: $*"; FAILED=1; }

# session: a fresh home with the colour scheme, stubs first on PATH.
session() {
    export HOME XDG_RUNTIME_DIR
    HOME=$(mktemp -d) XDG_RUNTIME_DIR=$(mktemp -d)
    chmod 700 "$XDG_RUNTIME_DIR"
    export PATH="$STUBS:$ORIGINAL_PATH" STUB_LOG="$HOME/stub.log"
    # As in a Plasma session (the live installer session says DesktopNames=KDE):
    # the KDE platform theme brings the colour scheme and the fonts.
    export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1 LANG=C.UTF-8
    export XDG_CURRENT_DESKTOP=KDE QT_QPA_PLATFORMTHEME=kde
    unset TAMAGI_LANG LC_ALL LC_MESSAGES XDG_CONFIG_HOME
    mkdir -p "$HOME/.config"
    if [[ $THEME == light ]]; then
        # KColorScheme reads the colours from kdeglobals itself.
        { cat /usr/share/color-schemes/TamagiIpeLight.colors; printf '\n[General]\nColorScheme=TamagiIpeLight\n'; } > "$HOME/.config/kdeglobals"
    fi
}

# run <script> [args…]: runs the window with that script; its stdout in
# $HOME/out.log, the exit code in $RC. QML warnings fail the scenario.
run() {
    local script=$1; shift
    printf '%s\n' "$script" > "$HOME/script"
    # A private session bus when the tools for one are there (the image runs
    # dbus-broker and has no dbus-run-session; the window works without it).
    local bus=(); command -v dbus-run-session >/dev/null && bus=(dbus-run-session --)
    TAMAGI_WELCOME_SCRIPT=$HOME/script TAMAGI_WELCOME_SHOTS=$OUT timeout 90 "${bus[@]}" "$BIN" "$@" >"$HOME/out.log" 2>"$HOME/err.log"
    RC=$?
    grep -h '\.png$' "$HOME/out.log"
    if grep -E 'qrc:/|ReferenceError|TypeError|Unable to assign' "$HOME/err.log"; then
        fail "QML warnings"
    fi
    (( RC != 124 )) || fail "the window did not close (timeout)"
}

# Every page, in English, with the encrypted-disk question.
pages() {
    echo "pages (English, $THEME)"
    session
    TAMAGI_WELCOME_TPM=1 STUB_SLEEP=1 run "
wait 800
shot 1-welcome
act next
shot 2-apps
click item-org.libreoffice.LibreOffice
shot 2b-apps-ticked
act next
shot 2c-drivers
act next
shot 3-browser
click browser-1
shot 3b-browser-chrome
act next
click tpm
shot 5-disk
act next
shot 6-review
act next
wait 2500
shot 7-installing
wait 14000
shot 8-done
act next" --force
    grep -q 'tamagi pkg --actions' "$STUB_LOG" || fail "nothing was installed"
    grep -qi 'libreoffice' "$STUB_LOG" || fail "the ticked LibreOffice was not installed"
    [[ -e $HOME/.config/tamagi/firstrun-done ]] || fail "no stamp"
}

# The default path: Next on every page (the basics ticked by default, no browser).
defaults() {
    echo "defaults (Next all the way)"
    session
    STUB_SLEEP=0.5 run "
wait 600
act next
act next
act next
act next
shot d6-review
act next
wait 8000
shot d8-done
act next" --force
    grep -q 'org.kde.kcalc' "$STUB_LOG" || fail "the default basics were not installed"
}

# A laptop panel: 1366x768.
laptop() {
    echo "laptop (1366x768)"
    session
    run "
size 1366 768
wait 600
act next
shot laptop-2-apps
act next
shot laptop-2c-drivers
act next
shot laptop-3-browser
quit" --force
}

# Portuguese: translated interface, categories and descriptions.
pt() {
    echo "pt (TAMAGI_LANG=pt)"
    session
    TAMAGI_LANG=pt run "
wait 600
shot pt-1-welcome
act next
shot pt-2-apps
act next
shot pt-2c-drivers
act next
shot pt-3-browser
quit" --force
}

# An installer fails: what the last page says.
failure() {
    echo "failure"
    session
    STUB_FAIL="Calculator" STUB_SLEEP=0.3 run "
wait 600
act next
act next
act next
act next
act next
wait 6000
shot fail-8-done
state problems
act next" --force
    grep -q 'state true' "$HOME/out.log" || fail "the failure was not reported"
}

# Skip on the first page: straight to the end, stamp written, nothing installed.
skip() {
    echo "skip"
    session
    run "
wait 600
act skip
wait 1500
shot skip-8-done
act next" --force
    ! grep -q -- '--actions' "$STUB_LOG" 2>/dev/null || fail "skip installed something"
    [[ -e $HOME/.config/tamagi/firstrun-done ]] || fail "no stamp after skip"
}

# The password dialog alone: prints what is typed, exit 1 on Cancel.
askpass() {
    echo "askpass"
    session
    run "
wait 600
type password s3cret
shot askpass
act answer" --askpass "[sudo] password for ana: "
    [[ $RC -eq 0 && $(grep -v '\.png$' "$HOME/out.log") == s3cret ]] || fail "askpass printed '$(cat "$HOME/out.log")' (exit $RC)"
    run "
wait 600
act cancel" --askpass "Password:"
    [[ $RC -eq 1 && ! -s $HOME/out.log ]] || fail "cancel: exit $RC, stdout '$(cat "$HOME/out.log")'"
}

# The installer of the live media (--install), with stub back ends: every
# page, then the answers file must hold what was typed.
installer() {
    echo "installer (--install, $THEME)"
    session
    export TAMAGI_SETUP_LSBLK="$STUBS/setup/lsblk.txt" TAMAGI_SETUP_BACKEND="$STUBS/setup/backend" TAMAGI_SETUP_DETECT="$STUBS/setup/detect" TAMAGI_SETUP_PRIV='' TAMAGI_SETUP_TPM=1
    STUB_SLEEP=0.6 run "
wait 800
shot i01-welcome
click lang-1
shot i01b-welcome-pt
act next
shot i02-region
type zoneQuery sao
shot i02b-region-search
act next
shot i03b-account-error
type fullname Ana Lima
type pass1 secret1
type pass2 secret1
shot i03c-account-filled
act next
shot i04-disk
click disk-1
wait 1500
shot i04b-disk-keep
click disk-0
wait 1500
shot i04c-disk-locked
type oldLuks oldpassword
click unlock
wait 1500
shot i04d-disk-unlocked
type pin1 246810
type pin2 246810
shot i05b-encryption-pin
act next
shot i06-review
act next
wait 1500
shot i07-installing
wait 6000
shot i08-done
state result
quit" --install
    local answers=$STUB_LOG.answers want left
    for want in LOCALE=pt_BR.UTF-8 KEYMAP=br-abnt2 TIMEZONE=America/Sao_Paulo USER=ana "FULLNAME=Ana Lima" LUKS_KEYFILE= LUKS_TPM=pin LUKS_TPM_PINFILE= PRESERVE_LUKS=1; do
        grep -q "^$want" "$answers" 2>/dev/null || fail "the answers lack $want"
    done
    grep -q 'state 0' "$HOME/out.log" || fail "the installation did not end well"
    for left in luks.key existing-luks.key tpm.pin answers; do
        [[ ! -e $XDG_RUNTIME_DIR/tamagi-install/$left ]] || fail "secret left behind: $left"
    done
    # Secure Boot guard on the Welcome page: warning shown, Next stays on step 1.
    session
    TAMAGI_SETUP_SECUREBOOT=1 STUB_SLEEP=0.4 run "
wait 800
shot i01c-secureboot
act next
shot i01d-secureboot-blocked
state page
quit" --install
    grep -q 'state "welcome"' "$HOME/out.log" || fail "Secure Boot did not keep the first page"
    unset TAMAGI_SETUP_LSBLK TAMAGI_SETUP_BACKEND TAMAGI_SETUP_DETECT TAMAGI_SETUP_PRIV TAMAGI_SETUP_TPM
}

mkdir -p "$OUT"
[[ $# -gt 0 ]] || set -- pages defaults laptop pt failure skip askpass
for scenario in "$@"; do "$scenario"; done
if (( FAILED )); then
    echo "RESULT: failed"
    exit 1
fi
echo "RESULT: ok"
