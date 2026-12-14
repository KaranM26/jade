# Design cross-review · Research's screen simplicity review (D-founder-8)

_Design · 2026-11-24. Reviewing `company/reports/research/2026-11-22-screen-simplicity.md` (second pass), the flow side, against the agreed flow docs and Karan's 2026-11-22 rule: "a finance tracking app, it should feel easy and seamless not complicated". Read-only; no code changed._

**Overall: APPROVE, with one BLOCK and three conditions.** The report is careful: verdicts are labelled as judgement, edges are checked, and every line has a file:line. My changes are below.

## Verdicts on the top 10

| # | Item | Verdict | Why / condition |
|---|---|---|---|
| 1 | Translate the 48 English strings on Android | **APPROVE** | Launch markets are DE and AT. Copy-only. |
| 2 | Savings stage titles and lines | **APPROVE IF** shipped together with item 4 | The new lines say "your goal", but today the goal is only spoken by VoiceOver (`SavingsUI.swift:166-167`). Without item 4's visible "€x of €y goal" and "37% of your goal", the new lines refer to something a sighted user can't see. *Design's preference, a small code change:* drop the stage title row and keep the one money line under the percent. That is one fewer word to learn, which is Karan's rule; Research's version is the acceptable copy-only step. |
| 3 | "Renew the connection in Jade on the web" | **BLOCK as copy-only. Fix it as a button.** | The banner's own comment is stale. `ConsentBanner.swift:8-12` refuses a Reconnect button because "this build has no bank rail at all", and `StaleBanner.swift:11-14` says the same. Native bank connection now exists (`ConnectBankFlow.swift`, `BankModel`), and the Flow 07 lapse card already offers "Reconnect" (`OverviewScreen.swift:345-350`). So the consent banner should get the same button, opening the connect flow for that bank. Rewording it to name a Settings path would leave a three-step chore where one tap belongs. Copy below. |
| 4 | "NET POSITION" → "All your money"; visible goal | **APPROVE** | Also more honest: debts are never subtracted (§3), so "net" was wrong. |
| 5 | Retire "Autopilot"; true cycle-check line | **APPROVE** | It matches Flow 09 §10, which uses "Plus" pending GTM's name. One plan name across onboarding, the paywall and the cards. |
| 6 | Recap words | **APPROVE, except the harvest line: BLOCK** | "Your tree gets a coin" is still a metaphor, and nobody knows yet whether it is true (Research's own §4 question). Ship the plain fact now: EN "€40 under budget." / DE "€40 unter Budget." Add a second clause only once Engineering says what the harvest actually does. The streak wording ("N cycles in a row within budget") is good. |
| 7 | One unit for the headline number | **APPROVE. Not a new decision: it is drift from an agreed flow** | Flow 03 already settled it. One number leads, the per-day figure is the lead at the tight moment, and Jade's unit is the cycle, with week/month switching refused (`flows/03-verdict.html`, §2 rows Quicken and Apple Wallet). Plan's "SAFE TO SPEND / WEEK" (`PlanUI.swift:74`) breaks that. |
| 8 | Onboarding from 15 steps to about 8 | **APPROVE the direction; Design owns the flow** | Sequence: Founder's pacing work (D-founder-7, `StoryPace`) lands first, then Design revises Flow 01 to about 8 steps, then Engineering builds once. Doing both at once rebuilds the same screens twice. Note: the flows index records the web onboarding as "11 steps built"; the native build has 15, so native onboarding has grown since the flow was written. |
| 9 | Backup-import steps | **APPROVE** | "or the web app" is true for the only person with web data (Karan). |
| 10 | Fewer numbers under the verdict | **APPROVE** | The same Flow 03 rule: "one number leads, everything else is secondary and stays secondary". "Usual" is unexplained, so cut it first. |

## The other screen verdicts (beyond the top 10)
- **One "needs attention" card at a time on Overview: APPROVE IF** the verdict stays above it and the card says how many more there are ("1 of 3"), so nothing is hidden silently.
- **Auto-merge exact "same payment" matches: APPROVE IF** each merge can be undone from the transaction (Flow 04: trust comes from being able to correct).
- **"Extra money came in" defaulting to keep-out:** a budgeting rule, not a screen change. It belongs to Engineering's logic review (D-founder-9) and Karan. Design is neutral on the rule, for the card only: one question, two answers.
- **History default to donut + transactions: APPROVE.** It answers "where did it go" with one picture.
- **Modules showing unbuilt rows, and the developer "Not built yet" tab: APPROVE hiding both.** The second is a release blocker if it can be reached. Engineering should check.
- **Android 135 MB download before the first question:** a product decision, and it also touches Flow 14 (AI consent), which already asks whether consent comes before or after this download. Answer both together.

## Copy for item 3 (Reconnect in the consent banner)
| Key | EN | DE |
|---|---|---|
| `consent.left` | {n} days left. Reconnecting takes about a minute. | Noch {n} Tage. Neu verbinden dauert etwa eine Minute. |
| `consent.left1` | 1 day left. Reconnecting takes about a minute. | Noch 1 Tag. Neu verbinden dauert etwa eine Minute. |
| `consent.ended` | Access to {bank} has ended. Reconnect to bring it up to date. | Der Zugriff auf {bank} ist abgelaufen. Verbinde neu, um aktuell zu sein. |
| `consent.btn` | Reconnect | Neu verbinden |
This matches the Flow 07 lapse card's wording ("Reconnect", "about a minute"), so the app says it one way. Engineering to confirm that a reconnect to the same bank does not duplicate transactions; the import has duplicate checks, but this path hasn't been checked.

## Not reviewed
I didn't run a device, and I didn't read every screen again; this is a review of Research's verdicts, not a second audit. Founder's `StoryPace` (D-founder-7) is being built in the main checkout. Design will review it against Flows 01 and 06 and the 2.2.1 accessibility finding once Founder says it is done.
