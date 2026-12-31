# legal — state

_Last cycle 2026-12-31 (weekly). Re-onboarded 2026-12-20 after the repo move to ~/Developer/jade (session in registry.json; state checked against decisions.md to D-founder-36: nothing new for Legal since 12-17 except the gap below). Before that 2026-11-26; 2026-12-17 SKIPPED (weekly usage 95%, Finance rule ≥75%). Everything here is **issue-spotting and drafts, not legal advice**.
No company for now: Karan is controller as an individual developer (D-founder-14); entity deferred. Launch scope = Free + Plus (D-gtm-1)._

## Mandate
Keep Jade lawful in AT/DE/SI/DK and its promises true: RoPA + DPIA, policy/terms in sync with
code, partner-terms register, review public claims + investing features, LAWYER list.

## Done (company/reports/legal/)
- 11-12: RoPA + policy redline · fin-regulation (PSD2, advice line, AI Act) · partner-terms register.
- 11-13: GTM claims review (C1–C25, gates). 11-16: Apple 5.1.2(i) + age rating (date fixed 11-19; addendum 11-26 = AI calls that fire without a tap).
- 11-19: EN privacy policy (revised 11-26), EN tester notice, EN Plus terms.
- **11-26:** DE-AT + DE-DE privacy policy, DE tester notice, DE-AT + DE-DE terms;
  `2026-11-26-lawyer-package-cover.md` — cover memo for Karan to send (NOT sent).
- 12-17: policy §5.8 (EN/DE-AT/DE-DE) lists shared categories per D-security-15; pilot notice bank line rewritten for D-founder-17 (production bank, real data). E10 sharing-off-by-default: Legal agrees.
- 12-14: drafts for Karan: Flow 15 setup data line (EN/DE) + age-rating answers (likely 4+; 18+ via override only, D-founder-6) → `2026-12-14-setup-data-line-and-age-rating-drafts.md`.
- 12-14: friends pilot full app (APPROVE IF: notice `2026-12-14-friends-pilot-notice-en.md`, deletion by hand incl. all tables, sandbox banks only, not-advice line).
- 12-14: D-legal-5 iOS copy as claims (gate meets 5.1.2(i); 4 APPROVE IF fixes; BLOCK for Plus until D-legal-6).
- 12-13: TestFlight friends review (no sign-in round: APPROVE IF 3 message fixes; export compliance = exempt, plist NO).
- 11-27: GTM listings v2 + Vienna cohort kit review (R1–R30 verdicts; G1/G3 fixes; EN notice now names recap check-in).

