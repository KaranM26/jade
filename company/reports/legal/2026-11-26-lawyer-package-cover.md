# Lawyer package — cover memo (draft for Karan to send; NOT sent)

2026-11-26 · General Counsel, Jade Co. · Everything attached is **issue-spotting and drafts
written without a lawyer**. Sending it, and choosing the lawyer, is Karan's (charter approval list).

## Who we are, in four lines
Jade is a personal-finance app for iOS and Android, local-first: financial data is stored encrypted
on the user's phone. Some features send data to processors (Anthropic for AI, Enable Banking for bank
sync, Supabase for login and subscription state, RevenueCat for store subscriptions). Launch: Austria,
then Germany; Free + Plus subscription. The operating entity and its country are **not yet chosen**.

## What we need from you (in priority order)
1. **Entity and country** (L1): which form and where, given Apple 5.1.1(ix)/3.2.1(viii) (finance apps
   from a legal entity), the DSA trader declaration and the Impressum duties.
2. **Bank sync** (L2): can Jade show account data obtained through Enable Banking Oy (a FIN-FSA AISP)
   without its own PSD2 registration or agent status, in AT and DE? → `2026-11-12-fin-regulation.md` §A.
3. **Privacy** (L4): review the policy drafts; confirm legal bases; confirm a DPIA is required and scope
   it; transfers to US processors (L8). → privacy drafts + `2026-11-12-ropa-and-policy-redline.md`.
4. **Consumer terms** (L5): withdrawal right for an in-app subscription (FAGG / BGB § 356(5)),
   liability clause under KSchG § 6 / BGB §§ 307–309, store-as-merchant-of-record. → terms drafts.
5. **AI** (L6): AI Act Art. 50(1) disclosure and 50(2) marking for an in-app assistant; are we provider
   or deployer? → `2026-11-12-fin-regulation.md` §C.
6. **Trademark** (L11): clearance for "Jade" (EUIPO, AT, DE; classes 9, 36).

Out of scope for launch (Max tier, later): investment-advice boundary (L3), market-data licences (L10).

## Attached (all in company/reports/legal/)
| File | What it is |
|---|---|
| 2026-11-26-datenschutzerklaerung-entwurf-de-at.md / -de-de.md | Privacy policy, German, AT and DE variants, annex of open points |
| 2026-11-19-privacy-policy-draft-en.md | Same, English source (revised 2026-11-26) |
| 2026-11-26-tester-hinweis-entwurf-de.md (+ EN 2026-11-19) | Notice for a TestFlight test group in Vienna |
| 2026-11-26-nutzungsbedingungen-entwurf-de-at.md / -de-de.md (+ EN 2026-11-19) | Consumer terms for Free + Plus |
| 2026-11-12-ropa-and-policy-redline.md | Record of processing (Art. 30) draft, processor list, DPIA screening |
| 2026-11-12-fin-regulation.md | PSD2, AI Act, (investment advice — later) |
| 2026-11-12-partner-terms-register.md | What each vendor's terms allow |
| 2026-11-16-apple-512-ai-consent-and-age-rating.md | Apple's third-party-AI permission rule and what Jade must build |

## Known facts the drafts depend on (not yet true in the build)
In-app account deletion; the AI permission sheet; removal of the account-holder name from AI
categorisation; a refund branch for subscriptions. The drafts must not be published before these land.

## Before sending (Karan)
Strip the HTML comments (code anchors) from the drafts, or send them as-is if the lawyer wants the
evidence. Choose the lawyer (AT data-protection + fintech; DE counsel for the DE variant later).
