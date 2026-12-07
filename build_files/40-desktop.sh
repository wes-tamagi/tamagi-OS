#!/usr/bin/bash
# KDE Plasma desktop: login screen, lean wallpapers and per-edition defaults
# (Tamagi-DxAI or SKL). System-wide defaults live in /etc/xdg (the user's
# ~/.config always wins) and in the org.tamagi.desktop look-and-feel package
# (colours, icons, wallpaper and the panel layout of a new user).

EDITION=${TAMAGI_EDITION:-dxai}
LNF=/usr/share/plasma/look-and-feel/org.tamagi.desktop

systemctl enable plasmalogin.service
systemctl set-default graphical.target

# ── Lean wallpapers (v1.5 diet) ──
# Instead of 48 4K PNGs (8 styles x 6 themes), we render at 2560px only:
#   - ipe and ipe-light: mon, waves and seigaiha (6 files)
#   - tamagi, gruvbox, nord, tokyo-night: mon (4 files, so switching theme keeps the wallpaper)
# Total: 10 light PNGs (>75% savings in /usr/share/backgrounds/tamagi).
WALL_SVG=/tmp/tamagi-wallpapers
python3 /ctx/build_files/make-wallpapers.py /usr/share/tamagi/themes "$WALL_SVG" /tmp/tamagi-wallpapers.xml
mkdir -p /usr/share/backgrounds/tamagi
render_wall() {
    local svg="$WALL_SVG/$1.svg"
    [[ -f $svg ]] || { echo "SVG missing: $svg" >&2; exit 1; }
    python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$svg"
    rsvg-convert -w 2560 "$svg" -o "/usr/share/backgrounds/tamagi/$1.png"
}
for w in ipe ipe-mon ipe-seigaiha ipe-light ipe-light-mon ipe-light-seigaiha tamagi-mon gruvbox-mon nord-mon tokyo-night-mon; do
    render_wall "$w"
done
# On SKL, remove the extra illustrated wallpapers to slim down further.
[[ $EDITION == skl ]] && rm -rf /usr/share/backgrounds/tamagi/art

# Plasma wallpaper package: Ipê crest, with the light variant for light
# colour schemes (Plasma picks images_dark/ when the scheme is dark).
WP=/usr/share/wallpapers/Tamagi
install -d "$WP/contents/images" "$WP/contents/images_dark"
size=$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print("%dx%d" % struct.unpack(">II", d[16:24]))' /usr/share/backgrounds/tamagi/ipe-light-mon.png)
ln -sf /usr/share/backgrounds/tamagi/ipe-light-mon.png "$WP/contents/images/$size.png"
ln -sf /usr/share/backgrounds/tamagi/ipe-mon.png "$WP/contents/images_dark/$size.png"
cat > "$WP/metadata.json" <<'JSON'
{
    "KPlugin": {
        "Authors": [ { "Name": "Tamagi OS" } ],
        "Id": "Tamagi",
        "License": "CC-BY-SA-4.0",
        "Name": "Tamagi Ipê"
    }
}
JSON

# ── Colour schemes (one per Tamagi theme, from Breeze) ──
python3 /ctx/build_files/make-plasma-themes.py /usr/share/tamagi/themes /usr/share/color-schemes
n_conf=$(find /usr/share/tamagi/themes -name '*.conf' | wc -l)
[[ $(find /usr/share/color-schemes -name 'Tamagi*.colors' | wc -l) -eq $n_conf ]] \
    || { echo "failed to generate a Plasma colour scheme for some Tamagi theme" >&2; exit 1; }
grep -q '^BackgroundNormal=22,33,28$' /usr/share/color-schemes/TamagiIpe.colors \
    || { echo "TamagiIpe.colors does not carry the Ipê background" >&2; exit 1; }

# ── Windows & Keyboard ──

case "${TAMAGI_DEFAULT_LANG:-en}" in
    en) XKB_DEFAULT=us ;;
    pt) XKB_DEFAULT=br ;;
    *)  echo "TAMAGI_DEFAULT_LANG must be en or pt" >&2; exit 1 ;;
