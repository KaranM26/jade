# Jade store listings, iOS + Google Play, de-AT / de-DE / en

**DRAFT - NOT LEGAL CLEARED.** Route: GTM draft -> **Legal review of every line and the Claims Register** -> Founder (Karan). Nothing here is submitted, posted or sent. Store submission is on the charter approval list and needs Karan.

Date: 2026-11-13. Author: copywriter (Sonnet 5.5).

## Read me first

- **Charter check:** read first, no conflict with the brief. One note: the offering's one-liner says "your data stays on your iPhone". The brief and the offering's own warning both say not to write "nothing leaves your phone", so this draft uses "stays on your phone **by default**" and marks it **needs Legal** (C9).
- **Price:** undecided everywhere. `[PRICE]` stands in; no number appears. Apple and Google require the subscription price to be shown in-app and in the store product, which is outside this file.
- **Panel:** the lead (payday verdict, try it free without connecting a bank) follows the recurring flip in `company/reports/research/2026-11-11-price-panel.md`. That panel is synthetic, 0 of 20 would buy, and the result is a hypothesis only. No panel finding appears in the copy.
- **Left out on purpose:** Discover, Pulse, Jade's read, Portfolio, live prices, price alerts and every investing word (advice risk, `2026-11-12-fin-regulation.md` section B). No competitor names. No Austrian or German bank names or coverage claims.
- **Character limits** (App Store: name 30, subtitle 30, keywords 100, promo text 170, description 4000. Google Play: title 30, short description 80, full description 4000). Counts were done by hand, not by script. **Re-count in App Store Connect and the Play Console before pasting.**
- **Play has no keyword field.** The Play "keyword" job is done by title, short description and the repeated terms in the full description.
- **Launch gates that affect the copy (not copy changes):**
  - Ask Jade must not go public before the in-app "Jade is an AI assistant" label and the `ai_generated` flag ship (fin-regulation guardrails 16, 17, 19). There is no 2 Dec 2026 grace for a system placed after 2 Aug 2026.
  - Apple 3.2.1(viii) and the Google Play financial-services declaration still need Legal's answer on the bank-sync model (fin-regulation A4, A7 item 5). If Legal says bank sync cannot be named at launch, delete the bank lines marked C15; the rest stands.
  - Android: ML Kit OCR telemetry was accepted on 2026-11-02 (MEMORY.md index entry `android-mlkit-telemetry-accepted`). That sits badly next to "no tracking". The Android copy therefore says "no ads, no commissions" and leaves "no tracking" out until Legal decides (C11).
- **Austrian vs German.** What differs: Gehalt, Lohn and 13./14. Gehalt; "Jänner" against "Januar"; "gratis" against "kostenlos"; "Handy" against "Smartphone"; "Kassabon" against "Kassenbon"; "heuer" in one line. Nothing differing is a factual claim. The 13./14. Gehalt handling is itself a claim (C15) and needs verification. The offering's open decision 3 is whether AT is a separate localisation. This file drafts it as separate.
- In-app strings use the `{app}` token; store copy is outside the app and writes the product name **Jade** literally (the product name per `CLAUDE.md`, renamed 2026-07-30).

---

# 1. iOS App Store

## 1.1 de-AT (Österreich)

**Name (27):** `Jade: Budget bis zum Gehalt`

**Subtitle (25):** `Was bis zum Gehalt bleibt`
- Alternate A (27): `Gratis, ohne Bankverbindung`
- Alternate B (25): `Dein Limit bis zum Gehalt`

**Promo text (under 170):**
Gratis ausprobieren, ganz ohne Bankverbindung: Jade zeigt dir, wie viel du bis zum nächsten Gehalt noch ausgeben kannst. Mit Ask Jade, einem KI-Assistenten.

**Keywords (90):**
`Haushaltsbuch,Ausgaben,Kontoauszug,Abos,Schulden,Sparziel,Finanzen,Beleg,KI,Assistent,Lohn`

**Description:**

