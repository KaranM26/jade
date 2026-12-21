# Market-data price: Twelve Data Venture (2026-12-21)

Found by Karan (business plan page, 21 Dec). Pages read the same day through a summarising fetch tool: twelvedata.com/pricing-business, /exchanges?level=venture, /terms, credits support article. Not a contract reading; nothing was bought or sent.

**Price:** $149/month, or $124/month billed yearly. 610 API credits a MINUTE, no daily limit, 500 WebSocket credits. Next plan: $1,099/month. No user limit found.

**For:** the plan page says business plans may show data to users of your app. The free and personal plans may not.

**Open, to ask Twelve Data:**
1. The plan page allows showing data in an app; terms 2.2(e) want a Redistribution Rights add-on or a written agreement. Which applies to a paid consumer app?
2. Non-US prices need "additional approval for commercial use". What approval, and what does it cost?
3. The plan says "Real-time EU market data"; its own exchange table lists Xetra, Frankfurt, Stuttgart, Paris, Amsterdam and London as end of day. Which is right? Vienna, Milan and Copenhagen show no delay. SIX, Ljubljana, Tradegate and gettex are not listed. US rows say "Data add-on".
4. May an AI read the data and write answers from it? The terms do not mention AI.
5. How long may prices be cached and shared across users (terms 2.3(g))?

**Break-even** (Finance's model of 12-21, typical use, AT VAT, Apple 15%, EUR 1 = USD 1, one bank account per payer, no exchange fees or add-ons):

| | No licence | $149 monthly | $124 yearly billing |
|---|---|---|---|
| Plus 4.99/mo only | 187 | 239 | 230 |
| Plus 39.99/yr only | 316 | 404 | 390 |
| 25% on Max 8.99 | 159 | 203 | 196 |

Method: (533.25 + licence) / contribution (2.86 Plus monthly, 1.69 Plus yearly, 3.37 mix). Max upgrades that pay for the licence alone: 149 / 2.02 = 74 (91 if Apple takes 26%).

With Max hidden and the Alpha Vantage tool off, launch needs no licence and Plus-only break-even stays 187. The page read does not say whether $149 includes VAT; treated as excluding it. Two cells corrected after Finance's check (rounding).

**Code:** prices and charts are Max-only. Ask's research mode (Plus) uses Alpha Vantage, not Twelve Data, so this plan does not license it: switch the tool off for launch, or rebuild it on Twelve Data.

## Dropping Alpha Vantage for Twelve Data (Karan's idea, 21 Dec; not decided)

Karan: "I was honestly thinking of getting rid of Alpha Vantage altogether and just using twelvedata as it covers the markets". Read from the code and Twelve Data's public docs; nothing tested.

| Alpha Vantage does today | On Twelve Data Venture |
|---|---|
| European prices and charts | `/quote`, `/time_series`, 1 credit a symbol. Listed: 8 German exchanges (end of day), Vienna and Copenhagen (delay not stated). Not listed: Ljubljana, Switzerland |
| Company figures (P/E, market cap, yield, sector) | `/statistics` (50 credits) + `/profile` (10): about 10 companies a minute; the app caches 7 days. Non-US coverage not stated |
| Telling a fund from a share | Needs a replacement; not checked |
| Tool in Ask and in the old portfolio report | Their hosted tool uses a browser sign-in, not a key, so it is no straight swap. Web search in Ask stays |

ETF costs and holdings are Enterprise only ($1,099/mo). News comes from Alpaca, not Alpha Vantage; no news endpoint seen at Twelve Data, only press releases. Alpaca's display licence is also unconfirmed (Legal register §6).

**Order:** the free Twelve Data plan is US only, so removing Alpha Vantage before Venture is bought leaves testers without European prices. Take it out of Ask first, the rest when Venture starts.