esac
echo "${TAMAGI_DEFAULT_LANG:-en}" > /usr/share/tamagi/default-lang
if [[ ${TAMAGI_DEFAULT_LANG:-en} == pt ]]; then
    echo 'LANG=pt_BR.UTF-8' > /etc/locale.conf
    echo 'KEYMAP=br-abnt2' > /etc/vconsole.conf
else
    echo 'LANG=en_US.UTF-8' > /etc/locale.conf
    echo 'KEYMAP=us' > /etc/vconsole.conf
fi
install -Dm644 /dev/stdin /etc/xdg/kxkbrc <<INI
[Layout]
LayoutList=${XKB_DEFAULT}
Use=true
INI
# No splash at login: Plymouth already covers the boot, and the desktop
# appears as soon as plasmashell has its panel.
install -Dm644 /dev/stdin /etc/xdg/ksplashrc <<'INI'
[KSplash]
Engine=none
Theme=None
INI
# KWin floats every window already (no automatic tiling in Plasma), so the
# COSMIC tiling exceptions for Tamagi's popups need no replacement.

# ── Fonts and Vector Icons (Papirus SVG + Breeze/Adwaita fallback + Roboto Flex + JetBrains Mono) ──
# Ensure Papirus, Papirus-Dark and Papirus-Light exist and inherit Breeze, Adwaita and hicolor
# (KDE-only icon names fall back to Breeze instead of a missing-icon triangle).
for ptheme in Papirus Papirus-Dark Papirus-Light; do
    tidx="/usr/share/icons/$ptheme/index.theme"
    if [[ ! -f $tidx && -d /usr/share/icons/Papirus ]]; then
        install -d "/usr/share/icons/$ptheme"
        cat > "$tidx" <<EOF
[Icon Theme]
Name=$ptheme
Comment=$ptheme icon theme
Inherits=Papirus,breeze,Adwaita,hicolor
Directories=
EOF
    elif [[ -f $tidx ]]; then
        if [[ $ptheme == Papirus ]]; then
            sed -i 's|^Inherits=.*|Inherits=breeze,Adwaita,hicolor|' "$tidx"
        else
            sed -i 's|^Inherits=.*|Inherits=Papirus,breeze,Adwaita,hicolor|' "$tidx"
        fi
    fi
done

# System-wide Plasma defaults: look-and-feel, colours, icons and fonts.
install -Dm644 /dev/stdin /etc/xdg/kdeglobals <<'INI'
[KDE]
LookAndFeelPackage=org.tamagi.desktop
widgetStyle=Breeze

[General]
ColorScheme=TamagiIpe
font=Roboto Flex,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1
menuFont=Roboto Flex,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1
toolBarFont=Roboto Flex,9,-1,5,400,0,0,0,0,0,0,0,0,0,0,1
smallestReadableFont=Roboto Flex,8,-1,5,400,0,0,0,0,0,0,0,0,0,0,1
fixed=JetBrains Mono,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1

[WM]
activeFont=Roboto Flex,10,-1,5,500,0,0,0,0,0,0,0,0,0,0,1

[Icons]
Theme=Papirus-Dark
INI
# The colours of the Ipê scheme themselves. ColorScheme= only names it: Plasma
# copies the colours into the user's kdeglobals at the first login, so a Qt
# window shown before that (the live installer under a bare KWin, the first
# login window on its first frame) would otherwise fall back to Breeze Light.
awk '/^\[/ { keep = ($0 ~ /^\[(Colors|ColorEffects):/) } keep' /usr/share/color-schemes/TamagiIpe.colors >> /etc/xdg/kdeglobals
grep -q '^\[Colors:Window\]' /etc/xdg/kdeglobals \
    || { echo "the Ipê colours did not reach /etc/xdg/kdeglobals" >&2; exit 1; }
install -Dm644 /dev/stdin /etc/dconf/db/local.d/10-tamagi-fonts <<'DCONF'
[org/gnome/desktop/interface]
font-name='Roboto Flex 11'
document-font-name='Roboto Flex 11'
monospace-font-name='JetBrains Mono 11'
icon-theme='Papirus-Dark'
DCONF
[[ -e /etc/dconf/profile/user ]] || printf 'user-db:user\nsystem-db:local\n' | install -Dm644 /dev/stdin /etc/dconf/profile/user
dconf update
# Plasma requires the static Noto Sans (kde-settings-plasma, plasma-integration)
# and the langpacks the variable one; two copies of one family made text vanish,
# so fontconfig hides the static files and only the variable family is used.
install -Dm644 /dev/stdin /etc/fonts/conf.d/09-tamagi-one-noto-sans.conf <<'XML'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <description>Tamagi: one Noto Sans (the variable one); hide the static copy Plasma pulls in</description>
  <selectfont>
    <rejectfont>
      <glob>/usr/share/fonts/google-noto/NotoSans-*</glob>
    </rejectfont>
  </selectfont>