```
Wie viel kannst du bis zum nächsten Gehalt noch ausgeben? Jade gibt dir eine Zahl, und die bekommst du, ohne ein Bankkonto zu verbinden.

DIE ZAHL BIS ZUM GEHALT
Jade rechnet von Gehalt zu Gehalt: was schon weg ist, was noch kommt und was für die Tage bis zum nächsten Zahlungseingang bleibt. Das geht mit Gehalt oder Lohn, auch mit 13. und 14. Gehalt. Der Jänner ist lang? Jade zeigt dir, was voraussichtlich bis dahin übrig ist.

GRATIS STARTEN, OHNE BANKVERBINDUNG
- Kontoauszug als CSV oder Excel importieren (PDF per KI)
- Ausgaben selbst eintragen, Kassabons fotografieren
- Kategorien, die du jederzeit korrigieren kannst
- Plan, Abos, Sparziele und Schulden im Blick

ASK JADE: DEIN KI-ASSISTENT
Ask Jade ist ein KI-Assistent, kein Mensch. Du fragst in normalen Sätzen, und er kann Dinge in der App für dich erledigen. Im Gratis-Plan gibt es ein monatliches Kontingent. Antworten können Fehler enthalten. Ask Jade gibt keine Finanzberatung.

DEINE DATEN
Deine Finanzdaten werden verschlüsselt auf deinem iPhone gespeichert, nicht auf unseren Servern. Keine Werbung, keine Werbe-Tracker, keine Provisionen: Jade verdient nichts daran, dir etwas zu vermitteln. Manche Funktionen müssen Daten senden, etwa Ask Jade, der PDF-Import per KI.

MEHR MIT DEM ABO
Größere Ask-Jade-Kontingente gibt es im Abo: [PRICE].

Jade gibt es auf Deutsch und Englisch.
```

**What's new (1.0):**
Die erste Version von Jade: die Zahl bis zum Gehalt, Import ohne Bankverbindung, Ask Jade als KI-Assistent.

## 1.2 de-DE (Deutschland)

**Name (27):** `Jade: Budget bis zum Gehalt`

**Subtitle (27):** `Wie viel du ausgeben kannst`
- Alternate A (29): `Kostenlos ohne Bankverbindung`
- Alternate B (25): `Dein Limit bis zum Gehalt`

**Promo text (under 170):**
Kostenlos ausprobieren, ganz ohne Bankverbindung: Jade zeigt dir, wie viel du bis zum nächsten Gehalt noch ausgeben kannst. Mit Ask Jade, einem KI-Assistenten.

**Keywords (95):**
`Haushaltsbuch,Ausgaben,Kontoauszug,Abos,Schulden,Sparziel,Finanzen,Beleg,KI,Assistent,Fixkosten`

**Description:**

```
Wie viel kannst du bis zum nächsten Gehalt noch ausgeben? Jade gibt dir eine Zahl, und die bekommst du, ohne ein Bankkonto zu verbinden.

DIE ZAHL BIS ZUM GEHALT
Jade rechnet von Gehalt zu Gehalt: was schon weg ist, was noch kommt und was für die Tage bis zum nächsten Gehaltseingang bleibt. Der Januar ist lang? Jade zeigt dir, was voraussichtlich bis dahin übrig ist.

KOSTENLOS STARTEN, OHNE BANKVERBINDUNG
- Kontoauszug als CSV oder Excel importieren (PDF per KI)
- Ausgaben selbst eintragen, Kassenbons fotografieren
- Kategorien, die du jederzeit korrigieren kannst
- Plan, Abos, Sparziele und Schulden im Blick

ASK JADE: DEIN KI-ASSISTENT
Ask Jade ist ein KI-Assistent, kein Mensch. Du fragst in normalen Sätzen, und er kann Dinge in der App für dich erledigen. Im kostenlosen Plan gibt es ein monatliches Kontingent. Antworten können Fehler enthalten. Ask Jade gibt keine Finanzberatung.

DEINE DATEN
Deine Finanzdaten werden verschlüsselt auf deinem iPhone gespeichert, nicht auf unseren Servern. Keine Werbung, keine Werbe-Tracker, keine Provisionen: Jade verdient nichts daran, dir etwas zu vermitteln. Manche Funktionen müssen Daten senden, etwa Ask Jade, der PDF-Import per KI.

MEHR MIT DEM ABO
Größere Ask-Jade-Kontingente gibt es im Abo: [PRICE].

Jade gibt es auf Deutsch und Englisch.
```

**What's new (1.0):**
Die erste Version von Jade: die Zahl bis zum Gehalt, Import ohne Bankverbindung, Ask Jade als KI-Assistent.

## 1.3 en

**Name (25):** `Jade: Budget until Payday`

**Subtitle (30):** `What you can spend till payday`
- Alternate A (28): `Payday verdict. Try it free.`
- Alternate B (28): `Know your number till payday`

