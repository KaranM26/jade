# Vienna TestFlight cohort kit (GTM draft, 2026-11-27)

Status: DRAFT for Karan via Founder. Nothing here has been sent, posted or promised; no one was contacted. Legal items are issue-spotting, not legal advice. The panel is synthetic: where it is cited it "suggests"; it is not evidence of demand.

Charter read first (company/charter.md). No conflict with the brief. Charter points that bind this kit: no analytics or telemetry; panel = hypothesis; outside sending and any spend wait for Karan; entity country is undecided and never assumed; no "pays for itself".

Read: charter, launch plan (phase 0, gates, addenda 2026-11-13 and 2026-11-15), price panel v2 (2026-11-18), Legal's EN notice (2026-11-19) and DE Hinweis (2026-11-26), the Apple 5.1.2(i) report (2026-11-16, with the 11-26 addendum), state/legal.md, state/finance.md. Not read: engineering state or the cohort build itself, product/offering-2026-10.md, Design's screens. Every claim about what the build contains is therefore "Engineering to confirm".

## Flagged on sight
1. The launch plan's phase 0 cites the v1 panel (n=20, 0/20). The current panel is v2: **0 of 24 would pay for Plus in month one** (trust 12, price 6, habit 5, need 1). This kit uses v2. The v2 report's own limits apply: Haiku personas, one seed, price answers anchor on the EUR 3.49 in the pitch.
2. CORRECTED 2026-11-27 (Legal): the EN tester notice already has the automatic-AI line (added 11-26) and now the recap check-in too, matching the DE Hinweis. The notice is still not sendable until a lawyer has read it.
3. State/legal says no draft is publishable yet. The invitation below must not go out before the notice does.
4. The 13th/14th-salary timing is UNVERIFIED (launch plan cites a workinaustria.com snippet of unknown date). A cohort starting after the gates will probably miss the November spike; June 2027 is the real stress test.

## 1. Recruiting

### Who (8 to 10 people, Vienna, iPhone)
Aim for 10 invited so that 8 finish. People Karan chooses personally (launch plan phase 0). Suggested mix, all numbers are proposals:

| Slot | Count | Why |
|---|---|---|
| Salaried with 13th/14th salary (Sonderzahlungen), monthly payday | 3 to 4 | Tests the pay-cycle logic against the AT-specific case the panel and offering lean on. Ideally at least 1 who has a payday inside the cycle |
| Finanzguru or Outbank switcher (uses it now, or used it in the last 12 months) | 2 | Tests statement import and switcher presets against someone with a comparator and a real reason to leave. Finanzguru declares tracking on its store label (store check 2026-11-04, via launch plan) |
| Pure bank-app user ("my bank app is enough"; George, Raiffeisen, BAWAG, Bank Austria) | 2 | The panel suggests this is the largest barrier ("trust" and "habit" = 17 of 24 reasons) |
| Skeptic, chosen on purpose: someone who distrusts finance apps or hand-imports spreadsheets | 1 to 2 | Honest counterweight to a friendly network. P018 and P023 in the panel said they would not keep Free if it means hand-importing statements monthly |
| Self-employed or irregular income | 0 or 1 | Optional. Pay-cycle detection will likely fail for them; useful but not the target. Karan decides |

Constraints to check per person: owns an iPhone on an iOS version the build supports (Engineering to state the minimum); comfortable exporting a CSV/XLSX from their bank; will give 3 short talks over about one month. No Android testers in this cohort: TestFlight is iOS-only, and Android closed-testing rules for the account type are not researched (launch plan phase 1). Parity applies to the product, not to this test.

Say plainly in the readout: a network recruit is biased towards liking Karan. The skeptic and the pure bank-app users are the correction, not a cure.

### Where to find them (no tracking tools, no paid ads)
In order of preference:
1. **Karan's own network, asked one by one**, in person or by a message he writes himself. Best for trust and for the skeptic slot. Ask each friend for one person they know who fits a slot you are short on, not for a friend who "likes apps".
2. **A single hand-posted request in r/wien or r/Austria** (and r/finanzen for switchers), by Karan, under each sub's self-promo rules. Read the rules first; I have not read them. Reach figures for these subs are GUESS (launch plan lists conflicting, undated numbers). Tradeoff: strangers are less biased but you will not know them; they are the best source for the Finanzguru/Outbank switcher slot. Do not post a TestFlight link. Collect interest by reply, then invite by email.
3. **Colleagues and a workplace of Karan's**, only if he is comfortable and nobody feels obliged to say yes (power relationships bias answers).