</fontconfig>
XML
fc-cache -f >/dev/null
[[ $(fc-match -f '%{family}' sans-serif) == "Roboto Flex" ]] || { echo "sans-serif is not Roboto Flex" >&2; exit 1; }
[[ $(fc-list 'Roboto Flex' family | sort -u) == "Roboto Flex" ]] || { echo "Roboto Flex missing or duplicated" >&2; exit 1; }
# No CJK fallback check: the image ships en/pt/es/fr only and 90-finalize.sh removes
# google-noto-sans-cjk-fonts on purpose (owner decision; install CJK fonts on demand).

# ── Login screen, lock screen and power (per edition) ──
if [[ $EDITION == skl ]]; then
    # Passwordless student account (nopasswdlogin group): allows login/unlock without
    # asking for a password in Plasma Login; the admin account (wheel) still requires a password.
    printf 'g nopasswdlogin -\n' | install -Dm644 /dev/stdin /usr/lib/sysusers.d/tamagi-skl.conf
    getent group nopasswdlogin >/dev/null 2>&1 || groupadd -r nopasswdlogin
    for pamname in plasmalogin kde; do
        src="/etc/pam.d/$pamname"
        [[ -f $src ]] || src="/usr/lib/pam.d/$pamname"
        if [[ -f $src ]]; then
            [[ -f /etc/pam.d/$pamname ]] || install -Dm644 "$src" "/etc/pam.d/$pamname"
            if ! grep -q 'nopasswdlogin' "/etc/pam.d/$pamname"; then
                sed -i '1a auth       sufficient   pam_succeed_if.so user ingroup nopasswdlogin quiet_success' "/etc/pam.d/$pamname"
            fi
        fi
    done
    # Chromebook experience: the screen dims without trapping the student at a password screen.
    install -Dm644 /dev/stdin /etc/xdg/powerdevilrc <<'INI'
[AC][Display]
TurnOffDisplayIdleTimeoutSec=600

[AC][SuspendAndShutdown]
AutoSuspendAction=0

[Battery][Display]
TurnOffDisplayIdleTimeoutSec=600

[Battery][SuspendAndShutdown]
AutoSuspendAction=1
AutoSuspendIdleTimeoutSec=1800
INI
    install -Dm644 /dev/stdin /etc/xdg/kscreenlockerrc <<'INI'
[Daemon]
Autolock=false
LockOnResume=false
INI
    # KDE Kiosk for the student session only (tamagi-skl panel-lock points the
    # student's XDG_CONFIG_DIRS here): the panel and desktop cannot be unlocked
    # for editing, and settings that would escape the school setup are hidden.
    install -Dm644 /dev/stdin /usr/share/tamagi/skl-kiosk/kdeglobals <<'INI'
[KDE Action Restrictions][$i]
plasma/plasmashell/unlockedDesktop=false
plasma/allow_configure_when_locked=false
action/switch_user=false
INI
fi

MENU_ICON=/usr/share/tamagi/menu/tamagi-start-symbolic.svg
[[ -f $MENU_ICON ]] || { echo "missing menu icon: $MENU_ICON" >&2; exit 1; }
rsvg-convert "$MENU_ICON" -o /tmp/menu-icon-check.png && [[ -s /tmp/menu-icon-check.png ]] && rm -f /tmp/menu-icon-check.png

# ── System WebApps and per-edition favorites (written into the panel layout below) ──
if [[ $EDITION == skl ]]; then
    # SKL (Chromebook experience): WebApp shortcuts (Google Classroom,
    # Drive, Docs, Sheets, Slides and Gemini) with --password-store=basic
    # (never asks for the keyring password) + automatic opening of maximized Chromium.
    cat > /usr/share/applications/tamagi-skl-classroom.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Google Classroom
