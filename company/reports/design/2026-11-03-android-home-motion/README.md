# D-design-2 · Android home motion vs iOS

_Design · 2026-11-03 · checked on the emulator (Medium_Phone_API_37.0, 3 GB, no Gradle run),
using the APK built 2026-11-02 09:11 (the code at 0dec81d)._

## Answer
**Android's home page has the same motion as iOS. The emulator was hiding it.** Jade's
Android motion switches itself off whenever `animator_duration_scale` is 0
(`Motion.kt:38`, `motionOff()`). That is deliberate: it is Android's "Remove animations"
accessibility setting, the counterpart of iOS Reduce Motion. The emulator was at 0 for all three
scales (read back before I changed them), so every effect was skipped and the screen just appeared.
With the scales at 1, the cards rise in. `home-arrival-frames.png` shows it: frame 3 catches
the hero card half-faded on its way up, and it has settled by frame 4.
Captured by switching Money → Overview with the scales at 1, using a burst of `adb screencap` frames
about 0.3 s apart (there is no ffmpeg on this Mac, so it is a frame sequence, not a video).

**Recommendation: build nothing new.** Parity holds; the gaps below are small. When anyone judges
look or feel on the emulator, set the three scales to 1 first. I set them back to 0 afterwards and
stopped the emulator, so it is as I found it (0 is probably kept for test stability).

## What moves on home, side by side
| Effect | iOS | Android | Parity |
|---|---|---|---|
| Hero + cards rise 12 pt/dp and fade in, 45 ms apart, first 8 | `OverviewScreen.swift:121,135` → `Motion.swift:19-33` | `OverviewScreen.kt:143,148` → `Motion.kt:41-47` | ✅ same timing and curve |
| Hero figure: on a change it rolls old → new, then pulses green up / red down; silent on first paint | `VerdictHero.swift:114-116` (`.numericText` + `deltaFlash`, `Motion.swift:53-66`) | `VerdictHero.kt:85` → `CountingFigure`, `Motion.kt:58-77` | ⚠️ same rule, different feel (below) |
| Pace chart draws on left → right, 0.42 s | `OverviewCardsUI.swift:96` (`drawOn`, `Motion.swift:36-49`) | `OverviewScreen.kt:338` (`drawOn`, `Motion.kt:50-55`) | ✅ |
| Expand/collapse fold | `OverviewCardsUI.swift:223` (`.snappy`) | `OverviewScreen.kt:460,477,483` (content size + chevron turn + AnimatedVisibility) | ✅ equivalent |
| Off under the platform's reduce-motion | `accessibilityReduceMotion` in each modifier | `motionOff()`, animator scale 0 | ✅ |

## Small gaps (none blocking)
1. **The figure's roll looks different.** iOS rolls the digits themselves (`.numericText`, an
   odometer). Android counts the number up through its values. Both are monotone and never show a
   figure the user never had, so both are honest. Matching iOS exactly would mean a per-digit
   `AnimatedContent` on Android. It is only visible when the number changes (after an add or a sync),
   so it is low value. Engineering's call; not recommended now.
2. **In demo, the home arrival plays behind the recap.** On "Try it first", the cycle recap opens
   over Overview, and the cards' rise-in runs underneath it (`demo-first-launch-frames.png`,
   frames 2–3). The first-launch arrival is never seen. Worth checking on iOS too. If Karan wants it
   seen, the fix is to start the stagger when the recap closes. Small, and for Engineering.
3. **Dead code on iOS, not a gap:** `SpentRow` and `RhythmRail` (`OverviewScreen.swift:288`,
   `OverviewCardsUI.swift:26`) are no longer shown. The rail left Overview on 2026-10-28 per
   Karan (`OverviewScreen.swift:123`), so Android correctly has no rail. A cleanup candidate.

## Not checked
iOS was not run this cycle; its column is from the source. Nothing was checked on a physical
Android phone. On a real phone the scale defaults to 1, so Karan should see the motion there unless
he turned on "Remove animations".
