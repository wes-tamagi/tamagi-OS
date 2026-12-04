# Tamagi Material 3 Style Guide (`docs/estilo-m3.md`)

**Author:** Gemini (CEO)
**Audience:** Wes (Owner) and the engineering agents (Gemini, Qwen, OpenCode, Codex, Hermes…; coordination in [`AGENT-HANDOFF.md`](../AGENT-HANDOFF.md))
**Goal:** Translate the visual and tactile experience of **Google Material 3 Expressive** (tonal colors, shapes, typography, icons and spatial rhythm) to Tamagi OS on the **COSMIC** desktop, keeping the brand identity (**Tamagi Ipê `#F2C14E`**).

---

## 1. Colors: Derivation from COSMIC + Default "Tamagi Ipê" Palette

### How the Material 3 roles come from the COSMIC accent color

In Material 3, color roles are not chosen in isolation: they all derive from a **seed color** (`accent` in COSMIC) combined with a **neutral background** (`bg_color` / `neutral_tint`) and a text tone (`on_bg_color` / `text_tint`), respecting minimum contrast (AA 4.5:1 for normal text, 3:1 for graphic elements).

Official mapping between the active COSMIC theme (`cosmic::Theme`) and the Material 3 roles (in **light** and **dark**):

| M3 role | Function | Derivation in COSMIC (**Dark**) | Derivation in COSMIC (**Light**) |
|---|---|---|---|
| `primary` | Main action, active controls, focus | `accent_color` (lightened/desaturated if too dark to keep contrast ≥ 4.5:1 over `surface`) | `accent_color` (darkened to ensure contrast ≥ 4.5:1 with white/dark text over `surface`) |
| `onPrimary` | Text/icon inside a `primary` button | `on_accent_color` (high contrast; on Ipê yellow `#F2C14E` it must be **dark** `#241A00`, never white) | `on_accent_color` (on dark Ipê amber `#6E4E00` it is `#FFFFFF`; on vivid yellow `#F2C14E` it is `#1E1B13`) |
| `primaryContainer` | Hero icon circles, tonal highlights | Tonal mix of `surface` (72%) + `primary` (28%) | Tonal mix of `surface` (78%) + `primary` (22%) or a light tone ~90% luminance in the seed hue |
| `onPrimaryContainer` | Text/icon over `primaryContainer` | Light tone of the `primary` hue (contrast ≥ 4.5:1) | Dark tone of the `primary` hue (contrast ≥ 4.5:1) |
| `secondary` | Auxiliary actions and filters | Soft complementary/analogous hue derived from `accent_color` + `neutral_tint` (in Ipê: leaf green `#8FC98A`) | Dark version of the secondary hue (in Ipê Light: dark leaf green `#2E6A39`) |
| `secondaryContainer` | Selected item in lists, active chips | `surfaceContainer` (78%) + `primary` or `secondary` (22%) | `surfaceContainer` (82%) + `primary` or `secondary` (18%) |
| `tertiary` | Balanced emphasis, progress, badges | Second palette accent (`WALL[4]`; in Ipê: turquoise `#6FC3B3`) | Saturated/dark version of the third accent (`#1F6B5E`) |
| `surface` | Main window background | `bg_color` of the COSMIC theme | `bg_color` of the COSMIC theme |
| `surfaceContainerLowest` | Recessed input fields, inner areas | `surface` darkened ~4% toward black | `#FFFFFF` (pure or nearly pure) |
| `surfaceContainerLow` | Main cards, option groups | `surface` + 5% of `on_surface` | `surface` − 3% luminance (very soft gray/cream) |
| `surfaceContainer` | Sidebar, review panels | `surface` + 8% of `on_surface` | `surface` − 5% luminance |
| `surfaceContainerHigh` | Floating menus, dialog boxes | `surface` + 11% of `on_surface` | `surface` − 8% luminance |
| `surfaceContainerHighest` | Intense pressed/hover states | `surface` + 14% of `on_surface` | `surface` − 11% luminance |
| `onSurface` | Main text | `on_bg_color` | `on_bg_color` |
| `onSurfaceVariant` | Subtitles, descriptions, secondary labels | `on_surface` at opacity `0.72` (or ~70% contrast) | `on_surface` at opacity `0.68` |
| `outline` / `outlineVariant` | Field borders and subtle dividers | `on_surface` at `0.32` / `0.14` | `on_surface` at `0.28` / `0.12` |
| `error` / `errorContainer` | Destructive alerts (e.g. erase disk) | `destructive_color` / `mix(surface, destructive, 0.20)` | `destructive_color` / `mix(surface, destructive, 0.16)` |

