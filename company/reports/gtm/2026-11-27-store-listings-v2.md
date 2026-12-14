# Jade store listings v2, iOS + Google Play, de-AT / de-DE / en

**DRAFT - NOT LEGAL CLEARED.** Route: copywriter draft -> **Legal review of every line and the Claims Register** -> Founder (Karan). Nothing here is submitted, posted or sent. Store submission is on the charter approval list and needs Karan.

Date: 2026-11-27. Author: copywriter (Sonnet 5.5). Supersedes `2026-11-13-store-listings.md` (v1). Legal's verdicts of 2026-11-13 stay applied.

## Read me first

- **Counts were NOT computed by script.** This session had no shell, so I could not run Python. Counts below for name, subtitle, promo, keywords, short description and captions are **hand counts**, done twice. Description lengths are **estimates** (about 1,700 to 1,900 characters each, far under 4000). A script that recomputes every field with `len()` and fails on any overrun is ready at `/private/tmp/claude-501/-Users-karanmody-Documents-Finance-finly-cloud/10600446-74b7-43a3-95f7-0f98be1ce990/scratchpad/build_v2.py`; three small text edits to it are listed in `.../scratchpad/fixes.md` (same folder) so it matches this file. Running it overwrites this file with computed counts. **Brief item not met until that is run.**
- **Charter check:** read first, no conflict with the brief.
- **Scope (D-gtm-1/2, Karan):** Free + Plus only; separate de-AT localisation. No Max, Discover, Pulse, live prices, charts or portfolio anywhere in the copy.
- **What changed from v1:**
  1. Plain money words, short sentences, no metaphors (`jade-must-feel-easy`, Karan 2026-11-22). Cut: "Der Jänner / Januar ist lang?", "im Blick", "auf einen Blick", "Kontingent", "Zahlungseingang", "von Gehalt zu Gehalt". Sentences are sized to be read aloud to someone on 14 salaries with no finance vocabulary. I have not tested them with such a person; the simplicity report's own test plan (section 7) includes one Austrian on 14 salaries, and these listings should go through it.
  2. The lead is the panel v2 idea written as an offer, never as demand: check the number on your **own** statements for one or two months, free, no bank connection, then decide. The panel is synthetic (Haiku personas, n=24, 0 of 24 would pay in month one) and is a **hypothesis only**. No panel number and no "users want" appears in the copy. The copy does not promise accuracy: it says what Jade does and says the number is an estimate that depends on what you enter.
  3. Tier "Plus" is now named (v1 said "Abo"). Price stays `[PRICE]`.
  4. Six screenshot captions per locale (section 3).
  5. Claims register renumbered (section 4): v1 ID, "changed since v1", Legal's status per row.
- **Kept:** no bank-sync lines (L2 open, Apple 3.2.1(viii)); no "Where your data goes" pointer (C14 blocked until the page ships); no "no tracking" on Android; `[PRICE]`; AI-assistant disclosure; no competitor names; no bank names.
- **Discrepancy to check (Design / Engineering):** the Overview verdict screen shows a **per-day** number plus days left (`VerdictHero.swift:44-73`, simplicity report 2026-11-22), while v1's lead said "one number until payday". v2 says "a number until your next payday" and "also per day"; caption 1 says "per day". If the one-unit decision (report item 7) lands differently, caption 1 and the line "Jade zeigt sie dir auch pro Tag" change.
- **Gates outside the copy:** in-app "Jade is an AI assistant" label before Ask Jade goes public (G8); trademark clearance for "Jade" (L11); DSA trader declaration and Impressum (G1); App Privacy label and Play Data safety form (ML Kit) must match the text; paid-tier consumer terms (L5) before the Plus line goes live.
- **Android gate found in the screen review:** 48 English strings have no German version on Android (login headline, consent and others; simplicity report section 5). Do not publish the Play de-AT and de-DE listings before they are translated, or the screenshots and the first screen will show English.
- **Free-tier retention is unmeasured** (panel: P018 and P023 would not keep using Free if they must import statements by hand each month). The Plus line stays short; the check-first lead carries the page.
- **Austrian vs German word choices:** gratis (AT) / kostenlos (DE); Kassabon (AT) / Kassenbon (DE); Handy (AT) / Smartphone (DE) on Android; "Gehalt oder Lohn" and "13. und 14. Gehalt" in AT only; "nächstes Gehalt" (AT) / "nächster Gehaltseingang" (DE); "Bankkonto" in the DE subtitle. "Jänner" no longer appears (that line was cut); if a month line is re-added: AT Jänner, DE Januar.
- **Limits used:** App Store name 30, subtitle 30, keywords 100, promo 170, description 4000; Play title 30, short 80, full 4000. Re-count in App Store Connect and Play Console before pasting.

