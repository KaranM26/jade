# iOS PO verdict, D-design-1 "B · Canopy light" (checked 2026-11-03)
VERDICT: SIGN OFF IF (one follow-up logged, nothing blocks)

1. Files. PIL: AppIcon, AppIcon-dark, AppIcon-tinted are all 1024x1024 mode RGB (no alpha, so no ITMS-90717-style rejection).
   AppIcon.png == png/b-canopy-light-1024.png and AppIcon-dark.png == png/b-canopy-light-dark-1024.png, zero pixel difference.
   Tinted: R=G=B everywhere (pure grayscale), black corner (0,0,0), max 239. Compared with a macOS QuickLook raster of tinted.svg
   (not a canonical rasteriser): mean |diff| 0.05/255, so it is a faithful render. Not byte-checked.
2. Contents.json: valid. Single 1024 universal/ios default, luminosity dark, luminosity tinted. This is the correct Xcode 16+ single-size
   form for iOS 18 and 26. Matches the known compiled Assets.car (default, UIAppearanceDark, ISAppearanceTintable).
3. On-device render. Mean |dRGB| device vs master (compare.py rerun): 29px 2.0, 40px 1.9, 60px 2.2 of 255. compare-sheet.png and sheet-1x.png agree:
   same radial top-left glow, same leaf, same squircle. Differences are only the system mask/resampling. Pass.
4. HIG / App Review.
   - Dark variant is a fully opaque dark-moss tile (corner 45,54,33). HIG allows this. Not a blocker. Design's own README notes the bottom edge goes
     soft on dark wallpaper; it was not seen on screen (sim stayed Light). Follow-up: look at dark and tinted on a device once.
   - iOS 26 Icon Composer (.icon, layered glass) not done. Flat PNGs are accepted and system-masked; App Store Review Guideline 2.3.8 (icon
     appropriate, matches app) is satisfied. Follow-up for polish, not a blocker.
   - Privacy manifest and nutrition label: no impact (asset only). Parity: Android got the same design (compare.py Android deltas 1.9 to 2.0).
CONDITION for SIGN OFF: Karan eyeballs dark and tinted once on a real device (not seen in sim). Karan decides on the Icon Composer follow-up.