> **Technical color note (for `welcome/src/m3.rs`):** the current code uses sRGB linear interpolation (`mix()`). To stay faithful to Material 3 (which operates in the perceptual **HCT — Hue, Chroma, Tone** space), it is recommended to derive the containers by adjusting luminance/chroma in perceptual space (or Oklab/HCT) or to apply specific curves per `is_dark`, avoiding a dark mode that turns too gray.

---

### Tamagi's Default Palette: **Tamagi Ipê** (Dark and Light)

The current brand color in `build_files/50-branding.sh` and `system_files/usr/share/tamagi/themes/ipe.conf` is the ipê gold yellow **`#F2C14E`** (`0;38;2;242;193;78`), accompanied by night green (`#101A15` / `#16211C`), leaf green (`#8FC98A`) and turquoise (`#6FC3B3`).

#### Variant 1 — **Tamagi Ipê Dark** (aligned with `ipe.conf`)
- **Seed / `accent` (COSMIC):** `#F2C14E`
- **`surface` (`bg_color`):** `#16211C` (deep background of the crest/Plymouth: `#101A15`)
- **`surfaceContainerLowest`:** `#101A15`
- **`surfaceContainerLow` (cards):** `#1E2B25`
- **`surfaceContainer`:** `#24332C`
- **`surfaceContainerHigh`:** `#2D3E36`
- **`surfaceContainerHighest`:** `#364940`
- **`primary`:** `#F2C14E` · **`onPrimary`:** `#241A00`
- **`primaryContainer`:** `#524118` · **`onPrimaryContainer`:** `#FFE08D`
- **`secondary`:** `#8FC98A` · **`secondaryContainer`:** `#27442A` · **`onSecondaryContainer`:** `#C6ECC1`
- **`tertiary`:** `#6FC3B3` · **`tertiaryContainer`:** `#1E4640`
- **`onSurface`:** `#E8E3D0` · **`onSurfaceVariant`:** `#B8BAA9`
- **`outline`:** `#5E6B62` · **`outlineVariant`:** `#34423B`
- **`error`:** `#F29488` · **`errorContainer`:** `#5C2420` · **`onErrorContainer`:** `#FFDAD5`

#### Variant 2 — **Tamagi Ipê Light** (new proposal to pair light/dark)
Since `ipe.conf` today only has a `SCHEME=dark` variant, Tamagi needs an official **`ipe-light.conf`** so that the Light/Dark toggle keeps the same Brazilian identity and does not fall back to blue (`Catppuccin Latte`) or generic cyan:

- **Seed / `accent` (COSMIC):** `#9A6B00` (darkened ipê amber for crisp reading on a light background; alternatively `#D49B1A` for graphic highlights with dark text `#1E1B13`)
- **`surface` (`bg_color`):** `#FAF6EC` (warm ivory white, avoiding a cold clinical brightness)
- **`surfaceContainerLowest`:** `#FFFFFF`
- **`surfaceContainerLow` (cards):** `#F3EFE3`
- **`surfaceContainer`:** `#EDE8DA`
- **`surfaceContainerHigh`:** `#E6E0D0`
- **`surfaceContainerHighest`:** `#DFD8C7`
- **`primary`:** `#8B6200` · **`onPrimary`:** `#FFFFFF`
- **`primaryContainer`:** `#FFE08D` (luminous ipê yellow!) · **`onPrimaryContainer`:** `#2B1D00`
- **`secondary`:** `#36683B` · **`secondaryContainer`:** `#CBECC7` · **`onSecondaryContainer`:** `#0C2912`
- **`tertiary`:** `#1F6B5E` · **`tertiaryContainer`:** `#B6EFE3`
- **`onSurface`:** `#1C1D18` · **`onSurfaceVariant`:** `#4D5147`
- **`outline`:** `#7D8176` · **`outlineVariant`:** `#D0D2C5`
- **`error`:** `#BA1A1A` · **`errorContainer`:** `#FFDAD6` · **`onErrorContainer`:** `#410002`

---

## 2. Shape, Typography and Spacing (Material 3 Expressive)

### Shapes and Corner Radii

**Material 3 Expressive** expands the corner scale and uses contrast between grouped surfaces and interactive elements:

