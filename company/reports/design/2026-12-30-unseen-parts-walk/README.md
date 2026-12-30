# Walk of the unseen parts of 0f87a6a4 (2026-12-30)

Seen on one iPhone simulator, Debug build of 0f87a6a4, signed out (`-JadeNoLogin`), made-up data only.
Findings only: no fixes, no new design. Dark mode comes first, as asked.

**The most serious findings are not about dark mode: A, B and C below.** A and B stop people during setup. C shows a number that is too high.

## Dark mode, biggest first

| # | What is wrong | Where | Shot |
|---|---|---|---|
| 1 | The four door icons nearly vanish: dark blue on dark, contrast 2.03:1 (3:1 is needed; light mode has 4.49:1) | Setup, "Where's your money?" | [shot](shots/01-doors-dark.jpg) |
| 2 | Input boxes barely differ from the page (1.04 to 1.13:1), have no outline, and the hint text is faint. The plan card is similarly faint. Light mode is clear | Setup: name, income, bills, savings | [shot](shots/02-input-dark.jpg) |
| 3 | The savings tree sits in a pale, light-mode box, the brightest thing on the screen. The month story's streak card has the same box | Savings, month story | [savings](shots/03-savings-tree-dark.jpg), [story](shots/03-story-dark.jpg) |
| 4 | Empty choice circles are faint: 2.25:1 dark, 2.05:1 light. In Find & edit the white tick on pale green is hard to see | Setup goals, Find & edit | [ticks](shots/04-ticks-dark.jpg), [goals](shots/d03-goals.jpg) |
| 5 | Small: pure white and cream text are mixed; in Find & edit the bottom buttons are see-through over the rows | Several | [shot](shots/04-ticks-dark.jpg) |

Fine in dark: welcome, reminders, importer and review, Face ID, Overview hero, History and its ring, Plan, Subscriptions, Chats (empty), Settings, Modules, Categories, notifications, delete warning, + menu, Ask, empty Portfolio, small widget.

## Both modes, biggest first

| # | What is wrong | How sure | Shot |
|---|---|---|---|
| **A** | **Setup, bills: "Done" does nothing in a bill's amount box.** Continue is hidden behind the keypad, and only an unexplained long drag gets out. A tap where Continue had been typed a 0: rent 620 became 6200 | Every time tried. Cause read in code: the amount box is not connected to the keyboard's Done (`OnboardingFlow.swift`, `billRow`) | [shot](shots/A-bill-done-dead.jpg) |
| **B** | **Setup, income: the Done key is an empty circle** if a name was typed on page 1. Tapped in the first run, it did nothing; a drag down closes the keypad. Without a name, Done works | 2 of 2 runs with a name. Cause not found | [shot](shots/B-done-blank.jpg) |
| **C** | **"Free to spend" ignores the bills typed in setup.** Pay 1.850, rent 620, save 150: setup said €1.080 for everything else. After the pay is entered, Overview says €1.695 free and Plan says €360 a week. With rent counted it is about €1.075 and €228 | Seen, and read in code. Flow 15 says typed bills "stand in" before there is data, but also that the note is "never part of the sum", so **the rule needs a decision, not only a fix** | [Overview](shots/C-overview-free-to-spend.jpg), [Plan](shots/C-plan-ignores-rent.jpg) |
| D | Subscriptions says "0 % des Budgets" when no budget is set. At the largest text the label spills out of its pill | Seen; the 0 also read in code | [0 %](shots/D-abos-zero.jpg), [largest](shots/D-abos-largest.jpg) |
| E | Someone who only types payments by hand and pauses for two weeks is told "Das stammt aus deinem letzten Import", though they never imported. The pace card and "Auf Kurs für €92" still make claims over days with no entries | Seen with demo data; read in code | [shot](shots/E-hand-only-old.jpg) |
| F | Small widget, German, largest text, App Lock on: the note does not fit; the lock and the last line are cut. The "Zyklus ist vorbei" note is longer, so it probably does the same (not seen). The title is also cut to "Übrig in diesem…" | Seen | [shot](shots/w4.jpg) |
| G | English inside German: Settings shows "Download every payment (CSV)…". With German chosen inside Jade on an English phone, the widget stays English; it follows only the phone | Both seen (simulator) | [Settings](shots/G-english-line.jpg), [widget](shots/w3.jpg) |
| H | Bank door, signed out: "Continue to your bank" opens Jade's own email and password form, titled only "Connect a bank". It follows directly on the promise never to see your bank login. No heading, no way to create an account, no Back. Pilot testers sign in earlier, so few should meet it | Seen | [shot](shots/H-bank-sign-in.jpg) |
| I | Old import at the largest text: the warning card fills the first screen and pushes the number off. The same date then appears again in the hero | Seen | [shot](shots/I-old-import-largest.jpg) |
| J | Small: German titles cut ("Ausgabe hinz…", "Suchen & bearbe…", "Neue Buchungen…"); amount hint "0.00" with a point; pace chart says "Dec 1" where the rest says "1 Dec"; a first-ever balance says "Seit dem letzten Mal gewachsen"; the payment sheet does not show the current category at the top; History's category rows have no colour matching the ring; the hero says "net this month", the widget "left this cycle"; at the largest text the door icons outgrow their circle | Seen | [title](shots/J-title-cut.jpg) |

**For Legal (L):** the bank explainer says a sync's answer "comes straight back to this device" and does not mention Jade's server. The doors page says the connection goes through Enable Banking "and Jade's server". One of the two needs correcting. Also check "The server holds a login and a subscription tier" against Legal's own list. [explainer](shots/L-explainer.jpg), [doors](shots/01-doors-dark.jpg)

## Passed
- **English setup:** with all answers and with the money questions skipped; doors readable at the largest text.
- **Bank door:** to the empty sign-in form, then stopped. Face ID is asked after the door.
- **Manual door:** opens the form directly, Face ID after it. "4,80" and "1.850,00" are read correctly, zero cannot be saved, an identical payment asks first.
- **Small widget:** no payments, a recent number, a dated number without "a day", and App Lock, which hid the numbers within about 2 seconds. English fits at the largest text. Shots: [recent](shots/w1.jpg), [locked](shots/w2.jpg), [dated](shots/w3.jpg), [German](shots/w4.jpg).

## Not seen
- Anything past the bank sign-in: bank list, waiting, result, reconnect. Read in code only.
- The bank door's "Import a statement instead" and "Not now".
- Small widget with a negative number, with pay still expected, and after the cycle has ended.

## For Karan, on a real iPhone
1. **VoiceOver by ear:** setup, Overview, one payment, the import review.
2. **Lock-screen widgets:** the rectangular, round and one-line ones; phone locked and unlocked; App Lock on.
3. **Setup keypad (A and B):** only on a phone or test account without your data. Does Done work in the income box and in a bill's amount?
4. **Widget language (G):** set Jade to German with the phone in English. Does the widget follow?
