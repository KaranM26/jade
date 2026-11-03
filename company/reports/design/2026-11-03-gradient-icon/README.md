# D-design-1 · gradient app icon: options for Karan's pick

_Design · 2026-11-03 · options only. The shipped icon is untouched._

**Open `sheet-1x.png` first.** It shows the current icon and four gradient options side by side, at
1024 and at 29/40/60 px on light and dark wallpaper. It also shows the iOS dark-mode icon, the
Android adaptive masks, and the modes that drop the gradient (iOS tinted, iOS 26 clear, Android
themed). The small sizes are drawn 1 px = 1 px. `small-sizes-zoom3x.png` blows the small sizes up
(the crops are slightly offset; read it for the pixels, not the layout).

## Finding first: today's icon already has a gradient
`AppIcon.png` / `coin-forest.svg` / Android `ic_launcher_background.xml` all use a vertical
`#5A7264 → #3F5147`. That is about 8% lightness range, so it reads as flat. It is also a
slate green, not a moss value: none of the moss-family hexes in `JadePalette.swift` appear in
the icon. Every option below moves the ground onto moss-family values.

## The options (same leaf geometry; only fills change)
| | Ground | Leaf | Leaf vs ground* | Note |
|---|---|---|---|---|
| Current | `#5A7264→#3F5147` vertical | pale moss `#B4C795` | 3.62:1 | reads flat |
| **A · Moss dusk** | `#7A8B57→#45522F→#2C3620` vertical | `#C3D3A0` | 5.26:1 | safest; the current icon with real range, in moss |
| **B · Canopy light** | radial light top-left `#8C9C62→#45522F→#232B19` | top-lit `#D8EAB0→#93AF6E` | 4.68:1 | most "App Store"; the highlight turns into a blotch at 29 px |
| **C · Plaster leaf** | diagonal `#7A8B57→#2B3320` | Warm Plaster `#FBF7EF→#E1D4BB` | 5.82:1 | highest contrast, clearest at 29 px; echoes the dark-mode plaster hero |
| **D · Forest glow** | `#4F5D36→#222A18` + pale-moss radial glow | `#C3D3A0` | 3.38:1 | moodiest; the glow is lost below 40 px |

\*WCAG contrast of the leaf fill against the ground behind it (an approximate mid-tone for the
gradients). Script: the inline calculation in this cycle; inputs are the hexes above.

**Trade-off in every gradient option:** the dark bottom of the tile nearly disappears on a dark
wallpaper. Tile-bottom vs `#12151A` comes out at 1.23–1.44:1, against 2.16:1 for the current icon.
iOS draws no outline, so the tile's lower edge goes soft on dark wallpapers. Fix if wanted: lift
the bottom stop by about 10% lightness. That costs some drama.

**No rejected colours used:** no teal, slate, orange, navy, Station Blue, ochre or peach/pink.
Values come from his palette (Leaf in Shade `#7A8B57`, Warm Plaster `#E7DCC8`) and `JadePalette.swift`
(deep moss `#45522F`, pale moss `#B7C792`, `#D8EAB0`, cream `#F2ECDD`/`#FBF7EF`), plus darker steps of
moss for the gradient ends (`#2C3620`, `#2B3320`, `#232B19`, `#222A18`). Those steps are new values,
listed so he can check them.

## Recommendation
**C · Plaster leaf**, with **A** as the conservative fallback. C is the only option where the
gradient adds depth and the leaf gets *clearer* at 29 px. It also uses his own Warm Plaster, which
he liked on the hero card. B looks the most like a typical gradient app icon, but its highlight
does not survive small sizes. D is the weakest at small sizes.

## Platform notes (before anything ships)
- **iOS tinted / iOS 26 clear / Android themed** all drop the background. Only the leaf silhouette
  is left, so the gradient choice does not affect those modes. iOS ships tinted and dark PNGs today.
- **Android has no `<monochrome>` layer** in `mipmap-anydpi/ic_launcher.xml`. Users with themed
  icons on Android 13+ get the full-colour icon instead of a themed one. `monochrome.svg` here is
  the silhouette to add. This is an Engineering fix, separate from the gradient pick.
- All four options use only linear and radial gradients, with no blur or filter. Each ports to an
  Android vector (`aapt:attr` gradient), as today's background already does.
- Not done: iOS 26 Icon Composer layers (glass specular). The "clear" tile on the sheet is a CSS
  approximation and is labelled as one.

## Files
`sheet.html` (open in a browser), `sheet-1x.png`, `small-sizes-zoom3x.png`, `png/*-1024.png`
(masters, light + dark), `*.svg` (sources), `tinted.svg`, `monochrome.svg`. The generators
(`gen.py`, `sheet.py`) were run from the design session's scratchpad; they are copied into this
folder for reproduction: `python3 gen.py <outdir> && python3 sheet.py <outdir>`.

**Karan picks:** A / B / C / D / keep current (and, separately, yes/no to adding the Android
monochrome layer).
