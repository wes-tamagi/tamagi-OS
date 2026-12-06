#!/usr/bin/bash
# COSMIC desktop: login screen, lean wallpapers and per-edition defaults
# (Tamagi-DxAI or Tamagi-SKL).

C=/usr/share/cosmic
EDITION=${TAMAGI_EDITION:-dxai}

systemctl enable cosmic-greeter.service
systemctl set-default graphical.target

rm -f /etc/xdg/autostart/com.system76.CosmicInitialSetup.desktop

# ── Lean wallpapers (v1.5 diet) ──
# Instead of 40 4K PNGs (8 styles x 5 themes), we render at 2560px only:
#   - ipe and ipe-light: mon, waves and seigaiha (6 files)
#   - gruvbox, nord, tokyo-night: mon (3 files, so switching theme keeps the wallpaper)
# Total: 9 light PNGs (>75% savings in /usr/share/backgrounds/tamagi).
WALL_SVG=/tmp/tamagi-wallpapers
python3 /ctx/build_files/make-wallpapers.py /usr/share/tamagi/themes "$WALL_SVG" /tmp/tamagi-wallpapers.xml
mkdir -p /usr/share/backgrounds/tamagi
render_wall() {
    local svg="$WALL_SVG/$1.svg"
    [[ -f $svg ]] || { echo "SVG missing: $svg" >&2; exit 1; }
    python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$svg"
    rsvg-convert -w 2560 "$svg" -o "/usr/share/backgrounds/tamagi/$1.png"
}
for w in ipe ipe-mon ipe-seigaiha ipe-light ipe-light-mon ipe-light-seigaiha gruvbox-mon nord-mon tokyo-night-mon; do
    render_wall "$w"
done
# On Tamagi-SKL, remove the extra illustrated wallpapers to slim down further.
# On Tamagi-DxAI, import the unbranded Pop!_OS/COSMIC space wallpapers
# (NASA/ESA) from the cosmic-wallpapers package and remove any variants with a logo.
if [[ $EDITION == skl || $EDITION == skl-os ]]; then
    rm -rf /usr/share/backgrounds/tamagi/art /usr/share/backgrounds/cosmic
else
    if [[ -d /usr/share/backgrounds/cosmic ]]; then
        find /usr/share/backgrounds/cosmic -maxdepth 2 -type f \
            \( -iname '*logo*' -o -iname '*pop*' -o -iname '*system76*' -o -iname '*cosmic*' \) \
            -delete 2>/dev/null || true
        while IFS= read -r wp; do
            [[ -f $wp ]] || continue
            ln -sf "$wp" "/usr/share/backgrounds/tamagi/$(basename "$wp")"
        done < <(find /usr/share/backgrounds/cosmic -maxdepth 2 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) | sort)
    fi
fi

for bg_dir in com.system76.CosmicBackground com.system76.CosmicBackground.Dark com.system76.CosmicBackground.Light; do
    bg_wall="/usr/share/backgrounds/tamagi/ipe-mon.png"
    [[ $bg_dir == *.Light ]] && bg_wall="/usr/share/backgrounds/tamagi/ipe-light-mon.png"
    mkdir -p "$C/$bg_dir/v1"
    cat > "$C/$bg_dir/v1/all" <<RON
(
    output: "all",
    source: Path("$bg_wall"),
    filter_by_theme: false,
    rotation_frequency: 3600,
    transition_duration: 500,
    filter_method: Lanczos,
    scaling_mode: Zoom,
    sampling_method: Alphanumeric,
)
RON
    echo true > "$C/$bg_dir/v1/same-on-all"
done

# ── COSMIC themes (.ron + thumbnails) ──
python3 /ctx/build_files/make-cosmic-themes.py /usr/share/tamagi/themes /usr/share/cosmic-themes
n_conf=$(find /usr/share/tamagi/themes -name '*.conf' | wc -l)
[[ $(find /usr/share/cosmic-themes -name 'tamagi-*.ron' | wc -l) -eq $n_conf ]] \
    || { echo "failed to generate a COSMIC theme for some Tamagi theme" >&2; exit 1; }