---

# 1. iOS App Store

## 1.1 de-AT (Österreich)

**Name (27/30):** `Jade: Budget bis zum Gehalt`

**Subtitle (27/30):** `Gratis, ohne Bankverbindung`
- Alternate A (25): `Deine Zahl bis zum Gehalt`
- Alternate B (18): `Erst gratis prüfen`

**Promo text (166/170):**
Gratis prüfen, ohne Bankverbindung: Lade deine eigenen Kontoauszüge in die App und sieh, wie viel du bis zum Gehalt ausgeben kannst. Mit Ask Jade, dem KI-Assistenten.

**Keywords (90/100):**
`Haushaltsbuch,Ausgaben,Kontoauszug,Abos,Schulden,Sparziel,Finanzen,Beleg,KI,Assistent,Lohn`

**Description (estimate ~1,750/4000):**

```
Wie viel kannst du bis zum nächsten Gehalt noch ausgeben? Jade zeigt dir dafür eine Zahl.

ERST PRÜFEN, DANN ENTSCHEIDEN
Lade deine eigenen Kontoauszüge in die App. Das ist gratis und braucht keine Bankverbindung. Vergleiche die Zahl ein bis zwei Monate lang mit deinen echten Ausgaben. Danach entscheidest du, ob Jade zu dir passt.

SO RECHNET JADE
Jade nimmt dein Gehalt oder deinen Lohn. Es zieht ab, was schon ausgegeben ist und was noch fest fällig ist. Was übrig bleibt, ist deine Zahl bis zum nächsten Gehalt. Jade zeigt sie dir auch pro Tag. Die Zahl ist eine Schätzung. Sie hängt davon ab, was du einträgst. Jade rechnet auch mit 13. und 14. Gehalt.

DAS KANNST DU GRATIS
- Kontoauszug als CSV oder Excel laden (PDF mit KI)
- Ausgaben selbst eintragen
- Kassabons fotografieren
- Kategorien jederzeit ändern
- Abos, Schulden, Sparziele und Plan ansehen

ASK JADE: DEIN KI-ASSISTENT
Ask Jade ist ein KI-Assistent, kein Mensch. Du schreibst ihm in normalen Sätzen. Er kann Dinge in der App für dich erledigen. Im Gratis-Plan gibt es jeden Monat eine bestimmte Anzahl Fragen. Antworten können Fehler enthalten. Ask Jade gibt keine Finanzberatung.

DEINE DATEN
Deine Finanzdaten werden verschlüsselt auf deinem iPhone gespeichert, nicht auf unseren Servern. Keine Werbung, keine Werbe-Tracker, keine Provisionen: Jade verdient nichts daran, dir etwas zu vermitteln. Manche Funktionen senden Daten, zum Beispiel Ask Jade und der PDF-Import mit KI.

MIT PLUS
Plus gibt dir jeden Monat mehr Fragen an Ask Jade.

Jade gibt es auf Deutsch und Englisch.
```

**What's new 1.0 (estimate ~130):**
Die erste Version von Jade: die Zahl bis zum Gehalt, gratis prüfen mit deinen eigenen Kontoauszügen, Ask Jade als KI-Assistent.

## 1.2 de-DE (Deutschland)

**Name (27/30):** `Jade: Budget bis zum Gehalt`

**Subtitle (25/30):** `Kostenlos, ohne Bankkonto`
- Alternate A (25): `Deine Zahl bis zum Gehalt`
- Alternate B (21): `Erst kostenlos prüfen`