**Promo text (under 170):**
Try it free, no bank connection needed: Jade shows what you can spend until your next payday. Includes Ask Jade, an AI assistant.

**Keywords (98):**
`expense tracker,spending,statement,import,subscriptions,debt,savings,receipts,AI,assistant,finance`

**Description:**

```
What can you spend until your next payday? Jade gives you one number, and you get it without connecting a bank account.

THE NUMBER UNTIL PAYDAY
Jade works payday to payday: what has gone, what is still due and what is left for the days until your next salary arrives.

TRY IT FREE, NO BANK CONNECTION
- Import a statement as CSV or Excel (PDF via AI)
- Add spending yourself, photograph receipts
- Categories you can correct any time
- Plan, subscriptions, savings and debts at a glance

ASK JADE: YOUR AI ASSISTANT
Ask Jade is an AI assistant, not a person. Ask in plain sentences and it can do things in the app for you. The free plan includes a monthly allowance. Answers can contain mistakes. Ask Jade does not give financial advice.

YOUR DATA
Your financial data is stored encrypted on your iPhone, not on our servers. No ads, no ad trackers, no commissions: Jade earns no commission on other companies' products. Some features have to send data, such as Ask Jade, AI PDF import.

MORE WITH A SUBSCRIPTION
Larger Ask Jade allowances come with a subscription: [PRICE].

Jade is available in German and English.
```

**What's new (1.0):**
The first version of Jade: the number until payday, import without a bank connection, and Ask Jade, an AI assistant.

---

# 2. Google Play

Play: no keyword field. Title 30, short description 80. Descriptions avoid "no tracking" until Legal rules on the ML Kit telemetry (C11).

## 2.1 de-AT

**Title (27):** `Jade: Budget bis zum Gehalt`

**Short description (67):**
`Wie viel bleibt bis zum Gehalt? Gratis testen, ohne Bankverbindung.`
- Alternate A (56): `Dein Limit bis zum Gehalt – gratis, ohne Bankverbindung.`
- Alternate B (58): `Ausgeben bis zum Gehalt: mit Ask Jade, dem KI-Assistenten.`

**Full description:**

```
Wie viel kannst du bis zum nächsten Gehalt noch ausgeben? Jade gibt dir eine Zahl, und die bekommst du, ohne ein Bankkonto zu verbinden.

DIE ZAHL BIS ZUM GEHALT
Jade rechnet von Gehalt zu Gehalt: was schon weg ist, was noch kommt und was für die Tage bis zum nächsten Zahlungseingang bleibt. Das geht mit Gehalt oder Lohn, auch mit 13. und 14. Gehalt. Der Jänner ist lang? Jade zeigt dir, was voraussichtlich bis dahin übrig ist.

GRATIS STARTEN, OHNE BANKVERBINDUNG
- Kontoauszug als CSV oder Excel importieren (PDF per KI)
- Ausgaben selbst eintragen, Kassabons fotografieren
- Kategorien, die du jederzeit korrigieren kannst
- Plan, Abos, Sparziele und Schulden im Blick

ASK JADE: DEIN KI-ASSISTENT
Ask Jade ist ein KI-Assistent, kein Mensch. Du fragst in normalen Sätzen, und er kann Dinge in der App für dich erledigen. Im Gratis-Plan gibt es ein monatliches Kontingent. Antworten können Fehler enthalten. Ask Jade gibt keine Finanzberatung.

DEINE DATEN
Deine Finanzdaten werden verschlüsselt auf deinem Handy gespeichert, nicht auf unseren Servern. Keine Werbung, keine Provisionen: Jade verdient nichts daran, dir etwas zu vermitteln. Manche Funktionen müssen Daten senden, etwa Ask Jade, der PDF-Import per KI.

MEHR MIT DEM ABO
Größere Ask-Jade-Kontingente gibt es im Abo: [PRICE].

Jade gibt es auf Deutsch und Englisch.
```

**What's new (1.0):**
Die erste Version von Jade: die Zahl bis zum Gehalt, Import ohne Bankverbindung, Ask Jade als KI-Assistent.

## 2.2 de-DE

**Title (27):** `Jade: Budget bis zum Gehalt`

**Short description (63):**
`Wie viel bis zum Gehalt? Kostenlos testen, ohne Bankverbindung.`
- Alternate A (56): `Dein Limit bis zum Gehalt – gratis, ohne Bankverbindung.`
- Alternate B (58): `Ausgeben bis zum Gehalt: mit Ask Jade, dem KI-Assistenten.`