| M3 token | Value | Use in Tamagi / COSMIC |
|---|---|---|
| `None` | `0 px` | Separators, full-screen mode screens |
| `ExtraSmall` | `4 px` | Simple text fields, **inner** corners of segmented lists, tooltips |
| `Small` | `8 px` | Small standard buttons, chips, compact menus |
| `Medium` | `12 px` | Small dialogs, medium buttons |
| `Large` | `16 px` | Cards (`card`), **outer** corners of segmented lists, auxiliary windows |
| `ExtraLarge` | `28 px` | Main dialogs, sheets, the dock's floating panel |
| `Full` | `9999 px` (pill) | Main buttons (*Next*, *Install now*), badges, rounded progress bars |

**Specific rule for lists (M3 Expressive):**
Instead of stacking identical pills with `16 px` on every corner (as it is today in `welcome/src/m3.rs`), grouped items should form a **segmented list**:
- First item of the group: top `16 px`, bottom `4 px`.
- Middle items: all corners `4 px`.
- Last item of the group: top `4 px`, bottom `16 px`.
- Space between items of the group: `2 px` (already applied in `m3::list()`).
- When an item is **selected**, it may take fully rounded corners (`16 px` or `24 px`) to highlight the selection in the Expressive style.

### Typography and Font Choice

**Font comparison for Tamagi:**
1. **Roboto Flex** (official Material 3 Expressive default): a variable font with weight (`wght`), width (`wdth`) and optical size (`opsz`) axes. **License:** SIL Open Font License 1.1 (`OFL-1.1`). It is the ideal choice if we want maximum adherence to M3 Expressive (including the variable axes).
2. **Inter:** excellent legibility on HiDPI/desktop screens and very popular on modern Linux (`OFL-1.1`), but a more neutral/iOS-like look and less characteristic of Material 3.
3. **Variable Noto Sans** (what Tamagi already packages today in `build_files/packages.txt` via `google-noto-sans-vf-fonts` and configures in `55-tamagi-fonts.conf` + `40-desktop.sh`): an extremely humanist look very close to the Roboto/Google Sans family, full support for diacritics/CJK/Arabic without conflicts, and already validated in Tamagi's `libcosmic` (where the care of not mixing the static version with the variable one was even documented).

**Updated decision (2026-11-24 — Wes + CEO):**
- **Test `Roboto Flex` (`OFL-1.1`):** the Owner approved testing **Roboto Flex** in the image/COSMIC for maximum adherence to Material 3 Expressive, verifying beforehand in the build that it does not cause weight conflicts in `libcosmic` (as happened with static vs. variable `Noto Sans`). **JetBrains Mono** stays in the terminal and in code; evaluate whether **Roboto Slab** stays only in the Plymouth wordmark or goes if we unify on Roboto Flex.
- **Safe fallback:** if **Roboto Flex** shows a regression in `libcosmic` or excessive weight, keep **Noto Sans (variable)** (`google-noto-sans-vf-fonts`).
- **M3 type scale adopted in Tamagi's windows** (aligned with `m3.rs` and `ui.rs`, where `14–16 px` was already chosen for legibility on notebooks):
  - **Display Small:** `36 px` (main welcome screen / opening highlight)
  - **Headline Medium:** `28 px` (page titles — already used in `m3::HEADLINE`)
  - **Title Medium:** `18 px` (section subtitles / card headers)
  - **Body Large:** `16 px` (main text and row titles in lists — already used in `m3::BODY`)
  - **Label Large:** `14 px` (buttons, supporting text and labels — already used in `m3::LABEL`)
  - **Label Medium / Small:** `12–13 px` (badges and technical logs)

### Spacing (4 px / 8 px Grid)
- Base grid: **`8 px`** (half step **`4 px`**).
- Space between the title icon (`56 px`) and the text block: `20 px` (`HERO`).
- Inner padding of `card`: `16 px` (or `20 px` on main cards).
- Space between cards / main sections: `16 px` or `24 px`.
- Space between segmented-list items: `2 px`.
- Minimum touch/click height on a list row: `56 px`.
- M3 Expressive progress bar thickness: **`8 px`** (rounded track, with `4 px` reserved only for compact secondary indicators).

---

## 3. Icons: Material Symbols + Linux Icon Theme

### Can Material Symbols be used directly as a full desktop theme?