for conf in /usr/share/tamagi/themes/*.conf; do
    name=$(basename "$conf" .conf)
    rsvg-convert -w 768 -h 432 "$WALL_SVG/$name-mon.svg" -o "/usr/share/cosmic-themes/tamagi-$name.png"
done

THEME_TMP=$(mktemp -d)
for theme in ipe-light ipe; do
    XDG_CONFIG_HOME="$THEME_TMP" HOME="$THEME_TMP" timeout 60 \
        cosmic-settings appearance import "/usr/share/cosmic-themes/tamagi-$theme.ron" >/dev/null 2>&1 \
        || { echo "cosmic-settings did not import tamagi-$theme.ron" >&2; exit 1; }
done
compgen -G "$THEME_TMP/cosmic/com.system76.CosmicTheme.Dark.Builder/v*/bg_color" >/dev/null \
    && compgen -G "$THEME_TMP/cosmic/com.system76.CosmicTheme.Light.Builder/v*/bg_color" >/dev/null \
    || { echo "the theme import did not write the light and dark modes" >&2; exit 1; }
for d in "$THEME_TMP"/cosmic/com.system76.CosmicTheme.*; do
    [[ -n $(find "$d" -type f -print -quit) ]] || continue
    mkdir -p "$C/$(basename "$d")"
    cp -a "$d/." "$C/$(basename "$d")/"
done
echo "COSMIC default theme: Tamagi Ipê (dark) and Ipê Claro"

# ── Windows & Keyboard ──
if [[ $EDITION == skl || $EDITION == skl-os ]]; then
    echo false > "$C/com.system76.CosmicComp/v1/autotile"
else
    echo true > "$C/com.system76.CosmicComp/v1/autotile"
    echo Global > "$C/com.system76.CosmicComp/v1/autotile_behavior"
fi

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
cat > "$C/com.system76.CosmicComp/v1/xkb_config" <<RON
(
    rules: "",
    model: "",
    layout: "${XKB_DEFAULT}",
    variant: "",
    options: None,
    repeat_delay: 600,
    repeat_rate: 25,
)
RON

rules="$C/com.system76.CosmicSettings.WindowRules/v1/tiling_exception_defaults"
python3 - "$rules" <<'PY'
import sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read().rstrip()
assert text.endswith("]"), "tiling_exception_defaults changed format"
text = text[:-1].rstrip() + '\n\t// Tamagi\n\t(appid: "tamagi-popup", titles: [".*"]),\n\t(appid: "org.tamagi.Dns", titles: [".*"]),\n\t(appid: "org.tamagi.Welcome", titles: [".*"]),\n\t(appid: "zenity", titles: [".*"]),\n]\n'
open(path, "w", encoding="utf-8").write(text)
PY

sed -i 's|^\(\s*Terminal: \)"cosmic-term",|\1"/usr/libexec/tamagi/term",|' "$C/com.system76.CosmicSettings.Shortcuts/v1/system_actions"
grep -q 'Terminal: "/usr/libexec/tamagi/term"' "$C/com.system76.CosmicSettings.Shortcuts/v1/system_actions" \
    || { echo "COSMIC system_actions changed format" >&2; exit 1; }

# ── Files (COSMIC Files): grid, folders first ──
F="$C/com.system76.CosmicFiles/v1"
mkdir -p "$F"
rm -f "$F/tab"
cat > "$F/tab" <<'RON'
(
    folders_first: true,
    icon_sizes: (
        list: 100,
        grid: 100,
    ),
    show_hidden: false,
    single_click: false,
    view: Grid,
)
RON