Not used: paid ads, ad networks, any form builder or survey tool with its own tracking, a public TestFlight link (anyone can share it; testers joining by public link show as anonymous so you could not match interviews to people. Source: https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers, checked 2026-11-27). Use **email invites** as the launch plan says; Apple then shows tester name, email, install date, sessions and crashes in App Store Connect (same source). That Apple-held data belongs in the tester notice, which Legal's drafts already do.

### Invitation (German, DRAFT, NOT SENT, needs Karan; goes out only after Legal's notice is lawyer-cleared)
Informal "du", Austrian German. Placeholders in square brackets.

> Betreff: Magst du eine Geld-App testen? (ein Monat, ehrlich, ohne Gegenleistung)
>
> Hallo [Name],
>
> ich baue eine Budget-App namens Jade. Sie beantwortet eine einzige Frage: Wie viel kann ich bis zum nächsten Zahltag noch ausgeben? Deine Daten bleiben verschlüsselt auf deinem Handy. Ich suche acht bis zehn Leute in Wien, die die App einen Monat lang mit ihren eigenen Kontoauszügen ausprobieren, vom Zahltag bis zum nächsten.
>
> So läuft es ab:
> - Du bekommst eine Einladung zu TestFlight (die Test-App von Apple) und importierst einen Kontoauszug als CSV oder Excel. Eine Bankanbindung gibt es in diesem Test nicht.
> - Wir reden dreimal kurz miteinander, jeweils 10 bis 30 Minuten: am ersten Tag, am Ende des Monats und noch einmal ganz kurz danach. Ohne Fragebogen, ohne App, die mitzählt, ohne Aufnahme.
> - Du bekommst von mir vorher einen Datenschutzhinweis: [LINK]. Dort steht, was Apple und ich über dich erfahren, wie lange das bleibt und wie du es löschen lässt.
>
> Wichtig: Es gibt dafür kein Geld und kein Geschenk. Apple erlaubt das bei TestFlight nicht, und ich will keine Gefälligkeits-Antworten. Ich zähle auf ehrliche Kritik, auch die, dass die Zahl falsch war oder du die App nie wieder öffnest.
> Du kannst jederzeit aussteigen, ohne Begründung.
>
> Ich teste mit dem, was du mir erzählst, nicht mit Zahlen aus deiner App. Bitte schick mir keine Screenshots mit echten Daten.
>
> Wenn du Lust hast, antworte mir einfach mit „ja“. Wenn nicht, ist das völlig in Ordnung.
>
> [Karan]

Notes for Karan: (a) do not add "Early access", "free Plus later", "lifetime" or anything that reads as a reward; whether a future promise counts as "compensation of any kind" under Apple 2.2 is UNVERIFIED and I recommend none (ask the lawyer if you want one). (b) The text says the AI features do not run only if Legal's consent flow ships; see section 2. (c) The invitation names no controller, since the entity is undecided; the notice carries the [CONTROLLER NAME] placeholder, which must be filled before sending.

### No payment, no gifts (Apple guideline 2.2)
Verified 2026-11-27 at https://developer.apple.com/app-store/review/guidelines/ : "apps using TestFlight cannot be distributed to testers in exchange for compensation of any kind, including as a reward for crowd-sourced funding." Also 2.2: a TestFlight app "should be intended for public distribution and should comply with the App Review Guidelines". Not verified: whether coffee, a thank-you dinner or a post-test discount counts. Rule for the cohort: nothing, in any form, before, during or after. Thanks in words only.

## 2. What testers get

