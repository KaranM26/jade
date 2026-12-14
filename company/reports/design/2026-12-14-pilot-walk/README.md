# Pilot walk, rebuilt iOS app (22ff616): Design, 2026-12-14

**Hand-over:** for `company/reports/design/2026-12-14-pilot-walk/`. The hook blocks Design from writing to company/, so Founder copies this folder across (README plus `shots/`, 50 PNGs).

**Build and setup:**
- Commit 22ff616, copied to `~/Library/Caches/jade-design-walk/ios`, Debug build.
- Simulator: my own "Design Walk 17 Pro" (30592FF1…, iOS 26.5).
- Data: the pilot fixture CSV, 87 rows, 28.08 to 12.12.2026.

**Runs:**
- **EN run (install 1):** full first run, then daily use. During review I tapped one tag, then Undo. That caused M5 below.
- **DE run (install 2):** clean install in de-AT; nothing in the review was touched.
- **Largest text size:** accessibility XXXL, on the welcome, import, review and Overview screens.

**Shortcuts I took:**
- `-JadeNoLogin` skipped the sign-in gate, after I had looked at the gate itself.
- `-JadeImportFile` replaced the system file picker, because the simulator's picker can't search. Everything after picking the file is the real flow.

**Known items not re-reported:** B7, B5/B6, B3, B9, E2, E7, E4/P2, E12/E6, E9.

## Verdict

The numbers are right once a statement is in and nobody touches the review. Cycle totals, Recap and the 30-day figure all match the CSV (checks below).

What a friend meets **tonight** is the problem. Setup has no import door. Setup teaches a per-day budget. After the import, Overview says nothing has come in, because the statement's last two weeks fall into no cycle. Plan and Overview give two different "Free to spend" numbers.

M1 has a workaround: tell the friend the path. M2 to M4 are wrong or contradictory numbers on the first screens.

## MUST: stops or embarrasses a pilot user tonight

| # | Finding | Shots | Breaks |
|---|---|---|---|
| M1 | **Setup has no import door.** The only doors are Connect a bank (Plus), Add by hand, and "I'll add data later". A friend holding a CSV must find Overview → "Add your spending" → "Finish setting up" → Import a statement. *Tonight's workaround:* tell them that path. | a10, c06, a15 | Flow 15 §3 step 4 (four doors); Flow 02 |
| M2 | **The imported statement lands in no cycle.** The cycle runs from setup day to the day before payday ("14 – 27 Dec"). The statement's rows from 28 Nov to 13 Dec (16 rows, in €5,630, out €1,652.44 without savings) sit in no cycle. History lists only Aug 28 / Sept 28 / Oct 28 / Current. So right after a successful import, Overview reads "Left over so far €1,436 · Nothing has come in yet this cycle · No transactions yet this cycle". It is the same in DE. A real friend's statement up to this week does the same. This ties to Karan's pending cycle-rule pick. | a18, a22, b02, b03, c16 | Flow 15 §2 (first month), §5/§6 |
| M3 | **Setup teaches a per-day budget, and its first number is wrong.** The per-day figure appears on: Income step "≈ €106 a day…"; payoff "≈ €106 pro Tag… nach Fixkosten und Sparen"; "Dein Tagesbetrag wird gesetzt…"; "≈ €106/Tag für die nächsten 14 Tage". In the EN run a "€160 save target" appeared that I was never asked for. The last setup screen says **€1,484** this cycle (3,180 × 14/30). Overview one tap later says **Expected +€1,436** (3,180 × 14/31). Same inputs, €48 apart. | a06, a08, a09, a11, a12, c03, c05, c07, c08, c16 | Flow 15 §1.3, §1.4 (no per-day figure), §3 |
| M4 | **Two "Free to spend" numbers, €942 apart.** Overview: "Free to spend €334 after your €160 savings goal". That is correct: 1,436 − 942 bills still to come − 160. Plan: "Free to spend €1,276" and "€638 / week", which leaves out the €942 bills still to come. Before any import, Overview said "Free to spend €1,324", also leaving out the €890 rent entered in setup. | a13, a22, b09 | Flow 15 §1.4 (free to spend = left over − bills still to come − goal) |
| M5 | **One tap in "Check what came in" counts savings as spending, and Undo doesn't fully undo it.** On the "Moved to your own accounts −€1,200" group, the row tag reads "Money out" (DE "Ausgaben") even though the row is not counted. The tag is itself a one-tap toggle. I tapped it once, then Undo, then "Looks right". After that, every closed cycle counted the €300: Oct out €2,476 instead of €2,176; Recap "€705 left over" instead of €1,005; "Other €300 · 12%" in Where it goes; Recap "Other moved most — €300 up". Find & edit showed the row as "Other" with no moved marker. The clean DE run, untouched, is correct. **Repro (seen once; Engineering to confirm):** fresh install → import the fixture → in review tap the tag on the moved group → Undo → Looks right → History, Oct cycle. | a20, a21, c15 (tag says Ausgaben), b01, b04, b05, b07, b08 vs c17, c18 | Flow 15 §4 (menus, neutral decided outcomes); B2 |
| M6 | **"Suggested weekly allowance" makes up habits.** With no data at all: "Based on your habits: ~€186/week groceries and ~€186/week eating out". After import: ~€111 / ~€32. This is the old model on the Overview's first screen. | a14, a22 | Flow 15 §1.6 |
| M7 | **English in German setup:** the borrowed-money question's first answer reads "No". The pilot rule treats this like E12. | c04 | Flow 02; E12 rule |
| M8 | **At the largest text size (only if the friend uses it):** E7 is still open: the hero shows "€1.43 / 6". The review also breaks words mid-word ("Ein / nahmen", "Einn / ahm / en") and cuts amounts ("+€15.4…"). The Face ID sheet cuts its title and body ("Mit Face ID s…"). Import column names are cut ("Buch…atum"). Fix it all with E7. | c12, c13, c10, c11 | E7; Flow 15 §4 |