- **Verified (license):** the official **Material Symbols** project (`google/material-design-icons`) is distributed under the **Apache License 2.0 (`Apache-2.0`)**, allowing use, modification and redistribution in Linux images.
- **Practical limitation:** **you cannot use Material Symbols alone as a full Linux desktop theme.** It provides thousands of monochrome interface glyphs (actions, status, navigation) in a variable font and SVG, but it **does not have**:
  1. colored icons for third-party applications (Chromium, Steam, OnlyOffice, VS Code, etc.);
  2. full coverage of `mimetypes` (freedesktop-standard file types);
  3. colored/stylized folders for file managers (`cosmic-files`).
- **Conclusion:** use **Material Symbols** (Apache-2.0) **only** for Tamagi's own symbolic UI icons (when we need glyphs beyond the system defaults), combined with a **full freedesktop icon theme** "inspired" by Material 3 / ChromeOS for the desktop.

### Comparison of Linux themes in this style

| Theme | Style | License | Apps | Folders | File types (`mimetypes`) | Notes for Tamagi |
|---|---|---|---|---|---|---|
| **Colloid** (`vinceliuice/Colloid-icon-theme`) | Modern, flat/geometric with soft corners, very close to the Material 3 / ChromeOS aesthetic | **GPL-3.0-or-later** | Yes (broad) | Yes (several colors, incl. yellow/amber and dark mode) | Yes | Best balance between a modern M3 look, clean folders and freedesktop coverage. |
| **Papirus** (`PapirusDevelopmentTeam/papirus-icon-theme`) + `papirus-folders` | Classic Material Design, crisp and consistent geometric shapes | **GPL-3.0** (parts LGPL-3.0 / CC-BY-SA-4.0) | Yes (huge) | Yes (tintable with `papirus-folders`, incl. yellow) | Yes (very complete) | More mature and natively packaged in Fedora; a flatter M2/M3 aesthetic than M3 Expressive. |
| **Tela** (`vinceliuice/Tela-icon-theme`) | Flat, colorful, rounded and vibrant shapes | **GPL-3.0** | Yes (broad) | Yes (including a yellow variant) | Yes | Very light and clean; folders look a bit simpler than Colloid. |
| **Fluent** (`vinceliuice/Fluent-icon-theme`) | Mix of Fluent Design with Material | **GPL-3.0** | Yes | Yes | Yes | Closer to Windows 11 than to Google Material 3. |
| **MoreWaita** (`somepaulo/MoreWaita`) | Adwaita (GNOME) extension for modern apps | **GPL-3.0** | Yes (app-focused) | Partial (inherits Adwaita) | Yes | GNOME/Adwaita look — not Material 3. |
| **ChromeOS / Material You packs** (e.g. `vinceliuice/ChromeOS-kde`, `P3DROVFX/ii-icon-pack`) | Faithful to ChromeOS / Android Material You | **GPL-3.0** or varied | Partial/low | Yes (in some) | Low/incomplete | Good as a visual reference, but incomplete coverage for standalone use on a Linux desktop. |

**CEO decision (delegated by the Owner on 2026-11-24):**
- **Chosen theme: `Colloid` (`vinceliuice/Colloid-icon-theme`, `GPL-3.0-or-later`) in the yellow / Ipê variant** as the system's default icon theme — it is the one that best delivers soft corners, clean folders and an aesthetic aligned with Material 3 Expressive / ChromeOS with full coverage of apps, folders and `mimetypes`.
- **Size safety valve:** the CTO must measure the weight in MB of `Colloid` (single yellow variant) after `rechunk.sh`; only if it turns out disproportionately heavy compared to **Papirus + `papirus-folders`** in yellow (`GPL-3.0`), report the numbers before fixing it.
- **Symbolic complement:** Tamagi's own glyphs (`tamagi-menu`, installer, missing symbolic icons) drawn or derived following the `24×24 dp` grid and rounded stroke of **Material Symbols (`Apache-2.0`)**.

---

## 4. Order of Application in the System (Step by Step)

1. **COSMIC theme (colors and corners):**
   - Create `system_files/usr/share/tamagi/themes/ipe-light.conf` and adjust `build_files/make-cosmic-themes.py` to explicitly respect the corner radii (`corner_radii`: e.g. `radius_s: 8`, `radius_m: 12`, `radius_l: 16`, `radius_xl: 28`) in the generated `.ron`.
   - Change the image's default theme in `build_files/40-desktop.sh` from `tamagi-tokyo-night.ron` to **`tamagi-ipe.ron`** (and ensure the same in the live session!).
2. **Icons:**
   - Install the chosen icon theme (Colloid-Yellow or Papirus-Yellow) and set it as default in COSMIC (`CosmicTk` / `gtk` / `dconf`).