### Build scope (Engineering to confirm every line against the actual build)
- Free tier only. Statement import: CSV/XLSX and switcher presets; PDF parse 1 per month free (launch plan phase 0). No bank link, no Plus features, no Max, Discover or Pulse (D-gtm-1, 2026-11-15).
- **Ask Jade: off unless Legal's consent flow ships** (D-legal-5, G13). State/legal lists D-legal-5 as waiting on Karan. Until it is decided and built on both platforms, the cohort build has Ask Jade locked.
- **The automatic AI calls are the catch.** Per Engineering's 2026-11-23 report cited by Legal: categorize runs after every statement import; suggest-treat runs on every data revision; the recap check-in runs on launch. These send financial data to Anthropic with no tap. Apple 5.1.2(i) (verified 2026-11-27, guidelines page): "obtain explicit permission before doing so". Legal's verdict: does not meet it as built, blocks external TestFlight if AI is in the build. So the cohort needs EITHER the permission sheet (D-legal-5) OR the build with those paths held off. Which one is Karan's and Engineering's call. If the paths are off, testers get on-device rules categorisation only, and the tester notice paragraph "Die App selbst nutzen" must be rewritten to match.
- Login: whether the cohort build creates any account server-side is for Engineering to confirm. A login brings account deletion (5.1.1(v)) to external TestFlight (launch plan addendum).
- Beta App Review: the first build needs full review (Apple help, 2026-11-27, link above). Plan for the review lead time; it is not quantified in the source I read.

### Tester notice
Do not rewrite: use Legal's drafts as they stand.
- EN: company/reports/legal/2026-11-19-tester-notice-draft-en.md (binding version)
- DE-AT: company/reports/legal/2026-11-26-tester-hinweis-entwurf-de.md
Both: "Entwurf, keine Rechtsberatung, nicht anwaltlich geprüft", with placeholders [CONTROLLER NAME], [ADDRESS], [CONTACT EMAIL], [SUPERVISORY AUTHORITY], [LINK], and open items (legal basis choice, recording storage, AI-paths line). Needs: a real lawyer's read, Legal folding in the answers (state/legal.md next step), Karan's release. Interview design below is built so that fewer of those open items bite: **no recordings** (recording storage is open in the notice, and a recording needs separate consent per the notice), so the notice's "Interviews" and "Aufnahmen" lines only need to say that notes are taken by hand. Legal to confirm.

## 3. Measurement without telemetry

No in-app events, no forms tool, no analytics. The only instruments are Karan's questions and testers' own memory. "Paper/form-free" is read here as: no online form or survey tool; testers fill in nothing. If Karan meant a paper checklist the tester keeps (launch plan phase 0 said "paper/form checklist"), the Day-1 "write your guess down" step is the only paper and is optional.

### The three talks (each 1:1, in person or phone/video, Karan only, notes by hand, no recording)
Ask neutral, do not defend the app, do not show any price before the price questions (the panel anchored on EUR 3.49).

**Talk 1, day 1 (about 15 min, after the first import)**
1. How do you work out today what you have left until payday? Which app or habit do you use now? (baseline)
2. What day is your payday, and do you get 13th/14th salary or other Sonderzahlungen? When is the next one? (cycle facts)
3. Before opening Jade's number: what would you guess you can spend until payday? Say it, I write it down. Then: what number does Jade show? (compare; record both)
4. Did the import work with your bank's file? Where did you get stuck? (friction; note bank and format)
5. In one sentence, what do you expect this app to be good for? And what would make you stop using it? (expectations)
6. Do you trust it with your statement? Why or why not? (trust baseline, to compare after)
7. Reminder: no real-data screenshots; you can quit any time.

