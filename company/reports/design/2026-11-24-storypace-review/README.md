# Design review · StoryPace (D-founder-7): slower, pausable recap and onboarding stories

_Design · 2026-11-24. Read-only review of Founder's uncommitted work in the main checkout, against Flows 01 and 06, WCAG 2.2.1 (Timing Adjustable) and 2.2.2 (Pause, Stop, Hide), and Karan's rule that timed screens are reader-paced and pausable. I read the code only; I didn't build or run it, and I edited nothing._

**Verdict: APPROVE IF two small fixes go in (1 and 2 below).** The design is right, and iOS and Android match line for line.

## What holds
| Check | Evidence |
|---|---|
| Reading-length timing | Beat 12 s, building 9 s, a recap card `3 + 0.4 s × words`, clamped to 10–30 s (`StoryPace.swift`, `StoryPace.kt`, same values). Was 3.6 s and 5.2 s. |
| Pause on every timed screen, 44 pt, labelled | `StoryPauseButton` 44×44, label "Pause the story" / "Resume the story" (`StoryTimer.swift`). |
| A pause keeps its place | The clock counts in 33 ms steps from the current fill, not one long animation (`StoryTimer.swift`). The tree stops with it (`OnboardingFlow.swift:83-85,486-487`). |
| The recap's pause holds across cards | `RecapView.swift:22,126`; Android `rememberSaveable(r.id)`, which also survives rotation (`RecapScreen.kt:82`). |
| It never runs out of sight | Stops in background and inactive states: a call, the app switcher (`StoryTimer.swift`). |
| **No auto-close (Flow 06)** | The last recap card is never timed (`RecapView.swift:29` `!last`), so the recap only ends by the person's tap. |
| Untimed with VoiceOver/TalkBack or Reduce Motion (2.2.1) | `RecapView.swift:29`, `OnboardingFlow.swift:62`; Android `RecapScreen.kt:85`, `OnboardingScreen.kt:157`. **Except the building step: see 1.** |
| Screen-reader users can move between cards | "Next" and "Previous" accessibility actions (`RecapView.swift:121-122`); the tap zones are hidden from VoiceOver (`:50`). |

## Fix before commit
1. **The building step still holds Continue for 9 s under VoiceOver/TalkBack and Reduce Motion.** `timed` is `(isBeat && !reduceMotion && !voiceOver) || (step == .building && !beatDone)`: the second half has no accessibility check (`OnboardingFlow.swift:62`; `OnboardingScreen.kt:157`). It never moves on by itself, so 2.2.1 is not broken. But a screen-reader user meets a disabled Continue button with no reason given, and the escape is a pause button. Founder's note "nothing is timed when the screen reader or reduced motion is on" is therefore not quite true. **Fix:** with VoiceOver/TalkBack or Reduce Motion on, start the building step with `beatDone = true`. One condition on each platform.
2. **A screen-reader user is never told where they are in the recap.** The progress bars are hidden from VoiceOver (`RecapView.swift:62`), and nothing else says "card 2 of 6". **Fix:** add the position to the card's accessibility label ("2 of 6"), on both platforms. Onboarding already speaks its step on Android (the `ob_step` string on the progress row in `OnboardingScreen.kt`); check that iOS does too.

**Re-checked 2026-11-24, both fixed:** (1) `OnboardingFlow.swift:245` `beatDone = reduceMotion || voiceOver`; Android `OnboardingScreen.kt:113` `remember(step) { still || spoken }`. (2) "Card N of M" / "Karte N von M" on the progress element (`RecapView.swift:65`, `RecapScreen.kt:103`), not the card label. That is accepted, but whether VoiceOver hears it after "Next" without swiping back up is only decidable on a phone: checklist step 13. If it fails, the fix is an announcement on card change (iOS `AccessibilityNotification.Announcement`, Android a polite live region on that row). **Verdict now: APPROVE.**

## Worth doing, not blocking
3. **German gets less time than English for the same card.** The timer counts words, and German packs more into fewer, longer words (compounds). Research's DE recap line "Netflix hat dir 3-mal etwas abgebucht – insgesamt €30." is about the same length on screen as the EN one but scores differently. Most cards hit the 10 s floor anyway, so this is inferred and probably small. If it matters, count characters (~6 per word) instead of spaces.
4. **Large text** makes cards longer to read, but the time doesn't change. Pause covers it; no change needed.
5. **Other assistive tech:** iOS checks VoiceOver only. Switch Control and Voice Control users still get the timer. Pause covers them too (2.2.1 is met by pause). Adding `UIAccessibility.isSwitchControlRunning` to the check is one line, if wanted.

## Against the flows
- **Flow 06 (recap):** it plays as a story and lands on a final card the person closes. ✓
- **Flow 01 (onboarding):** two timed beats with questions between them, a pause that holds per step, and taps that move on. ✓ The 15-step length is a separate item (Research item 8, Design owns it).
- **Karan's rule (2026-11-22):** reader-paced and always pausable. ✓

## Not checked (as Founder says)
A real phone, VoiceOver or TalkBack, German, large text. My VoiceOver checklist for Karan (`design-reports/2026-11-17-voiceover-check/`) has two steps that cover this: 1 (a beat must not move on) and 11 (it moves on again with VoiceOver off). I've updated that checklist for the new timings: step 1 now waits 15 s, and a step 12 checks that the recap's pause holds across cards.