**Promo text (169/170):**
Kostenlos prüfen, ohne Bankverbindung: Lade deine eigenen Kontoauszüge in die App und sieh, wie viel du bis zum Gehalt ausgeben kannst. Mit Ask Jade, dem KI-Assistenten.

**Keywords (95/100):**
`Haushaltsbuch,Ausgaben,Kontoauszug,Abos,Schulden,Sparziel,Finanzen,Beleg,KI,Assistent,Fixkosten`

**Description (estimate ~1,700/4000):**

```
Wie viel kannst du bis zum nächsten Gehalt noch ausgeben? Jade zeigt dir dafür eine Zahl.

ERST PRÜFEN, DANN ENTSCHEIDEN
Lade deine eigenen Kontoauszüge in die App. Das ist kostenlos und braucht keine Bankverbindung. Vergleiche die Zahl ein bis zwei Monate lang mit deinen echten Ausgaben. Danach entscheidest du, ob Jade zu dir passt.

SO RECHNET JADE
Jade nimmt dein Gehalt. Es zieht ab, was schon ausgegeben ist und was noch fest fällig ist. Was übrig bleibt, ist deine Zahl bis zum nächsten Gehaltseingang. Jade zeigt sie dir auch pro Tag. Die Zahl ist eine Schätzung. Sie hängt davon ab, was du einträgst.

DAS KANNST DU KOSTENLOS
- Kontoauszug als CSV oder Excel laden (PDF mit KI)
- Ausgaben selbst eintragen
- Kassenbons fotografieren
- Kategorien jederzeit ändern
- Abos, Schulden, Sparziele und Plan ansehen

ASK JADE: DEIN KI-ASSISTENT
Ask Jade ist ein KI-Assistent, kein Mensch. Du schreibst ihm in normalen Sätzen. Er kann Dinge in der App für dich erledigen. Im kostenlosen Plan gibt es jeden Monat eine bestimmte Anzahl Fragen. Antworten können Fehler enthalten. Ask Jade gibt keine Finanzberatung.

DEINE DATEN
Deine Finanzdaten werden verschlüsselt auf deinem iPhone gespeichert, nicht auf unseren Servern. Keine Werbung, keine Werbe-Tracker, keine Provisionen: Jade verdient nichts daran, dir etwas zu vermitteln. Manche Funktionen senden Daten, zum Beispiel Ask Jade und der PDF-Import mit KI.

MIT PLUS
Plus gibt dir jeden Monat mehr Fragen an Ask Jade.

Jade gibt es auf Deutsch und Englisch.
```

**What's new 1.0 (estimate ~135):**
Die erste Version von Jade: die Zahl bis zum Gehalt, kostenlos prüfen mit deinen eigenen Kontoauszügen, Ask Jade als KI-Assistent.

## 1.3 en

**Name (25/30):** `Jade: Budget until Payday`

**Subtitle (24/30):** `Free, no bank connection`
- Alternate A (24): `Your number until payday`
- Alternate B (25): `Check it free, then decide`

**Promo text (148/170):**
Check it free, no bank connection: import your own statements and see what you can spend until your next payday. Includes Ask Jade, an AI assistant.

**Keywords (98/100):**
`expense tracker,spending,statement,import,subscriptions,debt,savings,receipts,AI,assistant,finance`

**Description (estimate ~1,700/4000):**

```
How much can you spend until your next payday? Jade shows you a number for it.

CHECK FIRST, THEN DECIDE
Import your own bank statements into the app. It is free and needs no bank connection. Compare the number with your real spending for one or two months. Then you decide if Jade is right for you.

HOW JADE WORKS IT OUT
Jade starts from your pay. It takes off what you have already spent and what is still due. What is left is your number until your next payday. Jade also shows it per day. The number is an estimate. It depends on what you enter.

WHAT YOU GET FREE
- Import a statement as CSV or Excel (PDF with AI)
- Add your spending yourself
- Photograph receipts
- Change categories any time
- See your subscriptions, debts, savings goals and plan

ASK JADE: YOUR AI ASSISTANT
Ask Jade is an AI assistant, not a person. You write to it in plain sentences. It can do things in the app for you. The free plan includes a set number of questions each month. Answers can contain mistakes. Ask Jade does not give financial advice.

YOUR DATA
Your financial data is stored encrypted on your iPhone, not on our servers. No ads, no ad trackers, no commissions: Jade earns no commission on other companies' products. Some features send data, for example Ask Jade and AI PDF import.

WITH PLUS
Plus gives you more Ask Jade questions each month.

Jade is available in German and English.
```