**Full description:**

```
Wie viel kannst du bis zum nächsten Gehalt noch ausgeben? Jade gibt dir eine Zahl, und die bekommst du, ohne ein Bankkonto zu verbinden.

DIE ZAHL BIS ZUM GEHALT
Jade rechnet von Gehalt zu Gehalt: was schon weg ist, was noch kommt und was für die Tage bis zum nächsten Gehaltseingang bleibt. Der Januar ist lang? Jade zeigt dir, was voraussichtlich bis dahin übrig ist.

KOSTENLOS STARTEN, OHNE BANKVERBINDUNG
- Kontoauszug als CSV oder Excel importieren (PDF per KI)
- Ausgaben selbst eintragen, Kassenbons fotografieren
- Kategorien, die du jederzeit korrigieren kannst
- Plan, Abos, Sparziele und Schulden im Blick

ASK JADE: DEIN KI-ASSISTENT
Ask Jade ist ein KI-Assistent, kein Mensch. Du fragst in normalen Sätzen, und er kann Dinge in der App für dich erledigen. Im kostenlosen Plan gibt es ein monatliches Kontingent. Antworten können Fehler enthalten. Ask Jade gibt keine Finanzberatung.

DEINE DATEN
Deine Finanzdaten werden verschlüsselt auf deinem Smartphone gespeichert, nicht auf unseren Servern. Keine Werbung, keine Provisionen: Jade verdient nichts daran, dir etwas zu vermitteln. Manche Funktionen müssen Daten senden, etwa Ask Jade, der PDF-Import per KI.

MEHR MIT DEM ABO
Größere Ask-Jade-Kontingente gibt es im Abo: [PRICE].

Jade gibt es auf Deutsch und Englisch.
```

**What's new (1.0):**
Die erste Version von Jade: die Zahl bis zum Gehalt, Import ohne Bankverbindung, Ask Jade als KI-Assistent.

## 2.3 en

**Title (25):** `Jade: Budget until Payday`

**Short description (72):**
`What you can spend until payday. Try it free, no bank connection needed.`
- Alternate A (50): `Your limit until payday. Free, no bank link needed.`
- Alternate B (55): `Spend until payday with Ask Jade, an AI assistant.`

**Full description:**

```
What can you spend until your next payday? Jade gives you one number, and you get it without connecting a bank account.

THE NUMBER UNTIL PAYDAY
Jade works payday to payday: what has gone, what is still due and what is left for the days until your next salary arrives.

TRY IT FREE, NO BANK CONNECTION
- Import a statement as CSV or Excel (PDF via AI)
- Add spending yourself, photograph receipts
- Categories you can correct any time
- Plan, subscriptions, savings and debts at a glance

ASK JADE: YOUR AI ASSISTANT
Ask Jade is an AI assistant, not a person. Ask in plain sentences and it can do things in the app for you. The free plan includes a monthly allowance. Answers can contain mistakes. Ask Jade does not give financial advice.

YOUR DATA
Your financial data is stored encrypted on your phone, not on our servers. No ads, no commissions: Jade earns no commission on other companies' products. Some features have to send data, such as Ask Jade, AI PDF import.

MORE WITH A SUBSCRIPTION
Larger Ask Jade allowances come with a subscription: [PRICE].

Jade is available in German and English.
```

**What's new (1.0):**
The first version of Jade: the number until payday, import without a bank connection, and Ask Jade, an AI assistant.

---

# 3. CLAIMS REGISTER

Status key: **supported** = a file in the repo or a report states it. **needs Legal** = a public claim Legal must clear (charter). **needs verification** = a fact Engineering or Founder must confirm against the build. File paths are under `/Users/karanmody/Documents/Finance/finly-cloud/`.