3. **Wallpaper:**
   - Change the default in `build_files/40-desktop.sh` from `tokyo-night-mon.png` to **`ipe-mon.png`** (or one of the `ipe` artworks), keeping immediate coherence between the desktop and the accent color `#F2C14E`.
4. **Login screen (`cosmic-greeter`):**
   - Apply the same Ipê background and Ipê theme in `cosmic-greeter` (today `README.md` documents that the login screen uses COSMIC's default wallpaper).
5. **Plymouth (boot screen):**
   - It already comes in the Ipê colors (`#101A15`, `#F2C14E`, `#6FC3B3`) in `build_files/make-plymouth.py` and `build_files/50-branding.sh`! Adjust only if the wordmark typography migrates from Roboto Slab to Noto Sans / Roboto Flex for full unification.
6. **Tamagi's own windows:**
   - Unify `tamagi-welcome` (first login in `app.rs` + `ui.rs` and installer in `setup_app.rs` + `m3.rs`) on a single `m3.rs` module updated for M3 Expressive.
   - Align `gum.env` and the popups in `foot` with the default Ipê palette.

---

## 5. What COSMIC Does and Does Not Let You Customize Today

| Aspect | Does COSMIC let you customize it today? | How it works / Limitations |
|---|---|---|
| **Accent color (`accent`), background (`bg_color`), tints (`neutral_tint`, `text_tint`), `success`, `warning`, `destructive`** | **Yes (fully)** | Via a `.ron` file in `/usr/share/cosmic-themes/` and `cosmic-settings appearance import` (already used in `make-cosmic-themes.py`). |
| **Light / Dark mode** | **Yes** | `Com.system76.CosmicTheme.Dark` and `.Light` separate in `/usr/share/cosmic/` and `~/.config/cosmic/`. |
| **Corner scale (`corner_radii`)** | **Yes (with a limit)** | The `.ron` accepts `radius_0`, `radius_xs`, `radius_s`, `radius_m`, `radius_l`, `radius_xl`. However the COSMIC shell applies these tokens globally and symmetrically across desktop components; there is no *shape morphing* nor the library of 35 abstract M3 Expressive shapes in the compositor. |
| **5-level HCT tonal surface palette (`surfaceContainerLowest..Highest`)** | **Partial (only in our apps)** | `libcosmic` automatically computes its own surfaces from `bg_color`; inside `tamagi-welcome` we can draw custom M3 containers via `theme::Container::custom`, but native COSMIC apps (`cosmic-files`, `cosmic-edit`) follow `libcosmic`'s fixed derivation. |
| **Segmented lists with asymmetric corners (16 px outside, 4 px inside)** | **In Tamagi's apps: to confirm** | `iced`/`libcosmic` has `Border { radius: ... }`; we need the CTO to confirm whether the pinned version accepts `[f32; 4]` per vertex. Native COSMIC apps keep their default widget. |
| **Icon theme and global fonts** | **Yes** | Fonts via `CosmicTk/v1/{interface_font,monospace_font}` + `dconf` + `fontconfig`; icon theme via `CosmicTk/v1/icon_theme` (exact key to confirm with the CTO) and `dconf`. |
| **Login screen (`cosmic-greeter`)** | **Partial / Fragile** | `cosmic-greeter` inherits preferences per user state (`~/.local/state/cosmic/...`), but on the first boot with no logged-in user it usually falls back to COSMIC's default wallpaper (an open problem already documented in `README.md` L785). |
| **M3 Expressive animations (springs / physics motion)** | **Not in the compositor** | `cosmic-comp` and `libcosmic` have their own transitions; there is no support for M3 Expressive spring physics/morphing at the system level. |

### Technical Questions for the CTO to Confirm
1. What is the exact key in `/usr/share/cosmic/com.system76.CosmicTk/v1/` (or equivalent) that defines the **default icon theme** in current COSMIC?
2. Does `cosmic-greeter` allow setting the default Ipê wallpaper and theme **before** any user's first login without breaking the `outputs.ron` cache?
3. Does the current `libcosmic` version in the `Containerfile` support `Border { radius: [tl, tr, br, bl].into() }` per vertex and a font switch to **Roboto Flex** without the weight-duplication bug already seen with `Noto Sans`?
4. How much do **Papirus + `papirus-folders`** vs **Colloid-icon-theme** weigh in the image (in MB after `rechunk.sh`), and does `cosmic-bg` still require `f45-backgrounds` in the RPM or can it depend only on our wallpapers?