**What's new 1.0 (estimate ~125):**
The first version of Jade: the number until payday, free to check on your own statements, and Ask Jade, an AI assistant.

---

# 2. Google Play

Play has no keyword field; title, short description and repeated terms do that job. No "no tracking" and no "no ad trackers" in any Play text until Legal decides C11 / ML Kit. Full descriptions are the iOS ones with these changes only: "iPhone" -> "Handy" (de-AT) / "Smartphone" (de-DE) / "phone" (en), and the "keine Werbe-Tracker" / "no ad trackers" phrase removed. They are written out in full below.

## 2.1 de-AT

**Title (27/30):** `Jade: Budget bis zum Gehalt`

**Short description (67/80):**
`Wie viel bleibt bis zum Gehalt? Gratis prüfen, ohne Bankverbindung.`
- Alternate (55): `Deine Zahl bis zum Gehalt. Gratis, ohne Bankverbindung.`

**Full description (estimate ~1,750/4000):**

```
Wie viel kannst du bis zum nächsten Gehalt noch ausgeben? Jade zeigt dir dafür eine Zahl.

ERST PRÜFEN, DANN ENTSCHEIDEN
Lade deine eigenen Kontoauszüge in die App. Das ist gratis und braucht keine Bankverbindung. Vergleiche die Zahl ein bis zwei Monate lang mit deinen echten Ausgaben. Danach entscheidest du, ob Jade zu dir passt.

SO RECHNET JADE
Jade nimmt dein Gehalt oder deinen Lohn. Es zieht ab, was schon ausgegeben ist und was noch fest fällig ist. Was übrig bleibt, ist deine Zahl bis zum nächsten Gehalt. Jade zeigt sie dir auch pro Tag. Die Zahl ist eine Schätzung. Sie hängt davon ab, was du einträgst. Jade rechnet auch mit 13. und 14. Gehalt.

DAS KANNST DU GRATIS
- Kontoauszug als CSV oder Excel laden (PDF mit KI)
- Ausgaben selbst eintragen
- Kassabons fotografieren
- Kategorien jederzeit ändern
- Abos, Schulden, Sparziele und Plan ansehen

ASK JADE: DEIN KI-ASSISTENT
Ask Jade ist ein KI-Assistent, kein Mensch. Du schreibst ihm in normalen Sätzen. Er kann Dinge in der App für dich erledigen. Im Gratis-Plan gibt es jeden Monat eine bestimmte Anzahl Fragen. Antworten können Fehler enthalten. Ask Jade gibt keine Finanzberatung.

DEINE DATEN
Deine Finanzdaten werden verschlüsselt auf deinem Handy gespeichert, nicht auf unseren Servern. Keine Werbung, keine Provisionen: Jade verdient nichts daran, dir etwas zu vermitteln. Manche Funktionen senden Daten, zum Beispiel Ask Jade und der PDF-Import mit KI.

MIT PLUS
Plus gibt dir jeden Monat mehr Fragen an Ask Jade.

Jade gibt es auf Deutsch und Englisch.
```

**What's new 1.0:** same as 1.1.

## 2.2 de-DE

**Title (27/30):** `Jade: Budget bis zum Gehalt`

**Short description (70/80):**
`Wie viel bleibt bis zum Gehalt? Kostenlos prüfen, ohne Bankverbindung.`
- Alternate (58): `Deine Zahl bis zum Gehalt. Kostenlos, ohne Bankverbindung.`

**Full description (estimate ~1,700/4000):**