**Talk 2, end of cycle 1 (about 30 min, at or just after next payday)**
1. Open the app. Did you look at the number during the month? About how often, and when? Tell me the last two or three times you did. (mid-cycle moments, "in their words" per the offering)
2. For each of those times: was the number right, wrong, or you could not tell? Why? (**tally per tester: right / wrong / unsure**)
3. Where did it surprise you, in either direction? Did anything it showed make you do or not do something? (use only what they volunteer; do not lead)
4. Was anything wrong with how it treated your 13th/14th salary, a refund, a transfer or a big one-off? (cycle edge cases)
5. Would you keep using it next month on your own, if importing a statement is a monthly job? Honestly. (retention; the panel's P018/P023 flagged this)
6. What did you use instead for the number, during the month? (displacement)
7. **Price, asked cold.** Plus is the paid part: [Karan to read the one-line neutral description of Plus that Legal clears; I did not read the offering]. Four questions, one at a time, per month, in your own number: at what price is it so cheap you doubt it? A bargain? Getting expensive, but you would still think about it? Too expensive to consider? (Van Westendorp, as the launch plan says)
8. Would you pay for it in the first month, yes / no / not sure, and what is the main reason? (compare to the panel's reasons: trust, price, habit, need)
9. Would you recommend it to someone? To whom? Why or why not? (stated, not measured)

**Talk 3, after the bank ask (about 10 min, within a week of Talk 2)**
Arm 2 needs G6 and an Enable Banking production agreement (launch plan). If they are not in place, this talk is the hypothetical version and is **labelled "stated intent, not behaviour"** in the readout. Either way:
1. I'd like to offer you a bank connection so you do not have to import statements. Would you connect your bank? Yes / no / not sure. (**record exact answer**)
2. What would have to be true for you to say yes? What worries you? Who would you need to be? (trust gate; the panel's biggest reason)
3. If you said no: is that because of this company, Open Banking in general, or you do not need it? (separate trust-in-us from habit)
4. Does a bank connection change what you would pay? How? (only after they answer 1 to 3)
5. Anything you want to tell me I did not ask?

### How answers are stored (Karan's side only)
- Pseudonyms T01 to T10. A separate key list (name, email, T-number) kept away from the notes.
- Notes by hand in a notebook, or typed in a local file **outside** `finly-cloud/` (that tree is in git and the company agents read it; and `~/Documents` is iCloud-synced per the repo's own notes). A folder on an encrypted volume; FileVault status unknown, Karan to confirm.
- No recording. No note names a bank beyond the one needed for the import-friction note (make it a category: "AT big-bank CSV").
- Company agents never see the raw notes. What reaches the company is a one-page aggregate: counts, the three flip numbers, and quotes only with the tester's agreement.
- Retention matches Legal's notice: feedback 6 months after the beta ends [proposed], recordings 3 months (none planned). Karan deletes on request, within the notice's one month.
- Apple holds tester email, installs, sessions and crashes in App Store Connect (Apple help, 2026-11-27). That is the only quantitative signal and it is Apple's; using it is Karan's decision (launch plan open question).

### Go / no-go (PROPOSALS for Karan; launch plan says he sets thresholds BEFORE cohort start; nothing here is decided)
Denominator = testers who finish talk 2. With 8 to 10 people one person is 10 to 12.5 points; read the counts, not percentages. If fewer than 6 finish talk 2, the result is "inconclusive: recruit again or lengthen", not go or no-go.

| Flip (panel v2 "suggests" these are what move behaviour) | Measure | PROPOSED go | PROPOSED hold / fix first | PROPOSED no-go |
|---|---|---|---|---|
| 1. Number proven right | Talk 2 Q2: testers who tally mostly "right" on their own checks and say they would rely on it | at least 6 of 8 to 7 of 10 (about two thirds) | 4 to 5 of 8 | 3 or fewer of 8 (fewer than half): the verdict logic is wrong or not believed; pause phase 1, fix first (launch plan risk row) |
| 2. Would pay | Talk 2 Q8, plus whether their cold Van Westendorp "getting expensive" is at or above the Plus monthly price | at least 2 yes | 1 yes, or 2+ "not sure" with price in range | 0 yes AND 0 whose "expensive" point is above the price: reshape the offer (the panel's 0 of 24 would be matched); this does not stop the free launch |
| 3. Would connect the bank | Talk 3 Q1 | at least 3 yes (arm 2 live) or at least 3 "yes" stated (hypothetical, discount this) | 1 to 2 yes | 0 yes: move the bank ask later or make Plus a verdict offer (launch plan risk row); Karan's price decision |
| Retention (guard) | Talk 2 Q5 "keep using it monthly" | at least half | | fewer than 3 of 8: Free's import chore kills it; panel flagged this |

Reading rule, also proposed: go to phase 1 needs flip 1 at "go" plus no no-go on retention; flips 2 and 3 steer price and where the bank ask sits, they do not gate the free launch. The panel's 0 of 24 on paying is a prior, so a real "yes" from two people is the meaningful event. State thresholds to Founder in `company/decisions.md` before the first invitation, as the launch plan wants; I cannot record decisions.

Flag: all numbers above are my proposals from the panel and cohort size; they come from no data. An alternative if Karan wants it stricter: raise flip 1 to 7 of 8.

## 4. Store screenshot shot list (for Design to confirm; I have not seen the screens)

Store screenshots are not needed for TestFlight; this is preparation for phase 1 and does not block the cohort. Screens named by what they show; Design names the real screens. All demo data synthetic, never a real tester's. Use bank names only as the lawyer allows (trademark). Exclude Max, Pulse, Discover. Ask Jade only if the consent flow ships and then with its AI label visible (AI Act 50, G8). Show no price in any frame until Karan sets one and Legal clears the claim list (G11, G12). No "pays for itself", no "nothing leaves your phone", no investing language.

| # | Scene | Screen | Demo data state | Mode |
|---|---|---|---|---|
| 1 | The verdict | Home: spend-until-payday number | Mid-cycle, healthy, one 14th-salary-style bonus already in; amount "left until payday" large | Light |
| 2 | The same verdict, tight | Home | Day 24 of 30, number small but not alarming; no red alarm copy | Dark |
| 3 | Import in one step | Statement import with switcher presets | AT bank preset selected, a sample CSV listed, rows previewed | Light |
| 4 | What the money did | Categories / spending breakdown | One cycle, categories populated, one refund shown netting a category | Light |
| 5 | The mid-cycle moment | Cycle detail or a "can I afford this" view | A mid-cycle purchase check against the number (only if it is a cohort/Free screen) | Dark |
| 6 | Subscriptions | Recurring / subscriptions list | 4 to 5 recurring items, one price change flagged | Light |
| 7 | Cycle recap | End-of-cycle recap | Cycle closed under budget (offering section 5 review-prompt moment); no AI line unless consented | Light |
| 8 | Where your data goes | Settings: "Where your data goes" / AI permission sheet (Legal's C14) | Per-path switches off by default, the sheet names the recipient | Dark |

Open for Design: confirm each screen exists on iOS and Android with parity; confirm whether scene 5 is Free; confirm de-AT localisation is separate in the console (D-gtm-2; whether App Store Connect offers it is Karan's check); locale: Austrian German strings, euro, dd.mm.

## 5. Gates for the cohort only
Pulled from the launch plan section 1 ("Needed for phase 0 cohort?" column), the 2026-11-13 and 2026-11-15 addenda, and the state files. Status as of the state files' last runs (legal 2026-11-26; finance 2026-11-26). Engineering and Security states were not read.

| Gate | What the cohort needs | Owner | Status |
|---|---|---|---|
| G1 legal entity | Probably (Apple 2.2: beta must "comply with the App Review Guidelines"; 5.1.1(ix) applicability to TestFlight UNVERIFIED). Alternative: internal testers only | Karan decides (entity is L1, not D-legal-1); lawyer advises | Open: entity and country undecided (state/legal) |
| G2 paid Apple enrollment | Needed for external TestFlight (general knowledge, confirm) | Karan (pays, signs); Finance records cost | Depends on G1; no sign of progress in state files |
| G3 tester notice | Legal's EN and DE drafts, lawyer-reviewed, placeholders filled, Karan releases | Legal drafts; lawyer; Karan | Drafted (EN and DE both carry the auto-AI line, per Legal 2026-11-27); not lawyer-reviewed; controller placeholder blocked on G1. ADD (Legal): the policy bundled in the build is the old one, so either the new policy (L4) is in the cohort build or the notice must stand on its own |
| G13 / G8 AI permission (D-legal-5) | If any AI path is in the build, sheet or the paths off. Ask Jade also needs the AI label and `ai_generated` flag (G8) if on | Karan decides; Engineering builds iOS + Android | D-legal-5 waiting on Karan (state/legal); Engineering fallbacks listed as pending |
| G4 account deletion | Only if the cohort build creates an account | Engineering to confirm; Security | Delete-account flow pending (D-legal-4 / D-security-13, state/legal) |
| G10 Security | Supabase region unverified; AV key rotation | Security, Engineering, Karan | Region lookup on Karan; `account_holder` removal listed as pending deployment (state/legal) |
| L7 / L8 | As the lawyer advises | Legal; lawyer | Open; lawyer package cover memo written 2026-11-26, NOT sent; lawyer not chosen |
| L11 trademark "Jade" | Before submission (addendum 2026-11-13) | Lawyer; Karan | Open |
| Cohort thresholds | Karan sets in decisions.md before the first invite | Karan | Not set (this file only proposes) |
| Beta App Review | First build needs full review | Karan submits | Not started |
| Recruit + schedule | 8 to 10 named, 3 slots each | Karan | Not started |
| Not needed for cohort | G5 (Max data licences), G7 (Discover/Pulse), G9 L5 terms, G11 pricing, G12 claim list, G6 (only for arm 2) | | G6 arm-2 only: Karan's FIN-FSA/EBA register read and EB questions pending |

Finance: break-even 367 Plus subscribers with Small Business Program (450 without) on EUR 533/month fixed (reports/finance/2026-12-pack.md, Ask on Sonnet as deployed; corrected 2026-12-13); cohort size cannot test this. The cohort's use for Finance is usage per subscriber, an open unknown. Free-tier AI is about EUR 0.011 per user a month (state/finance), so the cohort cost is not material; Plus at today's caps costs more but is not in the build.

## 6. Risks
| Risk | Effect | Mitigation / what would change the plan |
|---|---|---|
| Cohort cannot start: G1, G2, notice and AI consent all chain behind Karan's entity decision | Phase 0 slips; later than the 13th-salary window | Ask the lawyer whether internal testers (no Beta App Review) are enough; else wait |
| AI paths fire in the cohort build without permission | Breaks Apple 5.1.2(i) and the privacy promise; Legal's clearest breach | Build is not invited until the sheet ships or the paths are off |
| Network bias | Flattering answers | Skeptic and pure bank-app users on purpose; say so in the readout; read counts not percentages |
| Tiny n | One person moves a flip by 10 points | Proposed thresholds are counts; below 6 finishers = inconclusive |
| Interview leads to the answer | Biased "would pay" | Ask Van Westendorp cold, before any price; Karan reads the script; no defending |
| Compensation creep (a coffee, a free year) | Breaks Apple 2.2 | Rule: nothing in any form; ask the lawyer if tempted |
| Arm 2 is hypothetical because G6 is open | "Would connect" is stated intent, not behaviour | Label it; do not compare it with a real accept rate |
| Interview notes land in iCloud/git | Breaks "Karan's side only" and the privacy story | Keep outside `finly-cloud/`; confirm disk encryption |
| Tester shares a real-data screenshot | Personal data in Karan's inbox | Notice and invitation both say not to; delete on arrival; do not forward |
| Apple's aggregates read as telemetry | Charter question | Karan decides if he reads them; they are Apple's, not an in-app event |
| November spike missed | 13th/14th-salary behaviour untested | Plan June 2027 as the stress test (launch plan); the cohort tells you whether import works at all |
| Android testers excluded | Parity not tested | Android cohort plan not researched; Engineering/Karan |
| Panel read as demand | Over-confidence | "Suggests" only; cohort is the first real data |

## Open questions (owners)
- Thresholds: Karan (before first invite).
- Is the AI consent sheet in the cohort build, or are the AI paths off: Karan (D-legal-5), Engineering.
- Does external TestFlight enforce G1: lawyer / Apple.
- Plus one-line description for talk 2 Q7: GTM from the offering, cleared by Legal.
- Minimum iOS version and exact scope of the cohort build: Engineering.
- Whether to read App Store Connect aggregates: Karan.
- Whether non-cash thanks or post-test perks are "compensation": lawyer (UNVERIFIED).

## Sources (checked 2026-11-27)
- https://developer.apple.com/app-store/review/guidelines/ (2.2 and 5.1.2(i) quoted; page read to character 100,000 of about 114,000, the rest unread)
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers (up to 10,000 external testers, email or public link, public-link testers anonymous, first build full review; read to character 100,000 of about 101,000)
- Repo, read 2026-11-27: charter.md; reports/gtm/2026-11-13-launch-plan.md; reports/research/2026-11-18-price-panel-v2.md; reports/legal/2026-11-19-tester-notice-draft-en.md; 2026-11-26-tester-hinweis-entwurf-de.md; 2026-11-16-apple-512-ai-consent-and-age-rating.md; state/legal.md; state/finance.md. Store-check and Engineering facts are second-hand through those files.


## Corrections 2026-11-27 (Legal)
G4 (account deletion, Apple 5.1.1(v)) applies if Ask Jade or bank sync (a login) is in the build. No recordings: agreed.