# ── Fonts and Vector Icons (Papirus SVG + Cosmic/Adwaita fallback + Roboto Flex + JetBrains Mono) ──
# Ensure Papirus, Papirus-Dark and Papirus-Light exist and inherit Cosmic, Pop, Adwaita and hicolor
# (fixes missing icons / exclamation triangle in the panel, settings and palette).
for ptheme in Papirus Papirus-Dark Papirus-Light; do
    tidx="/usr/share/icons/$ptheme/index.theme"
    if [[ ! -f $tidx && -d /usr/share/icons/Papirus ]]; then
        install -d "/usr/share/icons/$ptheme"
        cat > "$tidx" <<EOF
[Icon Theme]
Name=$ptheme
Comment=$ptheme icon theme
Inherits=Papirus,Cosmic,Pop,Adwaita,hicolor
Directories=
EOF
    elif [[ -f $tidx ]]; then
        if [[ $ptheme == Papirus ]]; then
            sed -i 's|^Inherits=.*|Inherits=Cosmic,Pop,Adwaita,hicolor|' "$tidx"
        else
            sed -i 's|^Inherits=.*|Inherits=Papirus,Cosmic,Pop,Adwaita,hicolor|' "$tidx"
        fi
    fi
done

install -d "$C/com.system76.CosmicTk/v1"
rm -f "$C/com.system76.CosmicTk/v1/interface_font" "$C/com.system76.CosmicTk/v1/monospace_font" "$C/com.system76.CosmicTk/v1/icon_theme"
echo '(family: "Roboto Flex", weight: Normal, stretch: Normal, style: Normal)' > "$C/com.system76.CosmicTk/v1/interface_font"
echo '(family: "JetBrains Mono", weight: Normal, stretch: Normal, style: Normal)' > "$C/com.system76.CosmicTk/v1/monospace_font"
echo '"Papirus-Dark"' > "$C/com.system76.CosmicTk/v1/icon_theme"
install -d "$C/com.system76.CosmicEdit/v1"
rm -f "$C/com.system76.CosmicEdit/v1/font_name"
echo '"JetBrains Mono"' > "$C/com.system76.CosmicEdit/v1/font_name"
grep -aq interface_font /usr/bin/cosmic-settings || { echo "this version's libcosmic no longer reads CosmicTk/interface_font" >&2; exit 1; }
install -Dm644 /dev/stdin /etc/dconf/db/local.d/10-tamagi-fonts <<'DCONF'
[org/gnome/desktop/interface]
font-name='Roboto Flex 11'
document-font-name='Roboto Flex 11'
monospace-font-name='JetBrains Mono 11'
icon-theme='Papirus-Dark'

[org/gnome/Ptyxis]
restore-session=false
interface-style='system'
use-system-font=true
DCONF
[[ -e /etc/dconf/profile/user ]] || printf 'user-db:user\nsystem-db:local\n' | install -Dm644 /dev/stdin /etc/dconf/profile/user
dconf update
rpm -q google-noto-sans-fonts >/dev/null 2>&1 && { echo "google-noto-sans-fonts (static) would duplicate the variable Noto Sans" >&2; exit 1; }
fc-cache -f >/dev/null
[[ $(fc-match -f '%{family}' sans-serif) == "Roboto Flex" ]] || { echo "sans-serif is not Roboto Flex" >&2; exit 1; }
[[ $(fc-list 'Roboto Flex' family | sort -u) == "Roboto Flex" ]] || { echo "Roboto Flex missing or duplicated" >&2; exit 1; }
# No CJK fallback check: the image ships en/pt/es/fr only and 90-finalize.sh removes
# google-noto-sans-cjk-fonts on purpose (owner decision; install CJK fonts on demand).

# ── Panel and Start Menu ──
if [[ $EDITION == skl || $EDITION == skl-os ]]; then
    /usr/libexec/tamagi/tamagi-panel defaults-skl "$C"
    # Passwordless student account (nopasswdlogin group): allows login/unlock without
    # asking for a password in cosmic-greeter; the admin account (wheel) still requires a password.
    printf 'g nopasswdlogin -\n' | install -Dm644 /dev/stdin /usr/lib/sysusers.d/tamagi-skl.conf
    getent group nopasswdlogin >/dev/null 2>&1 || groupadd -r nopasswdlogin
    for pamname in cosmic-greeter greetd; do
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
    install -d "$C/com.system76.CosmicIdle/v1"
    echo 'Some(600000)' > "$C/com.system76.CosmicIdle/v1/screen_off_time"
    echo 'None' > "$C/com.system76.CosmicIdle/v1/suspend_on_ac_time"
    echo 'Some(1800000)' > "$C/com.system76.CosmicIdle/v1/suspend_on_battery_time"
