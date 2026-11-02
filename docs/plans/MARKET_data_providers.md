# Market data: which provider at launch

Written 2026-11-02. **Keep Alpha Vantage while Karan is the only user (his call). Choose before launch.** Prices come from each provider's public page on that date and move often. Nothing here is legal advice; the licence rows need the provider's written answer.

## What Jade needs

| Need | Today | Must have Europe? |
|---|---|---|
| Latest price | Alpaca, Twelve Data (US); Alpha Vantage (rest) | Yes: VWCE.DE is the core user's holding |
| 3-month daily closes | same | Yes |
| Key stats, sector | Alpha Vantage, 7-day shared cache | US at least; Europe is thin everywhere |
| Stock or fund, name | Alpha Vantage search | Yes |
| News | Alpaca | Nice to have |
| Symbol search | Twelve Data free | Yes |

## The finding that matters most

**Free tiers probably cannot ship in a commercial app, so "free" is only true until launch.**
- Twelve Data's terms bar commercial use of free-tier data (2.3(l)), and display to third parties needs a tier, a Redistribution Rights add-on or an agreement (2.2, 2.4). Paid "Internal Use" is not obviously enough either. Search uses this free tier today.
- Marketstack's free plan is non-commercial. Its paid plans list commercial use.
- Yahoo's API terms bar earning income without written permission, and yfinance says personal use.
- **Not read:** Alpha Vantage's, Alpaca's and EODHD's terms (EODHD's page returned 404).

## Candidates

| Provider, plan | Monthly | Prices, Europe | Fundamentals | Commercial display |
|---|---|---|---|---|
| Alpha Vantage free | $0 | Yes, 25 requests a day in total | Refused now; reason being confirmed | Not read |
| Alpha Vantage 75/min | $49.99 (the page also shows a $499 set, unexplained) | Yes, no daily limit | "Premium functions" not named | Not stated |
| Twelve Data Grow | $79 shown; the same page's data says $29 | Global, end of day | Yes | Add-on or agreement |
| Twelve Data Pro | $229 shown; $99 in the page data | Real-time EU | Yes | Add-on or agreement |
| EODHD All-in-one | €99.99 (€83.33 yearly) | Global end of day, 15-min delayed live | Yes | Separate B2B page, not read |
| EODHD Historian | €19.99 (€16.66 yearly) | Global end of day | No | Same |
| Marketstack Basic | $9.99 ($8.99 yearly), 10,000 requests | End of day; Xetra not confirmed | No | Listed |
| Marketstack Business | $149.99 ($127.99 yearly) | Real-time updates | Listed | Listed |
| Financial Modeling Prep | Page refused the fetch | Not checked | Not checked | Not checked |
| Finnhub | Not found | Not checked | Not checked | Not checked |

## Could AI replace the APIs?

Cheapest Claude model: Haiku 5.5, $0.10 per million input tokens. Web search: $10 per 1,000 searches, plus its tokens.

- **A model alone cannot do prices.** It has no live data, and it answers a number confidently anyway. A wrong price becomes a wrong net worth.
- **With web search it can look, at about $0.01 a search.** Per user that is poor: 10 holdings, 5 refreshes a day is about $15 a month per user (estimate). With the shared cache it is cheap: 100 symbols weekly is about $4 a month (estimate, plus tokens), daily about $30.
- **Risks:** it can pick the wrong listing or currency, or a stale page. Results differ between runs. Prices and charts would need 90 closes per symbol, a poor fit. It does not obviously solve the display licence.
- **Where it fits:** slow facts: sector, stock or fund, company description, possibly weekly key stats, with the date shown and sanity checks. These are the items where a slightly old answer is harmless.

## Recommendation

1. Now: keep Alpha Vantage.
2. Test before paying: Haiku with web search on 20 tickers, US and European, scored against known values, for the slow facts and key stats.
3. Ask Marketstack whether Basic covers Xetra and VWCE.DE and whether its commercial use covers showing prices to app users; ask EODHD the same. If Marketstack says yes, Basic plus AI for slow facts could run near $15 a month at low volume.
4. If the AI test fails, EODHD All-in-one is the simplest single provider, subject to its B2B terms.
5. Whichever wins: keep symbol search off Twelve Data's free tier in production.
