# VoiceOver check on Karan's iPhone: ten minutes, thirteen ticks

_Design · 2026-11-17. This checks Engineering's fix of the five serious accessibility items (`claude/co-engineering-7c0ed6@be5908d`, report `engineering-reports/2026-11-04-a11y-serious-five/`). Nobody has run it with VoiceOver: the simulator has none. Only a phone can answer these._

**Before you start:** the build on the phone must include be5908d. Check with Engineering, because that branch is not merged. Use demo mode ("Try it first") so no real data is involved.

**VoiceOver on and off:** Settings → Accessibility → Accessibility Shortcut → VoiceOver. After that, a triple-click of the side button switches it on and off. With VoiceOver on, swipe right to move to the next item and double-tap to press.

| # | Do this | Pass if you hear | Finding |
|---|---|---|---|
| 1 | Onboarding: arrive on a story beat and wait 15 s (a beat now lasts 12 s) | The beat **does not move on by itself** | 2.2.1 |
| 2 | Onboarding: swipe to the back control | "Back, button" | 4.1.2 |
| 3 | Onboarding: the name field, then type a letter | "Name, text field", then the typed letter is read | 3.3.2 |
| 4 | Onboarding: the income field | A real name such as "Monthly income", **not** "e.g. 1200" | 3.3.2 |
| 5 | Onboarding: a choice card (e.g. goals) | Its name **and** "selected" after you double-tap it | 4.1.2, 1.4.1 |
| 6 | Ask: send "how am I doing" | "Thinking…" or similar, then **the reply is read without you moving** | 4.1.3 |
| 7 | Ask: swipe onto a reply bubble | "Jade said: …" as one item | 1.3.1 |
| 8 | Ask: ask for a change (e.g. "move my last coffee to Eating out"), then swipe up or down on the reply | "Undo" offered as an action | 4.1.3 |
| 9 | Fix a merchant's category for all its rows, then wait | The undo message **stays** and is read out; it has a Dismiss | 2.2.1 |
| 10 | Settings → Display & Text Size → Larger Text, set to max; reopen Overview and onboarding | No text overlaps another; buttons still tappable | 1.4.4 (verifier concern 1) |
| 11 | Turn VoiceOver off; open onboarding | The story beats **do** move on by themselves again | no regression |
| 12 | VoiceOver still off: open a recap, tap pause, then tap to the next card | The next card stays paused too (needs Founder's StoryPace build, D-founder-7) | 2.2.2 |
| 13 | VoiceOver on: open a recap, swipe up or down on a card to pick "Next" and double-tap | You hear which card you're on ("Card 3 of 6") **without swiping back to the top**. If you don't, Founder adds an announcement on card change. | 1.3.1 |

**Report back:** just the numbers that failed, e.g. "4 and 10 fail", in the Founder session. Design turns each failure into a fix spec for Engineering.

**Not covered here:** Android TalkBack. If Karan has an Android phone, the same eleven steps apply with TalkBack (Settings → Accessibility → TalkBack). Otherwise it needs an emulator image with TalkBack, planned as Design's next emulator session.
