# Design review · shipped icon B · Canopy light (D-design-1, D-design-3)

_Design · 2026-11-03 weekly · reviewing `e00d9e9` on `android-cloud-features` (Engineering's 6a9dbb2 on
`claude/co-engineering-7c0ed6`). Read-only; nothing changed._

**Verdict: APPROVE.** What shipped is the master Karan picked, on both platforms.

## Checks (reproduce: commands below)
| Check | Result |
|---|---|
| iOS `AppIcon.png` vs Design's `png/b-canopy-light-1024.png` | pixel-identical: mean diff 0, max 0 per channel, 1024², RGB, no alpha |
| iOS `AppIcon-dark.png` vs `png/b-canopy-light-dark-1024.png` | pixel-identical: mean 0, max 0 |
| iOS `AppIcon-tinted.png` | grayscale on black: ground 0, leaf 239, stem 189, midrib 115; matches `tinted.svg` (#E6E6E6 + white inner at .35) |
| `Contents.json` | three 1024 universal entries: any, `luminosity dark`, `luminosity tinted` ✓ |
| Android background radial | centre 307.2/225.28, r 1075.2 = master `cx .3 cy .22 r 1.05` × 1024; stops 0/.55/1 `#8C9C62/#45522F/#232B19` ✓; rect padded to the full 108 dp layer, so masks never show an edge |
| Android leaf gradient | `#D8EAB0 → #93AF6E` over y −56…0 = the leaf's own bounding box (SVG objectBoundingBox) ✓; inner `#7E9A5B` @ .45, outline .17, veins .34/.22, stem `#F2ECDD` ✓ |
| Safe zone | master scaled 2/3 into the 72 dp visible tile; the furthest leaf point is ~217 viewport units from centre against 313 for the 66 dp safe circle ✓ |
| `<monochrome>` layer | present in `mipmap-anydpi/ic_launcher.xml`; solid leaf + stem, black, same placement as the foreground ✓ |

## Known trade-offs (raised before the pick, restated once; not blockers)
1. At 29 px the top-left highlight reads as a light patch rather than light (report `2026-11-03-gradient-icon`, B row).
2. The tile's dark bottom (`#232B19`) softens against dark wallpapers (tile-bottom vs `#12151A` ≈ 1.2–1.4:1).
If Karan finds either bothers him on his phone, the cheap fix is one stop: lift the outer stop (`#232B19`) ~10% lightness, or move the centre from .22 to .3. Not recommended unprompted.

## Not checked
On-device look (it is on Karan's iPhone; his eye is the check). Android launcher render on the emulator: not run this cycle (the vectors were checked against the master by value, not by screenshot).

## Reproduce
```
git show e00d9e9:native/ios/JadeDevice/Jade/Assets.xcassets/AppIcon.appiconset/AppIcon.png > /tmp/a.png
python3 -c "from PIL import Image,ImageChops;a=Image.open('/tmp/a.png').convert('RGB');b=Image.open('<notes>/design-reports/2026-11-03-gradient-icon/png/b-canopy-light-1024.png').convert('RGB');print(ImageChops.difference(a,b).getextrema())"
git show e00d9e9:native/android/app/src/main/res/drawable/ic_launcher_background.xml
```
