# Twelve Data Venture: terms check, 2026-12-26

Issue-spotting and drafts, not legal advice. Anything relied on goes to a real lawyer first (charter). Checked 2026-12-26. The charter and the brief do not conflict.

**Method limit.** Every page was read through a summarising fetch tool, not as raw text. Nothing below is a direct reading of the contract. Clause numbers come from that summary and must be checked against the page by Karan.

## Verdict

**Yes if.** The plan page does grant commercial display on Venture, so Venture is the right plan family. Do not rely on it as listed until Twelve Data confirms in writing three things: (1) the "additional approval" for non-US prices covers Xetra, Frankfurt and Vienna, and what it costs; (2) the cache windows Jade uses; (3) AI use. The terms are silent on (3), and the "Documentation" that 2.3(g) points to was not found. Until then D-legal-6 stands: the launch gate is not met.

## Table

| Point | What the page says | Source and clause | Read | What it means for Jade |
|---|---|---|---|---|
| Display on Venture | Business plans are "licensed for commercial use, including showing the data to customers"; Venture lists "External display data access" | twelvedata.com/pricing-business | Summary | The plan page grants display to app users |
| Redistribution | "Redistribution needs a separate agreement with Twelve Data" | pricing-business; terms 2.2(e), 2.4 | Summary | Showing prices in Jade's app is display. Sending raw data on to others is redistribution. The line is not defined; ask |
| Terms on display | 2.2(b) allows display to Authorized Users; to third parties only if a tier, add-on or agreement "expressly" allows it. 2.2(e) is the same for external display | terms 2.2(b), 2.2(e) | Summary | Whether a paying app user is an "Authorized User" is unclear. The plan page "expressly" allowing it is the likely answer, but not certain |
| Which document wins | No precedence clause. 14.5 only says the agreement "supersedes all prior agreements" | terms 14.5; "precedence" absent | Summary | Unknown. The plan page is not clearly part of the contract, so the terms probably win if they conflict. Get the plan terms confirmed in writing |
| Non-US approval | "Price data for regions outside the United States needs additional approval for commercial use" | pricing-business only. Not on /exchanges. Terms 3.1 to 3.3 on third-party data and exchange rules | Summary | No process, form, fee or deadline is stated anywhere I could read. Exchange licensing is the customer's duty (3.3(a)) and risk (3.2(g)) |
| Xetra, Frankfurt, Vienna | XETR: EOD, min business plan Venture. XFRA: EOD, Venture. XWBO: delay column "–", Venture | /exchanges row text | Summary | Listed at Venture, but EOD for Germany. Vienna delay is not stated, which is not the same as real time. AT is the first launch market, so Vienna needs a written answer |
| Plan page contradiction | Venture says "Real-time EU market data"; the table says EOD for Xetra and Frankfurt | pricing-business vs /exchanges | Summary | Confirmed as a conflict. Ask which is right. Do not market "live" German prices |
| Caching | Prohibited "beyond permitted timeframes" in the Documentation. Retention limited to the subscription, regulatory need, and provider limits | terms 2.3(g), 16.1 | Summary | No timeframes found on /docs or the support pages I read. A 15 min, 20 h or 7 day shared cache cannot be called compliant or not. Ask |
| Cache, support article | A support article reportedly says Venture permits temporary caching and stored derived data that cannot be reversed | Found by search snippet only; the article was not identified or read | Not read | Do not rely on it |
| Delete on exit | All Data deleted within 30 days of termination; certificate on request | terms 16.2 | Summary | The shared market_cache must be purgeable |
| Derived data | Allowed if it "cannot be reverse-engineered" to recreate the data; customer keeps rights | terms 2.2(c), 6.2 | Summary | Computed values may be safer to store than raw prices. Check any AI summaries stored |
| AI and machine learning | No clause on AI, machine learning, models, training or service providers. "Third party" appears in 2.3(b) (no resale or sublicence) and 14.3 | Keyword search of terms | Summary | No permission and no ban. Sending prices to a model provider could be read as providing Data to a third party under 2.3(b). Ask in writing |
| Liability | No indirect or consequential loss. Cap: fees paid in the 12 months before the claim. Carve-outs: customer indemnities, confidentiality, wilful misconduct or gross negligence | terms 10.1 to 10.3 | Summary | At $149 a month, the cap is about 12 months of fees. Jade's indemnity is uncapped |
| Indemnity | Customer indemnifies for breach, unlawful use, unauthorised redistribution, third-party-requirement non-compliance. Twelve Data indemnifies for IP claims on the platform only | terms 9.1, 9.2 | Summary | One-sided in practice. An unlicensed exchange claim lands on Jade |
| Attribution | No standalone clause; 2.2(e) and 18.2(d) mention it | terms 2.2(e), 18.2(d) | Summary | Wording not found. Ask |
| Termination | Either side: 30 days for convenience. Material breach: 30 days to cure. Immediate suspension for security, non-payment, "excessive usage", fraud | terms 12.2 to 12.5 | Summary | Prices can disappear on 30 days' notice. Needs a fallback and a lawful display of "no data" |
| Governing law | Summary quotes "courts of the Republic of Singapore" in 14.1, then good-faith talks and SIAC arbitration in Singapore in 14.2 | terms 14.1, 14.2 | Summary | Courts and arbitration conflict in the summary. Singapore forum is far from AT. Check the page |
| Signing without a company | Accepting "as an individual or on behalf of an entity". Entity signers must warrant authority. No under-18s. 5.5(b) has an "Individual customers" part, not read | terms preamble, 8.1(a), 5.5(b) | Summary | An individual can accept, so sole-trader signing seems possible. A business plan for an individual who later forms a company may need a transfer; 14.3 not read in full. Ask |
| Terms version | Page says "Last updated: November 28, 2026". Changes "effective immediately upon posting" | terms 19.1 | Summary | Twelve Data can change terms with no notice. Keep dated copies |