Comment=Google Classroom (WebApp)
Exec=/usr/bin/chromium-browser --password-store=basic --no-first-run --no-default-browser-check --app=https://classroom.google.com --class=tamagi-skl-classroom
Icon=applications-education
Terminal=false
Categories=Education;
StartupWMClass=tamagi-skl-classroom
SingleMainWindow=true
DESKTOP
    cat > /usr/share/applications/tamagi-skl-drive.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Google Drive
Comment=Google Drive (WebApp)
Exec=/usr/bin/chromium-browser --password-store=basic --no-first-run --no-default-browser-check --app=https://drive.google.com --class=tamagi-skl-drive
Icon=folder-remote
Terminal=false
Categories=Office;
StartupWMClass=tamagi-skl-drive
SingleMainWindow=true
DESKTOP
    cat > /usr/share/applications/tamagi-skl-docs.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Google Docs
Comment=Google Docs (WebApp)
Exec=/usr/bin/chromium-browser --password-store=basic --no-first-run --no-default-browser-check --app=https://docs.google.com --class=tamagi-skl-docs
Icon=x-office-document
Terminal=false
Categories=Office;WordProcessor;
StartupWMClass=tamagi-skl-docs
SingleMainWindow=true
DESKTOP
    cat > /usr/share/applications/tamagi-skl-sheets.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Google Sheets
Name[pt_BR]=Google Planilhas
Name[pt]=Google Planilhas
Comment=Google Sheets (WebApp)
Exec=/usr/bin/chromium-browser --password-store=basic --no-first-run --no-default-browser-check --app=https://docs.google.com/spreadsheets --class=tamagi-skl-sheets
Icon=x-office-spreadsheet
Terminal=false
Categories=Office;Spreadsheet;
StartupWMClass=tamagi-skl-sheets
SingleMainWindow=true
DESKTOP
    cat > /usr/share/applications/tamagi-skl-slides.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Google Slides
Name[pt_BR]=Google Apresentações
Name[pt]=Google Apresentações
Comment=Google Slides (WebApp)
Exec=/usr/bin/chromium-browser --password-store=basic --no-first-run --no-default-browser-check --app=https://docs.google.com/presentation --class=tamagi-skl-slides
Icon=x-office-presentation
Terminal=false
Categories=Office;Presentation;
StartupWMClass=tamagi-skl-slides
SingleMainWindow=true
DESKTOP
    cat > /usr/share/applications/tamagi-skl-gemini.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Gemini
Comment=Google Gemini AI (WebApp)
Exec=/usr/bin/chromium-browser --password-store=basic --no-first-run --no-default-browser-check --app=https://gemini.google.com --class=tamagi-skl-gemini
Icon=applications-science
Terminal=false
Categories=Network;Education;
StartupWMClass=tamagi-skl-gemini
SingleMainWindow=true
DESKTOP
    cat > /etc/xdg/autostart/tamagi-skl-browser.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=SKL Browser
