# Friends pilot, full app (D-founder-14/15): Legal review

2026-12-14 · General Counsel · **Issue-spotting, not legal advice.** Reviewed: CHECKLIST.md §7 and friend
message v2; the iOS consent copy (`AiConsentUI.swift`), `StockDetail.readPayload`, `MarketAPI.swift`.
Code read 2026-12-14.

## Verdict: **APPROVE IF** the five items below are in place before the first invite.

The sheets are now good enough for signed-in friends. Fixes 1–3 are in, and the Ask line names web search
and Alpha Vantage, which lifts the Plus/Max BLOCK for the pilot; D-legal-6 still stands for a public launch.
The sixth sheet ("Stock reads and Discover") **APPROVE**: it matches `readPayload` (symbol, price, 3-month move,
fundamentals, ≤8 headlines, and for a holding the buy month, the price paid and the move since). The iOS
app does not call `analyze-portfolio` (Pulse was replaced), so "how many shares you hold … are not sent" holds on iOS.
Android must match it before parity.

## Minimum before the first invite
1. **A short notice: yes, required.** Once friends sign in, data reaches Supabase, Anthropic and the
   market-data providers, so GDPR Art. 13 applies. Friend message v2 alone does not cover who is responsible,
   why, the US transfers, how long, or the right to complain. Draft filled for an individual:
   `2026-12-14-friends-pilot-notice-en.md`. Karan fills in five brackets.
2. **Controller wording for an individual: it works.** "[Full name], an independent developer in [city], Austria", plus a
   contact email. Art. 13 needs identity and contact details. A home address is not required in the
   notice; use a dedicated pilot email, not a personal one. Do not rely on the GDPR "household" exemption: this is
   product testing, not private life.
3. **Deletion by hand: fine for the pilot, but deleting the auth user is not enough.** No other table has an FK
   cascade (known, D-legal-4). On request, Karan deletes: the user in Authentication, **plus** their rows in
   `entitlements`, `usage_counters` and `bank_sessions` (call `forget_session` first if a sandbox bank is
   linked). `merchant_votes` holds only a salted hash; say so if asked. Message line 6 should read: "Tell me and I'll
   delete your account and everything about you on my server. What was already sent to the AI provider follows its terms."
4. **Banks: sandbox only.** No Enable Banking contract (L2), so real accounts must not be linked. If the `bank` secrets
   still point at the production app, line 3 of the message ("test banks I've set up") is not true. Either switch the
   secrets (Karan's own real links stop) or drop the bank line for friends.
5. **Stock reads / Discover:** add to the message: "Stock reads and Discover are experiments, not investment advice.
   Don't trade on them." The advice-boundary risk is low for a free, private pilot, but Discover's wording ("a
   cheaper way to get similar exposure", `discover/index.ts:69`) is the reason D-legal-3 held it from launch.

**Good to do this week, not blocking for a handful of friends:**
- Check that Supabase's DPA and Anthropic's commercial terms (which include its DPA) are accepted on Karan's
  accounts (Art. 28, L8).
- The free market-data test keys bar commercial use, which is fine while nothing is paid (D-legal-2 returns before any paid tier).
- Keep friends 18+.
- Comping Max is not "compensation" in Apple's 2.2 sense as Legal reads it: it is the product under test, not a reward.
  Unverified, but internal testing has no review either way.