| ID | Claim in the copy | Where it appears | Source | Status |
|---|---|---|---|---|
| C1 | Jade gives one number: what you can spend until the next payday | All listings, lead line | `product/offering-2026-10.md` §1 (one line, "payday-to-payday cycle, one verdict number"); `company/charter.md` (product job) | supported |
| C2 | The number is available without connecting a bank account | All listings, lead line and heading | `offering` §3 (verdict free; statement import free; manual and receipts free; bank sync paid); price panel, "recurring flips" (hypothesis only, not evidence) | supported (that the free tier works without a bank link). The panel is why it leads, not the proof. |
| C3 | Statement import as CSV or Excel; PDF via AI | All listings | `offering` §3 ("CSV/XLSX + switcher presets; PDF via AI") | supported. Needs verification that PDF import is live on both platforms (charter non-negotiable 3, parity). |
| C4 | Photograph receipts; add spending yourself; categories you can correct | All listings | `offering` §3 ("Receipts, manual, categorisation, corrections") | supported. Needs verification that receipt capture works on both platforms; Android uses ML Kit OCR (see C11). |
| C5 | Plan, subscriptions, savings and debts | All listings | `offering` §3 ("Plan, Subscriptions, Savings, Debts, Smart Shop") | supported. Needs verification of parity on both platforms. |
| C6 | Ask Jade is an AI assistant, not a person | All listings | AI Act Art. 50(1); `company/reports/legal/2026-11-12-fin-regulation.md` C4 duty 1, guardrail 16 | supported as a disclosure. **Needs verification** that the in-app label and first-run notice exist before launch (guardrail 16). The listing disclosure does not replace them. |
| C7 | Ask Jade can do things in the app for you | All listings | `offering` §1 ("An assistant that does things"); `CLAUDE.md` (AI actions via `runAIActions()`) | needs verification: exact action list and whether the user confirms an action. Copy is deliberately generic. |
| C8 | The free plan includes a monthly Ask Jade allowance; larger allowances come with a subscription | All listings | `offering` §3 (Free 5/month, Plus and Max 300/month; limits are what `supabase/functions/_shared/entitlements.ts` enforces). I did not read `entitlements.ts`. | needs verification against `entitlements.ts` at submission. No number appears in the copy. |
| C9 | "Your data stays on your phone by default" (iPhone on iOS, Handy/Smartphone/phone elsewhere) | Data section, all listings | `offering` §1 (one line) and §4; `CLAUDE.md` (local-first). §1 warns off "nothing leaves your phone". | **needs Legal.** The "by default" qualifier is the brief's wording. Check against the data-flow list. fin-regulation B2 item 3 flags that `analyze-portfolio` sends quantities and buy prices; the feature is not in the copy, but the claim must be true of what ships. |
| C10 | No ads | Data section, all listings | `offering` §4 ("Store copy says no ads, no tracking, no commissions") | needs Legal. Needs verification that the build has no ad SDK. |
| C11 | No tracking (iOS copy only, in de-AT, de-DE and en) | iOS listings only | `offering` §4; `CLAUDE.md` ("no analytics or telemetry"). Conflict: MEMORY.md index entry `android-mlkit-telemetry-accepted` (2026-11-02), ML Kit OCR telemetry accepted on Android and the privacy policy must disclose it. Founder store check shows a competitor declaring tracking on its label (`company/reports/research/2026-11-04-founder-store-check.md`); not used in copy. | **needs Legal.** Left out of **all Android copy** until Legal decides. For iOS, Legal must also match it to the App Privacy label ("confirm the exact categories against the edge functions before submission", `offering` §4). |
| C12 | No commissions; "Jade earns no commission on other companies' products" | Data section, all listings | `offering` §1 ("No commissions, nothing sold to you"); fin-regulation B5 item 10 (a future affiliate or broker link would break this) | needs Legal. The sentence is a plain-language gloss of "no commissions"; Legal may prefer the bare phrase. |
| C13 | Some features send data (Ask Jade, AI PDF import, the optional bank connection) | Data section, all listings | `offering` §1 and §4 (lists redacted AI calls, merchant dictionary, bank sync as paths that leave the device) | supported. The merchant dictionary is not named in the copy; Legal to say whether the list must be exhaustive in store copy. |
| C14 | A "Where your data goes" page in Settings lists each path and what it carries | Data section, all listings | `offering` §4 (a **plan**: "page in Settings and linked from onboarding") | **needs verification**: the page may not exist yet. Delete the sentence if it is not shipped, or the heading text must match the in-app title exactly. |
| C15 | An optional bank connection exists and is part of the subscription (no bank is named) | MEHR MIT DEM ABO / MORE WITH A SUBSCRIPTION | `offering` §3 (bank sync paid: Plus up to 3 banks, Max up to 5); `charter` non-negotiable 4 | **needs Legal.** The PSD2 AIS status of the model is unresolved (fin-regulation A4, A7 items 2 to 5); Apple 3.2.1(viii) and the Play financial-services declaration may block the line. No Austrian or German bank coverage is claimed: that is unverified. |
| C16 | Works with Gehalt or Lohn, also 13. and 14. Gehalt (de-AT only) | de-AT iOS and Play | `offering` §2 ("payday and 14 salaries handled (see the verdict pass)") | **needs verification**: the verdict pass is the evidence; I did not read it. If not true on both platforms, delete the sentence. |
| C17 | Jade is available in German and English | All listings | Not found in the files I read. fin-regulation C4 duty 1 asks for DE/EN copy but does not say the app ships in both. | **needs verification** with the app's localisation files on both platforms. |
| C18 | Answers can contain mistakes | All listings | General statement about AI; no repo source | needs Legal (optional line; Legal may prefer different wording). |
| C19 | Ask Jade does not give financial advice | All listings | fin-regulation B4: disclaimers do not by themselves carry the advice boundary | **needs Legal.** Included as a disclosure only. The copy has no investing words. Legal may want it out if it invites the question. |
| C20 | A subscription exists; price is [PRICE] | MEHR MIT DEM ABO / MORE WITH A SUBSCRIPTION | `offering` §3 (tiers exist, prices are "[you set]"); decision 1 open | needs verification: price and tier names undecided (Founder). Placeholder stays until Karan decides. |
| C21 | Free / kostenlos / gratis | Subtitles, promo, headings | `offering` §3 (Free tier €0) | supported. The free tier is limited (C3, C8); "free" refers to the plan, not unlimited use. |
| C22 | Same app on iPhone and Android | Parallel listings | `charter` non-negotiable 3; `docs/plans/PARITY_web_to_native.md` | needs verification: parity check before submission (the PO sign-off the charter requires). |
| C23 | App name "Jade" written literally | Names and descriptions | `CLAUDE.md` ("The name", renamed 2026-07-30; the token rule applies to in-app strings) | supported. Name availability and trademark in each store are unchecked (Legal). |
| C24 | "Der Jänner / Januar ist lang?" and "Jade sagt dir, wie viel du bis dahin hast" | de-AT / de-DE | Wordplay on C1; no outside fact | supported (follows from C1). Legal may read it as a promise; if so, cut the sentence. |
| C25 | "Jade verdient nichts daran, dir etwas zu vermitteln" | de-AT / de-DE | Gloss of C12 | needs Legal (same as C12). |