Comment=Start Chromium on student login
Exec=/usr/libexec/tamagi/skl-browser-launch
X-GNOME-Autostart-enabled=true
NoDisplay=true
DESKTOP

    # Default managed Chromium policy for SKL (Chromebook style):
    # - never saves passwords (PasswordManagerEnabled: false)
    # - school bookmarks bar always visible (BookmarkBarEnabled: true)
    # - destroys cookies/login on close (ClearBrowsingDataOnExitList)
    # - keeps history for exactly 15 days = 360 hours (BrowsingDataLifetime)
    install -Dm644 /dev/stdin /etc/chromium/policies/managed/tamagi-skl.json <<'JSON'
{
  "BrowserSignin": 0,
  "DefaultBrowserSettingEnabled": false,
  "MetricsReportingEnabled": false,
  "BookmarkBarEnabled": true,
  "SpellcheckEnabled": true,
  "TranslateEnabled": true,
  "IncognitoModeAvailability": 1,
  "DeveloperToolsAvailability": 2,
  "URLBlocklist": [
    "chrome://extensions",
    "chrome://settings/extensions"
  ],
  "PasswordManagerEnabled": false,
  "AutofillAddressEnabled": false,
  "AutofillCreditCardEnabled": false,
  "HomepageIsNewTabPage": false,
  "HomepageLocation": "https://classroom.google.com",
  "RestoreOnStartup": 4,
  "RestoreOnStartupURLs": [
    "https://classroom.google.com"
  ],
  "ClearBrowsingDataOnExitList": [
    "cookies_and_other_site_data",
    "password_signin",
    "autofill",
    "hosted_app_data"
  ],
  "BrowsingDataLifetime": [
    {
      "data_types": [
        "browsing_history",
        "download_history"
      ],
      "time_to_live_in_hours": 360
    }
  ],
  "ManagedBookmarks": [
    { "toplevel_name": "Escola" },
    { "name": "Google Classroom", "url": "https://classroom.google.com" },
    { "name": "Google Drive", "url": "https://drive.google.com" },
    { "name": "Google Docs", "url": "https://docs.google.com" },
    { "name": "Google Planilhas", "url": "https://docs.google.com/spreadsheets" },
    { "name": "Google Apresentações", "url": "https://docs.google.com/presentation" },
    { "name": "Gemini", "url": "https://gemini.google.com" }
  ]
}
JSON

    MENU_FAVORITES=(tamagi-browser tamagi-skl-classroom tamagi-skl-drive tamagi-skl-docs tamagi-skl-sheets
                    tamagi-skl-slides tamagi-skl-gemini org.onlyoffice.desktopeditors org.turbowarp.TurboWarp
                    org.kde.okular org.kde.dolphin)
    PANEL_LAUNCHERS=(tamagi-browser tamagi-skl-classroom tamagi-skl-docs tamagi-skl-sheets tamagi-skl-slides
                     tamagi-skl-gemini org.kde.dolphin org.onlyoffice.desktopeditors)
else
    # Tamagi-DxAI: pre-configured Lark Suite WebApp (100% compatible with public
    # GHCR; the on-demand native installer is also at `tamagi pkg lark`).
    cat > /usr/share/applications/tamagi-lark.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Lark Suite
Comment=Lark Suite workspace (WebApp; native RPM via tamagi pkg lark)
Exec=/usr/libexec/tamagi/tamagi-browser app --app=https://www.larksuite.com --class=tamagi-lark
Icon=tamagi-lark
Terminal=false
Categories=Office;Network;InstantMessaging;
StartupWMClass=tamagi-lark
SingleMainWindow=true
DESKTOP
    MENU_FAVORITES=(tamagi-browser org.kde.dolphin org.kde.konsole tamagi-agent systemsettings)
    PANEL_LAUNCHERS=(tamagi-browser org.kde.dolphin org.kde.konsole tamagi-agent org.kde.kate systemsettings)
    # Tamagi-DxAI ships native Steam and gamescope: register the Tamagi Gaming (HDR) session at login.
    if [[ -f /usr/share/tamagi/layer-overlays/gaming/usr/share/wayland-sessions/tamagi-gaming.desktop ]]; then
        install -Dm644 /usr/share/tamagi/layer-overlays/gaming/usr/share/wayland-sessions/tamagi-gaming.desktop \
            /usr/share/wayland-sessions/tamagi-gaming.desktop
    fi
fi

# ── Look-and-feel package: defaults + panel layout of a new user ──
# Built from Breeze (shipped with Plasma); only the defaults and the layout are ours.
rm -rf "$LNF"
cp -a /usr/share/plasma/look-and-feel/org.kde.breeze.desktop "$LNF"
rm -rf "$LNF/contents/layouts" "$LNF/contents/previews"
install -d "$LNF/contents/layouts"
cat > "$LNF/metadata.json" <<'JSON'
{
    "KPackageStructure": "Plasma/LookAndFeel",
    "KPlugin": {
        "Authors": [ { "Name": "Tamagi OS" } ],
        "Description": "Tamagi Ipê: Breeze with Tamagi colours, Papirus icons and the Tamagi panel",
        "Id": "org.tamagi.desktop",
        "License": "GPL-2.0-or-later",
        "Name": "Tamagi"
    }
}
JSON
cat > "$LNF/contents/defaults" <<'INI'
[kdeglobals][KDE]
widgetStyle=Breeze

[kdeglobals][General]
ColorScheme=TamagiIpe

[kdeglobals][Icons]
Theme=Papirus-Dark

[plasmarc][Theme]
name=default

