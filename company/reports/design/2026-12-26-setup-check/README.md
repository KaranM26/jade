# Setup (Flow 16), group 3 fixes, groups 4-5: checked on screen
Design, 2026-12-26. Build 39cb8cee, iOS Simulator, made-up data. German mostly; English for Overview, Savings, Budget and import; largest text for setup.

| Part | Verdict |
|---|---|
| Shorter setup | **APPROVE IF** findings 1-3 are fixed |
| Group 3 fixes (c306d037) | **APPROVED** |
| Group 4 (a509dc56) | **APPROVED**, with finding 4 |
| Group 5, CSV guard | Not seen on screen; Engineering's tests only |
| Lock-screen widgets (89b04158) | Code and German read, correct. The simulator would not open the lock-screen editor: needs a real phone |

## Must fix
1. **A door does not open when tapped.** The Face ID question comes first; the importer opens only after "Spaeter". Cause: `JadeRootView.swift:736` offers the lock whenever `offerDue`. Offer it after the door is finished or closed. Shot 01.
2. **Largest text.** The Goals title fills the screen: no answer visible, Continue grey. Words break: "Rechnunge/n", "Kontoaus/zug", "Kreditkart/enabrech/nung". Cap titles at accessibility1; on doors put the icon above the text and drop the chevron. Shots 02-04.
3. **Skipping the income question can turn a normal month into a loss.** Pay day 28, pay landed Fri 27 Nov (28 Nov was a Saturday), "Start the cycle when my salary lands" is on. No income typed: Money in EUR 0, net -1.800. Income 3180 typed, nothing else changed: Money in 5.630, net +3.830. Cause: `Payday.rule`, `guard learn, income > 0`. `PaydayStart.suggestion` already falls back to the largest payment in; do the same. The bug is older than the setup, but the setup now makes skipping easy. Shots 16, 17.

## Should fix
4. Medium widget with no money in: "Spent EUR 1.578 of EUR 0" and an empty bar. Leave both out when money in is 0. Shot 15.
5. Settings -> Budget after skipping: red "Plan: 0,00 in - 0,00 ... = about 0,00 free a month". Show "No plan yet" instead. Shot 19.
6. Country and month-start boxes react only on the words, not on the right side of the box.
7. Skipped plan: title says "Das ist dein Plan", text says "Noch kein Plan". My gap in the flow; title is now "Your plan" / "Dein Plan". Shot 05.
8. Number keyboard hides the gap answers and has no "Fertig". Shot 06.
9. Empty Overview shows two cards saying the same; hide the top one while the four doors show. Shot 07.

## Small
- English left in German: "1 holding" (Savings), "tracking 1 holding" (Portfolio).
- "Kontostand hinzufuegen" is cut in the sheet's bar ("Kontostand hi..."): use "Kontostand". Shot 13.
- The card door opens a sheet titled "Kontoauszug importieren": use "Kreditkartenabrechnung hinzufuegen". "Datei auswaehlen" is still iOS blue. Shot 11.
- New bill row: not focused, no EUR sign. "Sehr unregelmaessig" is left-aligned; centre it.
- VoiceOver: reminder ticks read "Ausgewaehlt"; setup titles have no header trait.
- Plan module text still says "sicher verfuegbar"; should be "frei verfuegbar".
- English dates: chart and Budget say "Dec 1", the rest "1 Dec".
- Welcome text is partly behind the button at the largest size.
- German (umlauts as in the app): "Mein Monat beginnt am", "Wie regelmaessig kommt es?", "Kommt rein, etwa" (not "Rein, etwa"). The rest is good.

## Works
Eight screens; Back keeps answers; each money question asked once; sum 2.050 - 840 - 200 = 1.010; reminder permission only on tap; answers arrive in Settings; "very irregular" shows no date. Savings: portfolio-only hides tree and safety net, a typed account keeps counting as bank after renaming and in the other language, EUR 1.500 format. Broker and damaged files explain themselves, nothing saved, green button. Second file: 4 new, 87 already known. "As of" goes away with new payments. Day figure holds bills back: (3.830 - 14) / 2 = 1.908. Dark Overview and importer fine.

## Not checked
Lock-screen widgets drawn; CSV export; Siri spoken (wording read); save error; savings above income; bank and manual doors to the end; setup in English and in dark; VoiceOver by ear; a real phone. "About a minute" is still an ASSUMPTION: nobody has been timed.

## For Legal / Founder
"So gehen wir damit um" opens the 5 Sep page: English only, says data lives "inside your browser", does not list every path. Needed before the pilot. Shot 10.

---
# Re-check of 6dd978da (same day): **setup APPROVED**
Shots in `recheck/`.

| Must fix | Result |
|---|---|
| 1. Door opens first | Fixed. The card door opened the importer at once, Face ID came after the import |
| 2. Largest text | Fixed for titles, welcome, plan, reminders and doors. Three words still break, see below |
| 3. Early pay with income skipped | Fixed. Pay day 28: month 27 Nov - 27 Dec, 5.630 in, net 3.830. Also right with a month start on the 1st |

Should-fixes seen working: whole box opens the menu, skipped-plan title, bill focus and EUR sign, Budget's two questions and "Noch kein Plan", one card on the empty Overview, "Fertig" key. Widget with no money in: read in code only (the early-pay fix means my data no longer produces it).

Left, none blocks:
1. After an import the Face ID question comes before the review sheet; the review follows after "Spaeter", nothing is lost. Better: after the review. Shot 03.
2. Medium and small widget: "661 a day" from numbers dated 12 Dec. The lock-screen widget already drops the day figure when dated; do the same. Shot 12.
3. Largest text: "Rechnunge/n", "unregelmaessi/g", "Kreditkartenab/rechnung" break without a hyphen. Soft hyphens in the German strings would fix it without shrinking text. Shots 07, 08, 10.
4. "Fertig" lies on top of "Weiter". Hide "Weiter" while the keyboard is open. Shot 01.
5. Importer titles are cut next to "91 importieren" ("Kreditk...", "Kontoa..."); my card title was too long. Use "Karte" and "Auszug". Shot 02.

English dates: yes, "1 Dec" everywhere on screen.
Not checked again: bank and manual doors, bank -> "import a statement instead", English, dark, VoiceOver, real phone.

---
# 967fa3ef: the five small points (same day): **four done, one label left**
Shots 13-21 in `recheck/`.
- Face ID comes after the import review. Done (18, 19).
- Medium widget shows no "a day" when dated. Done on screen (20). Small widget: same line of code, not seen.
- "Weiter" steps aside for the number keyboard. Done (15). Name field and hardware keyboard not tried.
- Importer title from the card door: "Karte", whole. Done (17). "Auszug" / English titles read in code.
- Word breaks: "Rechnun-gen" and "unregel-maessig" are right (13, 14). The card door breaks as "Kreditkartena-brechnung", which is wrong German (16): cap that one label.
- English dates: day first in Overview, History and the month chart (21). "Sept" stays: normal British short form, used everywhere.

# 48d0d3ae: card door label capped at accessibility2
Whole on the 402 pt simulator (Engineering's screenshot), but the word ends at 645 of about 648 usable: under 2 pt spare. Calculated, not seen: it breaks again on 393, 390 and 375 pt phones. Asked for accessibility1, which needs about 85% of the width and fits at 375 pt.

# 0f87a6a4: cap lowered to accessibility1
Whole on a 375 pt iPhone SE at accessibility5, German (Engineering's screenshot). Setup review closed.