## Not claimed, on purpose
- No bank names, no "works with your bank", no count of banks or countries (unverified; fin-regulation A2 register not read).
- No savings amounts, no "save X", no return, no "pays for itself", no ranking, no ratings or review counts, no "no.1".
- No Discover, Pulse, Jade's read, Portfolio, prices, alerts.
- No claim about encryption, security certification, GDPR compliance or where servers sit (not in the files I read).
- No panel finding stated as user demand.

## Open for Founder and Legal (not copy)
1. Is Austrian German a separate localisation (offering decision 3)? Drafted as separate; de-DE could serve both with the Austrian words changed.
2. Which "no tracking" wording is safe on iOS and Android (C11).
3. Whether the bank-sync lines go in at launch (C15).
4. Price and tier names (C20).
5. Screenshots and App Privacy label are separate pieces, not drafted here.


## Revision 2026-11-13 (after Legal review, reports/legal/2026-11-13-gtm-claims-review.md)
Applied: C12 EN gloss -> "earns no commission on other companies' products"; C9 -> "financial data is stored encrypted on your device, not on our servers" (EN + DE); C11 iOS -> "no ad trackers" (still needs App Privacy label to say not used to track; Android omits; Play Data safety form must disclose ML Kit); C24 -> "was voraussichtlich ... übrig ist"; C14 sentence (the "Where your data goes" pointer) REMOVED until the page ships on both platforms and lists every path; C15 bank-connection mentions REMOVED from all listings until L2 and Apple 3.2.1(viii) answered. Not applied: C23 name clearance (L11 trademark) is a gate, not a copy change. Character counts changed: recount subtitles/keywords/descriptions in the consoles. Added gates (from Legal, to launch plan): L11 trademark; DSA trader declaration + Impressum before submission; Play Data safety form beside the App Privacy label; G4: if the cohort build has a login, Apple 5.1.1(v) account deletion applies at external TestFlight too.

## Scope confirmed 2026-11-15
D-gtm-1/2 approved by Karan: Free + Plus only; separate de-AT localisation. Copy already matches (no Max/Discover/Pulse; de-AT separate). Prices stay [PRICE].