## LATER

- **The review's top totals include moved money in both directions.** "Einnahmen +€15,484.74" includes the €200 that its own row calls "Verschoben, keine Einnahme". "Ausgaben −€8,936.96" includes the €1,200 sent to savings; without it the figure is −7,736.96. Fold this into E2's fix: count only counted rows. (c14)
- **Privacy copy breaks Legal's "kept" wording rule:**
  - "Nothing is being sent anywhere" / „Es wird nichts irgendwohin gesendet“ (c07).
  - The import sheet's "never leaves it" (a16).
  - The gate's "Encrypted… only you hold the key" (a01): check this against Legal's line.
- **Keyboard issues:**
  - The keyboard stays up on the interstitial (a04).
  - The decimal keypad has no Done button (a05, c03).
  - Austrian German gets "." as the decimal key (c03).
- **Setup copy left over from the old model:**
  - "This shapes how cautious my numbers are" / „wie vorsichtig meine Zahlen sind“ (a07). Flow 15 has no caution mode.
  - "Ja, aus meinem Ersparten" is offered as *borrowed* money.
  - The Plan module card says "safe-to-spend per week" / „sicher verfügbar pro Woche“.
  - The nudges screen says "the tree banks what you saved" / „dein Baum das Gesparte einlagert“. Karan's (c) says the tree grows with money moved to savings.
- The cycle-day picker stops at the 28th.
- After a relaunch on the empty state, the Overview hero showed once, then was missing.
- The review sheet opens about 20 s after Overview appears (currency conversion and auto-categorising run first).
- The hero's "Still to come" prints raw bank strings with invoice numbers: "A1 Telekom Austria AG Rechnung 7712093381" (a22, c16).
- Where it goes shows "+€153" deltas in red (b04).
- The Recap is titled "Your month" / „Dein Monat“ for a cycle. The Recap opens by itself at launch.
- **Demo recap ("Try it first, no account"):** "€1,271 left over. In €2,600, bills €36, everyday €1,293" next to canned text "spent about €610 of your cycle budget… under pace" (a03). It is MUST only if the friend can reach the demo. The release build's sign-in gate (B8) may hide it.

## Checked and passing

- **Settings → Categories:** a Bills/Everyday picker on every category. "Household & personal care" is one category. Credit card is Everyday. Matches Karan's (a) and (b). (b06)
- **Clean DE numbers match the CSV:**
  - Cycle "out": Aug €2,031 = 2,030.80; Sept €1,788 = 2,177.46 − 300 − 89.90; Oct €2,176 = 2,176.26.
  - "€3,570 kept over 3 cycles" = 1,005 + 1,392 + 1,173.
  - Recap: 3,181 − 942 − 1,234 = 1,005.
  - 30 days: €1,830 = 1,830.76.
  - (c17, c18)
- **Review grouping:**
  - Rent 4 × 890 = €3,560.
  - Card bills grouped under Credit card.
  - The incoming €200 is marked "Eigene Überweisung · Verschoben, keine Einnahme".
  - The PayPal refund is tagged "Geld zurück". I did not open the Money back choice.
  - (c14, c15)
- **Tab bar:** four labelled tabs in EN and DE, readable at XXXL (c09).
- **Overview after import:** "Still to come about €942" and "Free to spend €334" add up (a22).

## Not covered

The real bank route; the Money back choice menu; a payment's correction sheet (B5/B6, known); VoiceOver; dark mode; the system file picker.

## Reproduce the CSV checks

```
python3 - <<'E'
import csv,io
p='<fixture>/pilot-statement.csv'   # company/reports/engineering/2026-12-13-pilot-fixture/
raw=open(p,encoding='utf-8-sig').read(); rows=list(csv.DictReader(io.StringIO(raw),delimiter=';'))
a=lambda r: float(r['Betrag'].replace('.','').replace(',','.'))
mv=[r for r in rows if 'Sparkonto' in r['Empfänger/Auftraggeber']]
print(sum(a(r) for r in rows if a(r)>0), sum(a(r) for r in rows if a(r)<0), [a(r) for r in mv])
E
```

Expected: in 15,484.74 · out −8,936.96 · moved −300 × 4, +200.