[Wallpaper]
Image=Tamagi

[kcminputrc][Mouse]
cursorTheme=breeze_cursors

[kwinrc][org.kde.kdecoration2]
library=org.kde.breeze
theme=Breeze

[ksplashrc][KSplash]
Engine=none
Theme=None
INI
json_list() { local first=1; printf '['; for x in "$@"; do (( first )) || printf ', '; first=0; printf '"%s"' "$x"; done; printf ']'; }
PAGER=true AIWIDGET=true
# SKL: no pager and no local AI (the student panel is locked and lean).
[[ $EDITION == skl ]] && PAGER=false AIWIDGET=false
cat > "$LNF/contents/layouts/org.kde.plasma.desktop-layout.js" <<JS
// Tamagi panel: one panel at the bottom; start menu with Tamagi's icon,
// pinned apps, tray, clock in the locale format. Generated by build_files/40-desktop.sh.
var tamagi = {
    icon: "$MENU_ICON",
    favorites: $(json_list "${MENU_FAVORITES[@]}"),
    launchers: $(json_list "${PANEL_LAUNCHERS[@]}"),
    pager: $PAGER,
    aiwidget: $AIWIDGET
};

var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    desktopsArray[j].wallpaperPlugin = "org.kde.image";
}

var panel = new Panel;
panel.location = "bottom";
panel.height = 2 * Math.ceil(gridUnit * 2.5 / 2);

var menu = panel.addWidget("org.kde.plasma.kickoff");
menu.currentConfigGroup = ["General"];
menu.writeConfig("icon", tamagi.icon);
menu.writeConfig("favoritesPortedToKAstats", false);
menu.writeConfig("favorites", tamagi.favorites.map(function (id) { return id + ".desktop"; }));

if (tamagi.pager) {
    panel.addWidget("org.kde.plasma.pager");
}
var tasks = panel.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", tamagi.launchers.map(function (id) { return "applications:" + id + ".desktop"; }));

panel.addWidget("org.kde.plasma.marginsseparator");
if (tamagi.aiwidget) {
    // Local AI state (system_files/usr/share/plasma/plasmoids/org.tamagi.aistatus).
    panel.addWidget("org.tamagi.aistatus");
}
panel.addWidget("org.kde.plasma.systemtray");
var clock = panel.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
// 1 = follow the locale: AM/PM in English (US), 24 hours otherwise.
clock.writeConfig("use24hFormat", 1);
if (tamagi.pager) {
    panel.addWidget("org.kde.plasma.showdesktop");
}
JS
for id in "${MENU_FAVORITES[@]}" "${PANEL_LAUNCHERS[@]}"; do
    [[ -f /usr/share/applications/$id.desktop ]] && continue
    grep -qE "^flathub +$id " /usr/share/tamagi/flatpaks.list && continue
    echo "pinned app $id is neither in the image nor in flatpaks.list" >&2; exit 1
done