else
    /usr/libexec/tamagi/tamagi-panel defaults "$C"
fi
dock_changed=$(rpm -V cosmic-panel 2>/dev/null | grep 'CosmicPanel\.Dock/' | grep -c '^..5' || true)
[[ $dock_changed -eq 0 ]] || { echo "tamagi-panel changed the Dock defaults (hardlink)" >&2; exit 1; }

command -v cosmic-ext-classic-menu-applet >/dev/null || { echo "start menu applet not installed" >&2; exit 1; }
[[ -f /usr/share/applications/com.championpeak87.cosmic-ext-classic-menu.desktop ]] \
    || { echo "the menu applet changed its identifier" >&2; exit 1; }
MENU_ICON=/usr/share/tamagi/menu/tamagi-start-symbolic.svg
[[ -f $MENU_ICON ]] || { echo "missing menu icon: $MENU_ICON" >&2; exit 1; }
rsvg-convert "$MENU_ICON" -o /tmp/menu-icon-check.png && [[ -s /tmp/menu-icon-check.png ]] && rm -f /tmp/menu-icon-check.png
M="$C/com.championpeak87.cosmic-ext-classic-menu/v1"
mkdir -p "$M"
echo Retro > "$M/menu_layout"
echo Places > "$M/side_panel"
echo Bottom > "$M/search_field_position"
echo Favorites > "$M/featured_applications"
echo IconOnly > "$M/applet_button_style"
echo "\"$MENU_ICON\"" > "$M/button_icon"
echo true > "$M/focused_menu"
grep -aq focused_menu /usr/bin/cosmic-ext-classic-menu-applet \
    || { echo "the menu applet does not know focused_menu" >&2; exit 1; }

mkdir -p "$C/com.system76.CosmicAppletTime/v1"
echo true > "$C/com.system76.CosmicAppletTime/v1/military_time"

# ── System WebApps and per-edition favorites ──
if [[ $EDITION == skl || $EDITION == skl-os ]]; then
    # Tamagi-SKL / SKL (Chromebook experience): WebApp shortcuts (Google Classroom,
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
Name=Tamagi-SKL Browser
Comment=Start Chromium on student login
Exec=/usr/libexec/tamagi/skl-browser-launch
X-GNOME-Autostart-enabled=true
NoDisplay=true
DESKTOP

    # Default managed Chromium policy for Tamagi-SKL / SKL (Chromebook style):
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

    cat > "$M/favorite_applications" <<'RON'
[
    "tamagi-browser",
    "tamagi-skl-classroom",
    "tamagi-skl-drive",
    "tamagi-skl-docs",
    "tamagi-skl-sheets",
    "tamagi-skl-slides",
    "tamagi-skl-gemini",
    "org.onlyoffice.desktopeditors",
    "org.turbowarp.TurboWarp",
    "org.kde.okular",
    "com.system76.CosmicFiles",
]
RON
    cat > "$C/com.system76.CosmicAppList/v1/favorites" <<'RON'
[
    "tamagi-browser",
    "tamagi-skl-classroom",
    "tamagi-skl-docs",
    "tamagi-skl-sheets",
    "tamagi-skl-slides",
    "tamagi-skl-gemini",
    "com.system76.CosmicFiles",
    "org.onlyoffice.desktopeditors",
]
RON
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
    cat > "$M/favorite_applications" <<'RON'
[
    "tamagi-browser",
    "com.system76.CosmicFiles",
    "org.gnome.Ptyxis",
    "tamagi-agent",
    "com.system76.CosmicSettings",
]
RON
    cat > "$C/com.system76.CosmicAppList/v1/favorites" <<'RON'
