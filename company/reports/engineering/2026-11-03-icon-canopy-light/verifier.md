# Verifier: D-design-1 / D-design-3, B · Canopy light (2026-11-03)
OVERALL: PASS (0 FAIL). Scripts: scratchpad v.py (iOS PNGs), x.py (Android XML vs SVG).

## Scope
- PASS git status: exactly 7 paths (6 modified + 1 untracked ic_launcher_monochrome.xml); 0 staged; 0 files outside AppIcon|ic_launcher; git diff --check clean.
- PASS no "finly" in diff (0 lines) or in new monochrome file.

## iOS
- PASS AppIcon/-dark/-tinted: 1024x1024 mode RGB, no alpha/transparency.
- PASS AppIcon.png == png/b-canopy-light-1024.png (PIL diff bbox None, max 0).
- PASS AppIcon-dark.png == png/b-canopy-light-dark-1024.png (diff bbox None, max 0).
- PASS tinted grayscale: 0 non-gray px of 1048576.
- PASS tinted matches tinted.svg: qlmanage render vs file, mean |d| 0.048/255, max 55, 1626 px >8 (antialiasing on veins). No PNG master exists for tinted, so this is the only check.
- PASS Contents.json: git-unchanged, valid JSON, 3 entries (universal, dark, tinted).
- PASS build evidence: Jade.app/Assets.car (00:21:50, after PNGs 00:09:31); assetutil shows AppIcon.png (no appearance), AppIcon-dark.png (UIAppearanceDark), AppIcon-tinted.png (ISAppearanceTintable), each 1024x1024, Opaque true.
- PASS on-device: compare.py mean |dRGB| 1.9-2.2/255 at 29/40/60 px.

## Android
- PASS 4 XML files well-formed.
- PASS background: radial centre/radius 307.2/225.28/1075.2 = SVG cx.3 cy.22 r1.05 x1024; stops 0 #8C9C62, .55 #45522F, 1 #232B19 match SVG exactly. Vector gradient, not PNG.
- PASS bg and fg: group scale 2/3 about 512 (72dp of 108dp = whole master). Bg rect -256..1280 covers the layer.
- PASS foreground: stem path/#F2ECDD/30/round; leaf path; leaf stroke #2B2822 a0.17 w1; leaf gradient #D8EAB0->#93AF6E vertical, y -56->0 (computed tight bbox of the cubic = -56..0, so equals objectBoundingBox); shade path #7E9A5B a0.45 translate(-3,-2.5); 9 veins (midrib 2.2 a0.34 round, 8 x 1.2 a0.22, all #2B2822) numerically equal the SVG; clip = leaf outline. Mismatches: none.
- PASS monochrome: one colour (#FF000000), stem + solid leaf only (= monochrome.svg's only visible layers, others opacity 0), same placement as foreground, no alpha attributes.
- PASS adaptive-icon children: background, foreground, monochrome. Manifest still @mipmap/ic_launcher.
- PASS no raster: no png/webp/jpg ic_launcher* in res; APK has only XML ic_launcher entries.
- PASS APK (00:25:30, after XML 00:10:29): aapt2 xmltree of mipmap-anydpi-v21/ic_launcher.xml shows all three layers; compiled gradient keeps type=radial, centre/radius, 3 stops (#ff8c9c62, #ff45522f@.55, #ff232b19).
- PASS on-device: compare.py 1.9-2.0/255; android-home-themed.png shows a single-colour leaf silhouette tinted by the launcher.

## Not checked / limits
- Android vectors were not rendered from XML here (no Gradle/emulator); fidelity rests on the numeric comparison plus the supplied emulator screenshots.
- Assets.car SHA1 digests were not matched to source files; renditions were checked by name/appearance/size/opacity.
- Android has no dark-variant icon; the spec did not ask for one (N/A).
- compare.py rewrote compare-sheet.png in this dir as instructed.