```
Wie viel kannst du bis zum nächsten Gehalt noch ausgeben? Jade zeigt dir dafür eine Zahl.

ERST PRÜFEN, DANN ENTSCHEIDEN
Lade deine eigenen Kontoauszüge in die App. Das ist kostenlos und braucht keine Bankverbindung. Vergleiche die Zahl ein bis zwei Monate lang mit deinen echten Ausgaben. Danach entscheidest du, ob Jade zu dir passt.

SO RECHNET JADE
Jade nimmt dein Gehalt. Es zieht ab, was schon ausgegeben ist und was noch fest fällig ist. Was übrig bleibt, ist deine Zahl bis zum nächsten Gehaltseingang. Jade zeigt sie dir auch pro Tag. Die Zahl ist eine Schätzung. Sie hängt davon ab, was du einträgst.

DAS KANNST DU KOSTENLOS
- Kontoauszug als CSV oder Excel laden (PDF mit KI)
- Ausgaben selbst eintragen
- Kassenbons fotografieren
- Kategorien jederzeit ändern
- Abos, Schulden, Sparziele und Plan ansehen

ASK JADE: DEIN KI-ASSISTENT
Ask Jade ist ein KI-Assistent, kein Mensch. Du schreibst ihm in normalen Sätzen. Er kann Dinge in der App für dich erledigen. Im kostenlosen Plan gibt es jeden Monat eine bestimmte Anzahl Fragen. Antworten können Fehler enthalten. Ask Jade gibt keine Finanzberatung.

DEINE DATEN
Deine Finanzdaten werden verschlüsselt auf deinem Smartphone gespeichert, nicht auf unseren Servern. Keine Werbung, keine Provisionen: Jade verdient nichts daran, dir etwas zu vermitteln. Manche Funktionen senden Daten, zum Beispiel Ask Jade und der PDF-Import mit KI.

MIT PLUS
Plus gibt dir jeden Monat mehr Fragen an Ask Jade.

Jade gibt es auf Deutsch und Englisch.
```

**What's new 1.0:** same as 1.2.

## 2.3 en

**Title (25/30):** `Jade: Budget until Payday`

**Short description (67/80):**
`What you can spend until payday. Check it free, no bank connection.`
- Alternate (51): `Your number until payday. Free, no bank connection.`

**Full description (estimate ~1,650/4000):**

```
How much can you spend until your next payday? Jade shows you a number for it.

CHECK FIRST, THEN DECIDE
Import your own bank statements into the app. It is free and needs no bank connection. Compare the number with your real spending for one or two months. Then you decide if Jade is right for you.

HOW JADE WORKS IT OUT
Jade starts from your pay. It takes off what you have already spent and what is still due. What is left is your number until your next payday. Jade also shows it per day. The number is an estimate. It depends on what you enter.

WHAT YOU GET FREE
- Import a statement as CSV or Excel (PDF with AI)
- Add your spending yourself
- Photograph receipts
- Change categories any time
- See your subscriptions, debts, savings goals and plan

ASK JADE: YOUR AI ASSISTANT
Ask Jade is an AI assistant, not a person. You write to it in plain sentences. It can do things in the app for you. The free plan includes a set number of questions each month. Answers can contain mistakes. Ask Jade does not give financial advice.

YOUR DATA
Your financial data is stored encrypted on your phone, not on our servers. No ads, no commissions: Jade earns no commission on other companies' products. Some features send data, for example Ask Jade and AI PDF import.

WITH PLUS
Plus gives you more Ask Jade questions each month.

Jade is available in German and English.
```

**What's new 1.0:** same as 1.3.

---

# 3. Screenshot captions (6 per locale)

