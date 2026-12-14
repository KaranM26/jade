# GTM store listings v2 + Vienna cohort kit: Legal review

2026-11-27 · General Counsel (lead, no staff) · **Issue-spotting, not legal advice.**
Reviewed: `reports/gtm/2026-11-27-store-listings-v2.md` (all six listings, captions, register),
`reports/gtm/2026-11-27-vienna-cohort-kit.md`. Legal reviewed the text only, not the character
counts (the count script has not been run; that stays GTM's open item 5).

## 1. Verdicts on the new and reworded claims

| Claim | Verdict | Why / exact fix |
|---|---|---|
| **R1** lead "a number" | **APPROVE IF** EN matches | The register says "one number" became "a number", but the EN iOS description line 1 still says "Jade shows you **one** number for it." Change it to "a number". The DE "eine Zahl" is fine. |
| **R3** check first, then decide | **APPROVE IF** 2 fixes | (a) "**Lade … hoch / upload**" implies the file goes to a server. That sits badly with "stored on your iPhone, not on our servers", and CSV/XLSX import is local. Use "**Lade deine eigenen Kontoauszüge in die App**" / "**Import your own bank statements**" in the description AND the promo text, in all six listings. (b) "Danach entscheidest du, ob du Jade behalten willst" / "Then you decide if you want to keep Jade" reads like a trial that ends, but the free plan does not end (C21). Use "**Danach entscheidest du, ob Jade zu dir passt.**" / "**Then decide if Jade is right for you.**" "One or two months" is an invitation, not a promise, so it is fine as written. Karan picks the period (GTM open item 2). |
| **R4** estimate, depends on input | **APPROVE** | The plain statement carries the C24 softening. |
| **R5** how the number is worked out, per day | **APPROVE IF** Engineering confirms | The listing must state the formula the app actually uses. R5 says pay − spent − still due. The Budget page in R30 says income − fixed − invest. If those are two different formulas, the listing describes two different calculations, which is misleading. Engineering confirms one formula, and R5 and caption 6 both match it. Per-day must be on both platforms. "Jade rechnet auch mit 13. und 14. Gehalt" (AT only) needs the same Engineering check. |
| **R11** set number of questions, Plus gives more | **APPROVE IF** | It must match `entitlements.ts` at submission, as for C8. The free plan's number must also be visible in the app before the user hits the limit. |
| **R21** "Plus" named + [PRICE] | **APPROVE IF** | (a) The paid-tier terms (L5) exist first. (b) **Drop [PRICE] from the description**: the stores show the in-app price per country, and a typed price goes stale or is wrong in DE vs AT. If you keep it, give the full price including VAT and the billing period. (c) "Plus gibt dir mehr Fragen an Ask Jade pro Monat: [PRICE]" can be read as price per question. Without the price it becomes "**Mit Plus bekommst du jeden Monat mehr Fragen an Ask Jade.**" / "**Plus gives you more Ask Jade questions each month.**" The name "Plus" is generic and needs no separate clearance (L11 covers "Jade"). |
| **R25** caption 1 "what you can spend per day" | **APPROVE IF** softened | A caption stands on its own in search results without the description's "estimate". Use "**Was du pro Tag etwa ausgeben kannst**" (35) / "**About what you can spend per day**" (32). Hand count, and the script should confirm it. |
| **R26** caption 2 statements, free | **APPROVE IF** | Same "laden" wording as above is fine. "Gratis/free" must be true for CSV/XLSX at launch, and for PDF-with-AI too if the free list keeps "(PDF mit KI)". Engineering checks whether PDF parse is free or counts against the AI allowance. |
| **R27** caption 3 receipt | **APPROVE** | The receipt server read is one of the "some features send data" paths. "Zum Beispiel" keeps the data line true. |
| **R28** caption 4 subscriptions | **APPROVE** | |
| **R29** caption 5 Ask Jade | **APPROVE IF** Ask Jade ships | It needs the in-app AI label (G8) and the permission sheet (G13 / D-legal-5). **If Ask Jade ships locked, drop caption 5, the Ask Jade section and the promo's Ask Jade clause.** Advertising a feature that is off is misleading. |
| **R30** caption 6 Budget page | **APPROVE IF** | Same formula check as R5. The screenshot must not show an "invest" line or label: the listing promises no investing words. Set it to 0 or hide it in the sample data, or Design picks a frame without it. |

**One line not in the register, for consistency:** the DE data line "Jade verdient nichts daran, dir
etwas zu vermitteln" is acceptable, because "vermitteln" means brokering, not selling Plus. For
parallel wording with the EN fix, prefer "**Jade bekommt keine Provisionen für Produkte anderer
Firmen.**" in all four DE listings. This is a recommendation, not a block.

Subtitle "Gratis/Kostenlos/Free, ohne Bankverbindung": **APPROVE IF** the download is free and no
bank connection is *required*. It must not suggest bank sync is unavailable if the build has it.

## 2. Cohort kit

**EN tester notice: the "lacks the AI-paths line" point is out of date.** The line was added on
2026-11-26 (EN notice, "Using the app itself" paragraph, lawyer note). I have now added the recap
check-in to it, so the EN note names the same three paths as the DE Hinweis: recap check-in,
categorisation, treat suggestion. Kit point 2 and the G3 row can drop "EN lacks AI-paths line".

**Gate list: mostly right; three fixes, one addition.**
1. **G1 row cites the wrong decision.** D-legal-1 is the Pulse / `account_holder` decision. The
   entity is **L1** (no D-number yet), and it is Karan's.
2. **G3 needs a fourth thing:** the notice says "the main Jade Privacy Policy applies in full: [LINK]".
   The app currently bundles the old, incomplete policy (`legal.json`, 2026-11-12 redline). So either
   the new policy (L4) is live in the cohort build, or the notice carries everything itself. **Add:
   "privacy policy in the build matches the code (L4), or notice made self-contained."**
3. **No recordings:** agreed. It removes an open item. Legal will change the notice's interview line to
   "notes are taken by hand; nothing is recorded" once Karan confirms there will be no recordings.
4. **G4 account deletion:** keep it conditional. Note that Ask Jade and bank sync both need a login.
   If either is on in the cohort build, G4 applies (Apple 5.1.1(v), and Beta App Review applies the
   guidelines per 2.2 as quoted).

Agreed as written: email invites, not a public link; no compensation in any form (Apple 2.2 as
verified by GTM, 2026-11-27); no forms or analytics tool; "stated intent, not behaviour" label on
arm 2; Karan alone decides whether to read the App Store Connect aggregates. One more rule:
controller placeholders must be filled before the **invitation** goes out too, because it links the
notice.

## 3. Still blocked (unchanged)
C14 and C15 stay out. Nothing in either file is publishable or sendable until L1, L4, L5 (for the
Plus line), L11 and D-legal-5 are settled, and a lawyer has read the notice.