## Founder's note: what is wrong or soft

1. "Terms 2.2(e) want a Redistribution Rights add-on or a written agreement": right in substance, but the terms say "add-on or separate written agreement" for redistribution and external display. The plan page says redistribution needs a separate agreement. So an add-on alone may not be enough.
2. "Non-US prices need additional approval": confirmed, but only on the plan page. /exchanges has no such text, so the note's question 2 stays open.
3. "Vienna, Milan and Copenhagen show no delay": for Vienna the delay is blank ("–"), not "real time". Rephrase as "not stated".
4. Question 5 and the Alpha Vantage swap table assume cache timeframes exist. None was found.
5. The register (section 5) says "Free Tier" is barred under 2.3(l). "Free Tier" is not defined in the terms (only "Free Trial"). The ban stands but is loosely worded.
6. The note says "terms do not mention AI": confirmed. But silence is not permission; see AI row.
7. $149 and $124, 610 credits and the $1,099 tier: not re-read by me. The checkout links show a 610-credit Venture plan only.
8. Break-even uses "$149 excludes VAT" as an assumption. Still unconfirmed.

## DRAFT, NOT SENT: questions for Twelve Data (needs Karan)

We run a paid consumer mobile app in Austria, then Germany. A server fetches prices and shows them to our users, with one shared cache. We are considering the Venture plan. Please answer in writing.

1. Does Venture alone allow us to show prices to paying app users? Or do we need a redistribution add-on or a separate agreement? If the plan page and the terms differ, which applies?
2. The plan page says non-US prices need "additional approval for commercial use". What is the approval, how long does it take, and what does it cost? Please answer for Xetra (XETR), Frankfurt (XFRA) and Vienna (XWBO).
3. Is Xetra and Frankfurt data end of day or real time on Venture? What is the delay for Vienna?
4. Terms 2.3(g) refer to cache timeframes in the Documentation. What are they? May we keep one shared copy for all users for 15 minutes (quotes), 20 hours (history) and 7 days (company figures)?
5. May an AI model read prices from your data and write answers from it? May we send the data to a third-party model provider, which deletes it within 30 days by default? May we show those answers to users?
6. What attribution text do you require?
7. Can an individual with no company sign up, and can the plan move to a company later?
8. Is $149 a month with or without VAT? Is there a EUR price?

## DRAFT, NOT SENT: questions for Alpha Vantage (needs Karan)

We run a paid consumer mobile app in Austria, then Germany. A server fetches prices and company figures and shows them to our users, with a shared cache. Please answer in writing.

1. Which paid plan gives us written rights to show data to app users and cache it across users?
2. Which European exchanges and what delays are covered?
3. Does that licence cover your MCP tool when a third-party model provider calls it for us?
4. May an AI model read your data and write answers shown to users?
5. What attribution do you require?
6. Can we sign as an individual before a company exists? What is the price in EUR with VAT?

## Not verified

- Raw wording of any page; all text is from a summarising tool. Clause numbers and the 14.1/14.2 conflict need Karan's own read.
- The documented caching timeframes (not found) and the support article on Venture caching (search snippet only).
- Venture price, credits and any "additional approval" process.
- Whether Jade's use counts as display or as redistribution (Twelve Data decides).
- Clauses 3.1, 3.2, 5.5, 14.3, 18.2: not read in full.
- Alpha Vantage terms: not rechecked today; see register section 7 (2026-11-12).
- Sources: https://twelvedata.com/terms, https://twelvedata.com/pricing-business, https://twelvedata.com/exchanges, https://twelvedata.com/pricing.md, https://support.twelvedata.com/en/articles/5332349-commercial-and-personal-usage, https://support.twelvedata.com/en/articles/5615854-credits (all 2026-12-26).
