# Engineering · 2026-11-03 · app icon B · Canopy light (D-design-1, D-design-3)

**Commit:** `claude/co-engineering-7c0ed6@6a9dbb2`. 7 files changed, 1 of them new. Not merged, not uploaded.
**Rollback:** `96ff7e6` (the branch before this commit).

| Check | Result | Evidence |
|---|---|---|
| iOS light/dark = Design masters | pixel-identical (max diff 0) | verifier.md |
| iOS tinted | tinted.svg at 1024, grayscale | verifier.md, ios-po.md |
| Assets.car | default, dark and tintable renditions present | verifier.md |
| Android vectors vs SVG | every path, stop and opacity matches | verifier.md, android-po.md |
| Safe zone (66dp) | leaf at radius 200.8, stem at 210.0, limit 312.9 | android-po.md |
| Monochrome | one colour, same placement; seen themed on the API 37 emulator | android-home-themed.png |
| Device vs master at 29/40/60 px | mean diff about 2/255 on both platforms | compare-sheet.png, `python3 -I compare.py <this dir> <design dir>` |
| iOS PO | SIGN OFF IF: Karan sees dark and tinted once on a device (the simulator's icon style stayed Light) | ios-po.md |
| Android PO | SIGN OFF | android-po.md |
| Verifier | PASS | verifier.md |

**Screenshots:** ios-home-light.png (iPhone 17 Pro, iOS 26.5), android-home.png, android-drawer.png and android-home-themed.png (Pixel launcher, API 37).

**Not done / follow-ups:**
- iOS 26 Icon Composer layers are not done. Flat PNGs are accepted.
- The Play Store 512 px listing icon needs re-exporting at upload time.
- Design's caveat: the dark tile bottom has weak contrast on dark wallpaper.