Each caption names a screen the app has today (names from `company/reports/research/2026-11-22-screen-simplicity.md` section 2, built from the native code). **Every screen below: Design to confirm** (that it exists in the shipping build and launch scope, and is the right one to show; the copywriter saw no screenshot). No bank names and no amounts in captions. In the screenshots themselves, Design should use sample data (the app's "Try it with sample data" demo) with no bank names and no amount that reads as a saving or a gain. Caption limit used: 40 characters (my choice, not a store rule; hand counts).

| # | Screen (as named in the app) | Status | de-AT (chars) | de-DE (chars) | en (chars) |
|---|---|---|---|---|---|
| 1 | Overview, verdict hero (per-day number, days left) | **Design to confirm** | Was du pro Tag etwa ausgeben kannst (35) | Was du pro Tag etwa ausgeben kannst (35) | About what you can spend per day (32) |
| 2 | Statement import | **Design to confirm** | Eigene Kontoauszüge laden, gratis (33) | Eigene Kontoauszüge laden, kostenlos (36) | Load your own statements, free (30) |
| 3 | Receipt scan | **Design to confirm** | Kassabon fotografieren (22) | Kassenbon fotografieren (23) | Photograph a receipt (20) |
| 4 | Subscriptions | **Design to confirm** | Deine Abos auf einer Liste (26) | Deine Abos auf einer Liste (26) | Your subscriptions in one list (30) |
| 5 | Ask (chat) | **Design to confirm** | Frag Ask Jade, den KI-Assistenten (33) | Frag Ask Jade, den KI-Assistenten (33) | Ask Jade, the AI assistant (26) |
| 6 | Budget (Settings; the line income - fixed costs = budget) | **Design to confirm** | So wird deine Zahl berechnet (28) | So wird deine Zahl berechnet (28) | See how your number is worked out (33) |

Notes for Design:
- Caption 1 matches the per-day number the screen shows. Caption 6 shows the one clear formula in the app (the Budget page, report §2); it supports the lead ("see how the number is made").
- Order tells the story: number, your own statements, receipt, subscriptions, assistant, how it is worked out. Ask Jade is fifth on purpose; the lead is the check, not the assistant.
- Not used: Savings (its stage and goal lines are under rewrite, report items 2 and 4), Plan (week vs day unit still open, item 7), Recap, History charts, Portfolio, anything Max-held.
- Android: the Ask screen shows a one-time 135 MB download card before the first question (report §5). Do not use that state for screenshot 5.

---

# 4. CLAIMS REGISTER (v2)

Key. **v1 ID** = the row in `2026-11-13-store-listings.md`. **Changed** = the claim or its copy changed since v1. **Legal status** = verdict in `company/reports/legal/2026-11-13-gtm-claims-review.md` (APPROVE; APPROVE IF + condition; BLOCK). **NEW = needs Legal**: no v1 row, no verdict. Re-worded approved claims go back to Legal ("re-check"). "IF" conditions that are facts about the build go to Engineering's verification list; Legal has not cleared them. Source paths are under `/Users/karanmody/Documents/Finance/finly-cloud/`.

| ID | v1 ID | Claim | Where | Source | Changed since v1 | Legal status |
|---|---|---|---|---|---|---|
| R1 | C1 | Jade shows a number for what you can spend until your next payday | All listings, lead | `product/offering-2026-10.md` §1; `company/charter.md` | Yes: "one number" -> "a number"; lead rewritten | APPROVE (v1 wording). Re-check new wording. |
| R2 | C2 | Free, and no bank connection needed | All listings: lead, subtitle, promo | offering §3 (verdict, import, manual, receipts free; bank sync paid) | No | APPROVE |
| R3 | new | Check the number on your own statements for one or two months, then decide if you keep Jade | All listings: "Erst prüfen, dann entscheiden" / "Check first, then decide"; promo; What's new | `company/reports/research/2026-11-18-price-panel-v2.md` (synthetic hypothesis, not demand; the finding is not quoted). "One or two months" is my reading of "1-3 cycles": a suggestion, not a measured period. | NEW | **NEW = needs Legal.** Offer, not a promise of accuracy. "Danach entscheidest du, ob du Jade behalten willst" must not imply the free plan ends (C21). |
| R4 | C24 | The number is an estimate and depends on what you enter | All descriptions, "So rechnet Jade" | Legal's C24 softening ("voraussichtlich") | Yes: the "Der Jänner ist lang?" line is replaced by a plain statement | C24: APPROVE IF softened. Re-check. |
| R5 | new | Jade takes your pay, subtracts what is spent and what is still due, the rest is the number; it is also shown per day | All descriptions, "So rechnet Jade" / "How Jade works it out" | Per-day display: `VerdictHero.swift:44-73` (simplicity report §2). "Still due" is v1's EN wording from the offering. Verdict mechanics not read by me. | NEW | **NEW = needs Legal.** Also Engineering to verify: "still due" is what the verdict subtracts; per-day shown on both platforms. |
| R6 | C3 | Statement import as CSV or Excel; PDF with AI | All listings | offering §3 | Wording only | APPROVE IF PDF import live on iOS and Android |
| R7 | C4 | Add spending yourself; photograph receipts; change categories any time | All listings | offering §3 | Wording only | APPROVE IF receipt capture live on both (Android uses ML Kit OCR, see R14) |
| R8 | C5 | See subscriptions, debts, savings goals and plan | All listings | offering §3 | Yes: "im Blick / at a glance" -> "ansehen / see" | APPROVE IF parity confirmed |
| R9 | C6 | Ask Jade is an AI assistant, not a person | All listings: promo, Ask section | AI Act Art. 50(1); `company/reports/legal/2026-11-12-fin-regulation.md` C4 duty 1, guardrail 16 | No | APPROVE IF the in-app AI label ships first (G8). The listing does not replace it. |
| R10 | C7 | Ask Jade can do things in the app for you | All listings | offering §1; `CLAUDE.md` (`runAIActions()`) | Wording only | APPROVE IF actions are undoable or confirmed in-app (D-security-11) |
| R11 | C8 | The free plan includes a set number of Ask Jade questions each month; Plus gives more | All listings | offering §3; `supabase/functions/_shared/entitlements.ts` (not re-read). No number in the copy. | Yes: "Kontingent / allowance" -> "bestimmte Anzahl Fragen / set number of questions"; "Abo" -> "Plus" | C8: APPROVE IF it matches `entitlements.ts` at submission. Plus naming: re-check. |
| R12 | C9 | Financial data is stored encrypted on your iPhone (Handy / Smartphone / phone on Android), not on our servers | Data section, all listings | offering §1, §4; `CLAUDE.md`; Legal's rewrite | No (Legal's wording kept) | APPROVE IF (rewrite applied); Engineering confirms. "By default" stays out. |
| R13 | C10 | No ads | Data section, all listings | offering §4 | No | APPROVE IF no ad SDK in either build |
| R14 | C11 | No ad trackers (iOS only; omitted on Android) | Data section, iOS listings only | offering §4; Legal C11; MEMORY `android-mlkit-telemetry-accepted` | No | iOS APPROVE IF the App Privacy label says "Data Not Used to Track You". Android omission APPROVED; ML Kit goes in the Play Data safety form. |
| R15 | C12 + C25 | No commissions; Jade earns no commission on other companies' products (DE: "verdient nichts daran, dir etwas zu vermitteln") | Data section, all listings | offering §1; fin-regulation B5 item 10 | No (Legal's EN gloss kept) | C12 APPROVE; C25 APPROVE. The old EN gloss was BLOCKED and is not used. |
| R16 | C13 | Some features send data, for example Ask Jade and AI PDF import | Data section, all listings | offering §1, §4 | Wording only ("müssen Daten senden" -> "senden Daten") | APPROVE. The in-app page that would list every path (C14) is not pointed to. |
| R17 | C16 | Jade works with 13th and 14th salary; "Gehalt oder Lohn" (de-AT only) | de-AT iOS and Play | offering §2 ("payday and 14 salaries handled") | No | APPROVE IF handled on both platforms (verdict pass); else delete |
| R18 | C17 | Available in German and English | All listings | Not stated in the files I read. Android lacks 48 German strings (simplicity report §5). | No | APPROVE IF DE + EN present in both builds. **Not yet true on Android for German.** |
| R19 | C18 | Answers can contain mistakes | All listings | General statement about AI | No | APPROVE |
| R20 | C19 | Ask Jade does not give financial advice | All listings | fin-regulation B4 | No | APPROVE IF Max/investing features are out of the launched build and holdings answers follow the guardrails |
| R21 | C20 | A paid plan called Plus exists; price [PRICE]; Plus gives more Ask Jade questions | "Mit Plus" / "With Plus" | offering §3; D-gtm-1 (Free + Plus). Price placeholder only. | Yes: tier named Plus; bank-connection part not mentioned | C20: APPROVE IF price shown per store rules and paid-tier terms exist first (L5). Tier name: re-check. |
| R22 | C21 | Free (gratis in AT, kostenlos in DE) | Subtitles, promo, headings, captions | offering §3 (Free is a real EUR 0 plan) | Wording; subtitles changed | APPROVE (do not imply the free plan ends) |
| R23 | C22 | Same app on iPhone and Android | Parallel listings | charter non-negotiable 3; `docs/plans/PARITY_web_to_native.md` | No | APPROVE IF PO parity sign-off |
| R24 | C23 | App name "Jade" | Names, descriptions | `CLAUDE.md` (The name) | No | APPROVE IF trademark clearance (L11) done first |
| R25 | new | Screenshot 1 shows the per-day number you can spend (Overview) | Caption 1, all locales | simplicity report §2; `VerdictHero.swift:44-73` | NEW | **NEW = needs Legal.** Design to confirm the screen. |
| R26 | new | Screenshot 2: you can load your own statements for free (Statement import) | Caption 2 | offering §3; `StatementImportSheet.swift` | NEW | **NEW = needs Legal.** Design to confirm. "Free" refers to the plan (R22). |
| R27 | new | Screenshot 3: you can photograph a receipt (Receipt scan) | Caption 3 | offering §3; `ReceiptScanSheet.swift` | NEW | **NEW = needs Legal.** Design to confirm. |
| R28 | new | Screenshot 4: your subscriptions in one list (Subscriptions) | Caption 4 | offering §3; `SubscriptionsUI.swift` | NEW | **NEW = needs Legal.** Design to confirm. |
| R29 | new | Screenshot 5: you can ask Ask Jade, the AI assistant (Ask) | Caption 5 | offering §1; AI disclosure carried by "KI-Assistent / AI assistant" (R9) | NEW | **NEW = needs Legal.** Design to confirm. Same in-app label gate as R9. |
| R30 | new | Screenshot 6: the page shows how your number is worked out (Budget) | Caption 6 | `SettingsPagesUI.swift:86-130` (the line "income - fixed - invest = cycle budget") | NEW | **NEW = needs Legal.** Design to confirm the page shows this in plain words in the launch build. |