# ── Tamagi shortcuts on top of the Plasma defaults ──
# Each Tamagi command is a hidden .desktop file (KGlobalAccel launches
# services by desktop id); the keys go to /etc/xdg/kglobalshortcutsrc, the
# system layer of the file KGlobalAccel reads, so a user's own change wins.
POPUP=/usr/libexec/tamagi/popup
TAMAGI_KEYS=(
    "terminal|Terminal|Meta+Return|/usr/libexec/tamagi/term"
    "start-menu|Start menu|Meta+Space|/usr/libexec/tamagi/start-menu"
    "ai|Local AI agent|Meta+Shift+A|$POPUP tamagi ai ask"
    "keys|Keyboard shortcuts|Meta+K|$POPUP tamagi sys desktop keys"
    "monitor-tui|System monitor (btm)|Meta+Shift+T|$POPUP btm"
    "nvim|Neovim (dev box)|Meta+Shift+N|$POPUP --tile /usr/libexec/tamagi/dev-tool nvim"
    "lazygit|Lazygit (dev box)|Meta+Shift+G|$POPUP --tile /usr/libexec/tamagi/dev-tool lazygit"
    "db|Databases|Meta+Shift+D|$POPUP tamagi dev db"
    "ocr|Copy text from an area (OCR)|Shift+Print|tamagi sys desktop capture text"
    "record|Record the screen / stop|Alt+Print|tamagi sys desktop capture record"
    "office|OnlyOffice|Meta+Shift+O|/usr/libexec/tamagi/open-or-install org.onlyoffice.desktopeditors"
    "monitor|System Monitor|Meta+Shift+M|plasma-systemmonitor"
    "privacy|Privacy mode (on/off)|Meta+Ctrl+P|tamagi sys shield privacy"
)
{
    echo "# Tamagi defaults (build_files/40-desktop.sh); System Settings › Shortcuts changes them per user."
    for k in "${TAMAGI_KEYS[@]}"; do
        IFS='|' read -r id name key cmd <<<"$k"
        cat > "/usr/share/applications/tamagi-key-$id.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Tamagi: $name
Exec=$cmd
Icon=input-keyboard
NoDisplay=true
X-KDE-Shortcuts=$key
DESKTOP
        printf '\n[services][tamagi-key-%s.desktop]\n_launch=%s\n' "$id" "$key"
    done
    cat <<'INI'

[services][tamagi-browser.desktop]
_launch=Meta+B

[services][org.kde.krunner.desktop]
_launch=Meta+A	Meta+Alt+Space	Alt+Space	Alt+F2	Search

[services][org.kde.spectacle.desktop]
FullScreenScreenShot=none

[kwin]
Window Close=Meta+W	Alt+F4,Alt+F4,Close Window
Overview=Meta+Tab,Meta+W,Toggle Overview
Window Fullscreen=Meta+F,,Make Window Fullscreen

[KDE Keyboard Layout Switcher]
Switch to Next Keyboard Layout=Meta+Ctrl+Space,Meta+Alt+K,Switch to Next Keyboard Layout
INI
} > /etc/xdg/kglobalshortcutsrc
dups=$(grep -oP '^(_launch|[^=]+)=\K[^,]+' /etc/xdg/kglobalshortcutsrc | tr '\t' '\n' | grep -v '^none$' | sort | uniq -d)
[[ -z $dups ]] || { echo "the same key is bound twice: $dups" >&2; exit 1; }
echo "Plasma shortcuts: ${#TAMAGI_KEYS[@]} from Tamagi applied"

# Konsole, the system terminal: the Tamagi profile (Ipê colours, JetBrains
# Mono) as the default for every user; tamagi-theme keeps a per-user copy in
# step with the theme and the font chosen later.
XDG_CONFIG_HOME=/tmp/konsole-build /usr/libexec/tamagi/tamagi-theme konsole ipe /usr/share/konsole
rm -rf /tmp/konsole-build
install -Dm644 /dev/stdin /etc/xdg/konsolerc <<'INI'
[Desktop Entry]
DefaultProfile=Tamagi.profile

[KonsoleWindow]
RememberWindowSize=true
INI
grep -q '^Color=22,33,28$' /usr/share/konsole/Tamagi.colorscheme \
    || { echo "the Konsole Tamagi scheme does not carry the Ipê background" >&2; exit 1; }

install -Dm644 /dev/stdin /etc/xdg/xdg-terminals.list <<'LIST'
org.kde.konsole.desktop
foot.desktop
LIST

if [[ -f /etc/chromium/chromium.conf ]] && ! grep -q '/etc/chromium/tamagi.conf' /etc/chromium/chromium.conf; then
    printf '\n# Tamagi OS defaults (Wayland/PipeWire, hardware decode, edition-aware OAuth2)\n[[ -f /etc/chromium/tamagi.conf ]] && . /etc/chromium/tamagi.conf\n' >> /etc/chromium/chromium.conf
fi
bash -n /etc/chromium/chromium.conf /etc/chromium/tamagi.conf

for icondir in /usr/share/icons/hicolor /usr/share/icons/Papirus /usr/share/icons/Papirus-Dark /usr/share/icons/Papirus-Light; do
    [[ -d $icondir ]] && gtk-update-icon-cache -f "$icondir" 2>/dev/null || true
done

for f in /usr/share/applications/tamagi-*.desktop /usr/share/applications/org.tamagi.Menu.desktop \
         /usr/share/tamagi/desktop/*.desktop \
         /etc/xdg/autostart/tamagi-*.desktop; do
    [[ -f $f ]] || continue
    desktop-file-validate "$f"
done