## LAWYER before launch (launch scope)
L1 entity + country (store-blocking) · L2 Enable Banking AIS cover (only if bank sync in launch) — incl. EB Terms "Restriction of Use" (enablebanking.com/terms rendered empty 12-20) and the PSD3 licensing text (not read 12-21; does an app relaying a licensed AISP's data need its own status?) ·
L4 policy + RoPA + DPIA (required) · L5 consumer terms (withdrawal: § 356 Abs. 5 BGB = services,
Abs. 6 = digital content; FAGG § 18; KSchG § 6 liability) · L6 AI Act 50(1)/(2) · L7 Impressum +
DSA trader declaration · L8 US transfers · L9 EAA scope · L11 trademark "Jade" ·
L12 export control (BIS self-classification report?; France/ANSSI before store launch).
Max release (later): L3 advice line (Discover held, D-legal-3), L10 market-data licences (D-legal-2).

- 12-20: Finance review, EB production pilot billing → APPROVE IF (no evidence of a charge, free not stated; no commitment; restricted mode; rules-of-use edge = L2; Finance confirmed quote PDF has no activation-billing clause; EB Terms "Restriction of Use" still unread → add to L2) → `2026-12-20-eb-production-pilot-billing.md`. Closed with Finance.
- 12-21: Radar review, PSD3/PSR + Apple 3.1.1(a) → APPROVE (EP 2nd reading 15 Dec, signed 16 Dec, not in OJ; applies ~late 2028; no duty on AISP clients, 89d consent stays; AISP-status = L2 unchanged; Apple: IAP fine, link-out/alt payment = signing terms = Karan) → `2026-12-21-psd3-psr-and-apple-311a.md`. Replied to Radar.
- 12-21: Design review, broker import (D-founder-38, planning) → APPROVE IF 5 wording conditions (tax line, "Paid for these", dividends before/after tax, return note, "up the most") → `2026-12-21-broker-import-review.md`. If built: add the broker-file line to the three policies.
- 12-21: Design review, web deletion page (D-founder-5) → APPROVE IF (one month not 30 days; reply before deleting; no payment-records line; no "anonymous"; Impressum link; manual procedure + Apple relay sender first) → `2026-12-21-web-delete-page-review.md`. Next cycle: align the three policies (deletion within one month; A5 proposed as drop; stale "function not yet built" note).

## Weekly 2026-12-26 (usage 2%)
- **DPIA draft** (L4) → `2026-12-26-dpia-draft.md`. Required: yes. Prior consultation: probably not, lawyer decides. Two code findings CONFIRMED by Security and fixed on claude/co-security-d64bd1 @ 033c5705, NOT deployed (Karan): `bank` never checked an account belongs to the caller (high); Disconnect left the bank's consent open (medium). R1/R9 stay open until deploy; then update DPIA, policy 5.6 and pilot notice. **D-legal-8 waits on Karan:** pause new friend bank connections until deployed (Legal: yes). Web deletion page blocked until Security builds an operator `delete-account`.
- **Three privacy policies** updated: voice (D-founder-20, gap closed), deletion, payment records dropped, Alpha Vantage conditional. Pilot notice EN corrected (disconnect, shop list, deletion); if the old one was sent, friends need the new lines.
- **Twelve Data** → `2026-12-26-twelve-data-terms-check.md`: Venture yes if three written answers. Register sections 5 and 7 point to its draft questions (not sent).

## Weekly 2026-12-31 (usage 37%)
- **One page for Karan** (Founder objective 4) → `2026-12-31-privacy-page-what-karan-supplies.md`: 5 answers unblock a corrected friends' version (yes + route, name/email, Anthropic terms, Supabase DPA, what friends had so far); 6 more only for public launch. Legal: friends can get the corrected text before the lawyer, under four conditions.
- Read from the Supabase account 12-31: database region eu-central-1 (Frankfurt), plan Free (no automatic backups, 1-day logs per supabase.com/pricing). Functions run nearest the user, not pinned (Supabase docs). Closes the region lookup; put it in policy A3/section 8, RoPA and DPIA next pass.
- For Engineering: the "read stocks with AI" sheet says "what you paid" is sent; `Portfolio.since` sends only month, months held, % and date basis. Over-states, not urgent.
- Not done this cycle: second policy pass, L7, lawyer cover (below).

## Waiting on whom
- **Karan:** D-legal-5 BUILT on iOS 12-13 (Android pending, G13 needs both); D-legal-6 (Alpha Vantage MCP off for Plus at launch);
  sending the lawyer package; choosing the lawyer. One lookup: Enable Banking in FIN-FSA/EBA
  registers. Items 1-5 of the 12-31 page.
- **Engineering:** iOS suggest-treat fallback when Apple's model is unavailable; Android treat card
  hidden on "Not now"; one verdict formula for R5/R30 (listing vs Budget page); PDF parse free or metered; iOS parse-statement `.task` preload; `§ 312k BGB` cancel button (DE annex
  recommends one, BGH 21.10.2026 I ZR 243/25 via secondary source — unverified).
- **Security/Engineering:** RevenueCat refund branch (terms 6.6(e)); `account_holder` removal deployed;
  delete-account flow (D-legal-4 / D-security-13).
- Publish-blockers in every draft: the items above + D-legal-5. No draft is publishable yet.

## Risk Karan accepted
D-founder-17: friends' REAL bank data via the production Enable Banking app with no contract (L2). Legal's
sandbox condition overridden; the pilot notice now says so.

## Next step
Next Thu, in order: (0) if Karan has answered items 1-5 of the 12-31 page, write the final friends' text (EN, DE if asked). (1) second policy pass from DPIA section 6: name masking, automatic merchant lookup, retention periods no code enforces, Anthropic retention wording, display name + Apple sign-in, Frankfurter, CSV export, RevenueCat "when subscriptions launch", remittance text; same facts into the RoPA; DE tester notice to match EN. (2) L7 Impressum + trader-declaration text for an individual developer (home address and phone become public: flag before he declares). (3) Lawyer package cover: add the DPIA, EB "Restriction of Use" and PSD3 licensing text.
Karan submits the Apple age-rating answers by 2027-01-12. When a lawyer answers, fold it into the drafts.