Dropped from v1 and still **out**: C14 (pointer to a "Where your data goes" page; Legal BLOCK until the page ships on both platforms and lists every path), C15 (any bank-connection line; Legal BLOCK until L2 and Apple 3.2.1(viii) / Play financial-services declaration are answered). Also dropped: the wordplay line of C24.

## Not claimed, on purpose
- No bank names, no "works with your bank", no count of banks or countries, no mention of a bank connection except "no bank connection needed".
- No accuracy claim, no savings amounts, no return, no "pays for itself", no ranking, ratings or review counts.
- No Max, Discover, Pulse, Jade's read, portfolio, prices, charts or alerts; no investing words.
- No claim about encryption standards, certification, GDPR compliance or server location.
- No panel finding as demand; the panel appears only in the source column.
- No competitor names.

## Open for Founder and Legal (not copy)
1. Plus price and exact Ask Jade allowances (Founder); the copy states no number.
2. "One or two months" (R3): confirm that is the period you want to invite. The panel said 1-3 cycles.
3. Whether the Android listings wait for the 48 German strings (R18).
4. Screenshots: Design confirms all six screens (section 3). App Privacy label and Data safety form are separate pieces, not drafted here.
5. Run the count script (see Read me first) before Legal sees the file.

## Revision 2026-11-27 (Legal review 2026-11-27, reports/legal/2026-11-27-gtm-listings-v2-and-cohort-review.md)
Applied: R1 EN "one number" -> "a number"; R3 "hochladen/upload" -> "in die App laden / import into the app", "behalten/keep Jade" -> "ob Jade zu dir passt / if Jade is right for you"; R21 [PRICE] dropped from descriptions (store shows the price), line now "Plus gives you more Ask Jade questions each month"; R25 caption 1 -> "Was du pro Tag etwa ausgeben kannst" / "About what you can spend per day". Open (Engineering): R5/R30 ONE formula (listing says pay - spent - still due; Budget page shows income - fixed - invest; screenshot must show no "invest" line); R26 is PDF parse free or counted against the AI allowance. R29: if Ask Jade ships locked, drop caption 5 and every Ask Jade section. Karan: "one or two months" period.