[
    "tamagi-browser",
    "com.system76.CosmicFiles",
    "org.gnome.Ptyxis",
    "tamagi-agent",
    "com.system76.CosmicEdit",
    "com.system76.CosmicSettings",
]
RON
    # Tamagi-DxAI ships native Steam and gamescope: register the Tamagi Gaming (HDR) session at login.
    if [[ -f /usr/share/tamagi/layer-overlays/gaming/usr/share/wayland-sessions/tamagi-gaming.desktop ]]; then
        install -Dm644 /usr/share/tamagi/layer-overlays/gaming/usr/share/wayland-sessions/tamagi-gaming.desktop \
            /usr/share/wayland-sessions/tamagi-gaming.desktop
    fi
fi

# ── Tamagi shortcuts on top of the COSMIC defaults ──
python3 - "$C/com.system76.CosmicSettings.Shortcuts/v1/defaults" <<'PY'
import re
import sys

path = sys.argv[1]
popup = "/usr/libexec/tamagi/popup"
ours = [
    ("[Super]", "Return", "System(Terminal)"),
    ("[Super]", "w", "Close"),
    ("[Super]", "space", 'Spawn("/usr/libexec/tamagi/start-menu")'),
    ("[Super, Ctrl]", "space", "System(InputSourceSwitch)"),
    ("[Super]", "b", "System(WebBrowser)"),
    ("[Super]", "e", "System(HomeFolder)"),
    ("[Super]", "f", "Fullscreen"),
    ("[Super]", "t", "ToggleWindowFloating"),
    ("[Super]", "a", "System(Launcher)"),
    ("[Super, Alt]", "space", "System(Launcher)"),
    ("[Super, Shift]", "a", f'Spawn("{popup} tamagi ai ask")'),
    ("[Super]", "k", f'Spawn("{popup} tamagi sys desktop keys")'),
    ("[Super, Shift]", "t", f'Spawn("{popup} btm")'),
    ("[Super, Shift]", "n", f'Spawn("{popup} --tile /usr/libexec/tamagi/dev-tool nvim")'),
    ("[Shift]", "Print", 'Spawn("tamagi sys desktop capture text")'),
    ("[Alt]", "Print", 'Spawn("tamagi sys desktop capture record")'),
    ("[Super, Shift]", "g", f'Spawn("{popup} --tile /usr/libexec/tamagi/dev-tool lazygit")'),
    ("[Super, Shift]", "d", f'Spawn("{popup} tamagi dev db")'),
    ("[Super, Shift]", "o", 'Spawn("/usr/libexec/tamagi/open-or-install org.onlyoffice.desktopeditors")'),
    ("[Super, Shift]", "m", 'Spawn("/usr/libexec/tamagi/open-or-install io.missioncenter.MissionCenter")'),
    ("[Super, Ctrl]", "p", 'Spawn("tamagi sys shield privacy")'),
]

def norm(mods):
    return ",".join(sorted(m.strip() for m in mods.strip("[]").split(",") if m.strip()))

taken = {(norm(m), k) for m, k, _ in ours}
entry = re.compile(r'^\s*\(modifiers:\s*(\[[^\]]*\])(?:,\s*key:\s*"([^"]+)")?\):')
kept = []
for line in open(path, encoding="utf-8").read().splitlines():
    m = entry.match(line)
    if m and (norm(m.group(1)), m.group(2)) in taken:
        continue
    kept.append(line)

end = max(i for i, line in enumerate(kept) if line.strip() == "}")
new = ["", "    // Tamagi"] + [f'    (modifiers: {m}, key: "{k}"): {a},' for m, k, a in ours]
kept[end:end] = new
open(path, "w", encoding="utf-8").write("\n".join(kept) + "\n")
print(f"COSMIC shortcuts: {len(ours)} from Tamagi applied")
PY

install -Dm644 /dev/stdin /etc/xdg/xdg-terminals.list <<'LIST'
org.gnome.Ptyxis.desktop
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
