# Enable Banking: does the friends pilot on the production app cost money or commit us?

_Legal · 2026-12-20 · review for Finance (state/finance.md, "Friends pilot cost"). This is issue-spotting, not legal advice._

**Verdict: APPROVE IF.** We found no evidence that the pilot on Enable Banking's production app is charged (their pages do not say restricted mode is free; see Not verified), and it does not commit us to their prices, on the conditions below. The main exposure we can see is their **rules of use**, not cost.

## What their public pages say (read 2026-12-20)

| # | Claim | Source |
|---|---|---|
| 1 | Before a contract, a production app can run only in "restricted mode", which you switch on "by linking your own accounts to it". | https://enablebanking.com/docs/faq ("When will my production application become active?") |
| 2 | A restricted app returns data **only from accounts linked to the application**. Anyone can go through a bank's login, but the API drops every account that was not linked. | FAQ ("Why does my restricted application receive an empty list…"); https://enablebanking.com/docs/api/linked-accounts/ |
| 3 | The purpose of restricted mode: evaluation in real-life scenarios before a full-production contract is signed, and individual non-commercial use. The app "will stay in this state until an agreement has been signed." | linked-accounts page |
| 4 | Full production starts only after a **signed contract** and KYB, and apps "can't be made available to the public before a contract is signed." | FAQ |
| 5 | Pricing is volume-based, with a minimum invoice each month, and a quote comes from sales. Nothing says restricted mode is billed. | FAQ ("How much does it cost…") |

## Answers

- **Does the €500/month Y1 minimum (or €0.50/account/month) start?** No evidence that it does. The minimum is a price in a quote, and a quote binds only through a signed contract (row 4). Restricted mode exists precisely for use before that contract (row 3). The quote is an offer we have not accepted. I have not re-read the quote PDF (slide 13). Finance should check that the PDF has no clause saying "billing starts at production activation".
- **Is it acceptance of their commercial terms (D-board-3)?** No, as long as Karan has signed nothing and has completed no KYB. The Control Panel sign-up Terms are the free licence, not the priced contract. Row 4 makes the signed contract a separate step. D-board-3 is not triggered.

## Conditions (the "IF")

1. **Karan checks the Control Panel.** The app must show as restricted (activated by linked accounts), with no contract, KYB or billing section filled in. If it shows full production, stop: that would mean something was signed, and Finance re-costs.
2. **The real exposure is account ownership, not cost.** Their pages describe restricted mode as linking "your own accounts" and as "individual non-commercial use" (rows 1 and 3). Friends' accounts linked to Karan's app sit at the edge of that. The best fit is row 3's "evaluation in real-life scenarios": a handful of named people, free, no money taken, Karan doing each link by hand (as D-founder-17 already says). Nothing may be offered to anyone else. This is the same L2 risk Karan accepted in D-founder-17. It is not new.
3. **No public sharing.** No link, no store listing and no Vienna cohort on this app before a contract (row 4).

## Checked after the verdict

- **Quote PDF (Finance, 2026-12-20):** Finance re-read the quote PDF at the repo root (14 pages). It is a price sheet only:
  - startup ramp €500 / €750 / €1,000 a month;
  - standard "minimum invoicing of 1500 EUR";
  - €0.50 / €0.30 / €0.20 per account.

  It has no clause that starts billing when an app is activated. The money side of this verdict stands.

## Not verified

- The Terms page (https://enablebanking.com/terms, including its "Restriction of Use" section) loaded empty when fetched on 2026-12-20. It may say more on use for other people's accounts, and it goes on the lawyer list (L2).
- Whether restricted mode is free is implied, not stated. The question for sales (draft, **not sent**, and on Karan's word only) is: "Is a restricted-mode production application, with a handful of linked accounts and no contract, ever invoiced?"
