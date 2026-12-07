#!/usr/bin/python3
"""Generate a KDE Plasma colour scheme (.colors) for each Tamagi theme.

    make-plasma-themes.py <conf dir> <output dir> [dark-template light-template]

The template is the Breeze scheme Plasma itself ships (BreezeDark for dark
themes, BreezeLight for light ones): every key we do not set keeps Breeze's
value, so new keys in a future Plasma still get sane defaults. From the Tamagi
theme come the background (BG), the text (FG), the accent (WALL[2]) and the
link, visited, positive, neutral and negative colours (PALETTE blue, magenta,
green, yellow and red). Text on the accent is whichever of BG/FG reads better
(WCAG contrast).

The scheme id is "Tamagi" + the theme file name in CamelCase (ipe-light ->
TamagiIpeLight); tamagi-theme applies it with plasma-apply-colorscheme."""
import configparser
import pathlib
import re
import sys

TEMPLATES = {"dark": "/usr/share/color-schemes/BreezeDark.colors",
             "light": "/usr/share/color-schemes/BreezeLight.colors"}


def conf(path):
    text = path.read_text(encoding="utf-8")
    one = lambda key: re.search(rf'^{key}="?([^"\n]+)"?$', text, re.M).group(1)
    many = lambda key: re.findall(r"#[0-9a-fA-F]{6}", re.search(rf"^{key}=\((.*)\)$", text, re.M).group(1))
    c = {"name": one("NAME"), "scheme": one("SCHEME"), "bg": one("BG"), "fg": one("FG"),
         "palette": many("PALETTE"), "wall": many("WALL")}
    assert c["scheme"] in TEMPLATES, f"{path}: SCHEME must be dark or light"
    assert len(c["palette"]) == 16 and len(c["wall"]) >= 3, f"{path}: PALETTE needs 16 colours, WALL 3+"
    return c


def rgb(color):
    return tuple(int(color[i:i + 2], 16) for i in (1, 3, 5))


def mix(a, b, t):
    """t = 0 gives a, t = 1 gives b."""
    return tuple(round(x + (y - x) * t) for x, y in zip(rgb(a), rgb(b)))


def kde(c):
    return ",".join(str(v) for v in (rgb(c) if isinstance(c, str) else c))


def luminance(color):
    def lin(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(v) for v in rgb(color))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def scheme_id(stem):
    return "Tamagi" + "".join(part.capitalize() for part in stem.split("-"))


def build(c, template):
    ini = configparser.ConfigParser(interpolation=None, strict=False)
    ini.optionxform = str  # KDE keys are case-sensitive
    ini.read(template, encoding="utf-8")
    bg, fg, pal = c["bg"], c["fg"], c["palette"]
    accent = c["wall"][2]
    on_accent = bg if contrast(bg, accent) >= contrast(fg, accent) else fg
    roles = {
        "BackgroundNormal": kde(bg),
        "BackgroundAlternate": kde(mix(bg, fg, 0.04)),
        "ForegroundNormal": kde(fg),
        "ForegroundInactive": kde(mix(fg, bg, 0.4)),
        "ForegroundActive": kde(accent),
        "ForegroundLink": kde(pal[4]),
        "ForegroundVisited": kde(pal[5]),
        "ForegroundNegative": kde(pal[1]),
        "ForegroundNeutral": kde(pal[3]),
        "ForegroundPositive": kde(pal[2]),
        "DecorationFocus": kde(accent),
        "DecorationHover": kde(accent),
    }
    shades = {"Colors:Window": 0.0, "Colors:View": -0.03, "Colors:Button": 0.08,
              "Colors:Header": 0.0, "Colors:Tooltip": 0.04, "Colors:Complementary": -0.03}
    for group, shade in shades.items():
        if not ini.has_section(group):
            continue
        for key, value in roles.items():
            ini.set(group, key, value)
        if shade >= 0:
            base = mix(bg, fg, shade)
        elif c["scheme"] == "dark":
            # Lists and fields a little deeper than the window, toward black.
            base = mix(bg, pal[0], -shade * 10)
        else:
            # Light: lists and fields lighter than the window, as in Breeze
            # (toward the palette's black they turned grey, darker than it).
            base = mix(bg, "#ffffff", -shade * 20)
        ini.set(group, "BackgroundNormal", kde(base))
    if ini.has_section("Colors:Selection"):
        for key, value in roles.items():
            ini.set("Colors:Selection", key, value)
        ini.set("Colors:Selection", "BackgroundNormal", kde(accent))
        ini.set("Colors:Selection", "BackgroundAlternate", kde(mix(accent, bg, 0.3)))
        ini.set("Colors:Selection", "ForegroundNormal", kde(on_accent))
    if ini.has_section("WM"):
        ini.set("WM", "activeBackground", kde(bg))
        ini.set("WM", "activeForeground", kde(fg))
        ini.set("WM", "inactiveBackground", kde(bg))
        ini.set("WM", "inactiveForeground", kde(mix(fg, bg, 0.4)))
        ini.set("WM", "activeBlend", kde(fg))
        ini.set("WM", "inactiveBlend", kde(mix(fg, bg, 0.4)))
    if not ini.has_section("General"):
        ini.add_section("General")
    ini.set("General", "ColorScheme", c["_id"])
    ini.set("General", "Name", f"Tamagi {c['name']}")
    ini.set("General", "shadeSortColumn", "true")
    if not ini.has_section("KDE"):
        ini.add_section("KDE")
    ini.set("KDE", "contrast", "4")
    return ini


def main():
    if len(sys.argv) not in (3, 5):
        sys.exit(__doc__)
    src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    templates = dict(TEMPLATES)
    if len(sys.argv) == 5:
        templates = {"dark": sys.argv[3], "light": sys.argv[4]}
    out.mkdir(parents=True, exist_ok=True)
    n = 0
    for path in sorted(src.glob("*.conf")):
        c = conf(path)
        c["_id"] = scheme_id(path.stem)
        ini = build(c, templates[c["scheme"]])
        with open(out / f"{c['_id']}.colors", "w", encoding="utf-8") as f:
            ini.write(f, space_around_delimiters=False)
        n += 1
    print(f"Plasma colour schemes: {n} written to {out}")


if __name__ == "__main__":
    main()
