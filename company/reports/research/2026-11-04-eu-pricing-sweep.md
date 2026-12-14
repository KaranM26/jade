# EU pricing and bank-coverage sweep (checked 2026-11-04)

Scope: resolves the UNVERIFIED cells in `product/research/competitors-2026-10.md` section 2 for bunq, Emma, Wallet, Toshl, Lunch Money and YNAB. Every row was checked against the live page on 2026-11-04 unless the Date column says otherwise. Charter: no conflicts with this brief. Nothing outside `company/reports/research/` was touched.

| App | Resolved fact | Source URL | Date | Confidence |
|---|---|---|---|---|
| bunq | Monthly EUR: Free €0, Core €3.99, Pro €9.99, Elite €18.99 | https://www.bunq.com/en-es/personal-account/banking-features/invoice-scanning | published 2026-11-03 | medium-high (product page; bunq.com/pricing lists plan names only) |
| bunq | Plan names Free / Core / Pro / Elite confirmed on the official pricing page | https://www.bunq.com/pricing | "Last Updated" 2026-10-15 | high |
| bunq | Yearly prices: UNVERIFIED. The price sheet PDF linked from bunq.com/pricing (static.bunq.com/website/documents/bunq-information-sheet-pricing-en-eu.pdf) was not opened in this run; the www.bunq.com copy returned 404 | https://www.bunq.com/pricing | 2026-10-15 | UNVERIFIED |
| bunq | Finn: described as fully conversational (2024). No 2026 page says which plan includes Finn; plan descriptions do not mention it | https://fintech.global/2024/05/14/bunqs-genai-assistant-finn-is-now-fully-conversational/ | 2024-05-14 | high for 2024, UNVERIFIED for 2026 gating |
| bunq | Finn rolled out to all users at launch (replacing search) | https://www.dutchitchannel.nl/news/417736/bunq-lanceert-generatieve-ai-assistent-finn | 2024-01-03 | medium |
| Emma | Only GBP, CAD and USD prices are shown. No EUR price anywhere. Plus £4.99/mo or £41.99/yr; Pro £9.99 or £83.99; Ultimate £14.99 or £124.99 | https://help.emma-app.com/en/article/how-much-does-emma-pro-cost-1ywhulq | "Updated on 15/09/2026" | high (matches the repo table) |
| Emma | EUR pricing: UNVERIFIED (no source shows it; the official help points to in-app chat) | https://help.emma-app.com/en/article/how-much-does-emma-pro-cost-1ywhulq | 2026-09-15 | UNVERIFIED |
| Emma | DE/AT bank coverage: no evidence of any. Last staff reply on EU banks (Sept 2021) gave no ETA; a 2026 help page flags UK-only features with a UK marker | https://community.emma-app.com/t/support-for-european-banks/627 and https://help.emma-app.com/en/category/emma-upgrades-1y06pdm/ | last staff reply 2021-09-20; help page © 2026 | high that nothing was announced; current status UNVERIFIED |
| Emma | Conflict: a search snippet says Pro price "varies by country". The fetched article says nothing of the kind. Treat as UNVERIFIED | https://help.emma-app.com/en/category/emma-upgrades-1y06pdm/ | 2026 | low |
| Wallet (BB) | Official Premium price: UNVERIFIED. budgetbakers.com/pricing and budgetbakers.com/wallet both returned 404; the support article returned 403 | https://budgetbakers.com/pricing/ | checked 2026-11-04 | UNVERIFIED |
| Wallet (BB) | DE App Store copy: monthly €1.99 ex-VAT, yearly €14.99. The in-app purchase list shows €5.99, €17.99, €29.99, €49.99 (lifetime), €59.99 (3-year). The two do not reconcile, so no price is confirmed | https://apps.apple.com/de/app/id1032467659 | version 5.7.5, "15 Okt." (year not shown) | low |
| Wallet (BB) | Repo figure "~€2–4.5/mo" is not supported by the DE store copy (€1.99). €4.49 is a third-party estimate only | https://europeanpurpose.com/tool/wallet-by-budgetbakers | undated | flag: the repo number should read "€1.99 or €5.99 per month, UNVERIFIED" |
| Toshl | Automatic bank sync is on the Medici tier only. Free and Pro are manual entry. Prices are not on the page | https://toshl.com/pricing/ | checked 2026-11-04 | medium |
| Toshl | EU bank sync: YES in principle. The site says all EU banks must offer APIs; automatic sync depends on each bank's API. No DE or AT bank is named (the list did not render) | https://toshl.com/bank-connections/ | checked 2026-11-04 | medium |
| Toshl | DE/IT/ES connections were added, but the source is a 2018 post. It is stale, so do not rely on it for current coverage | https://toshl.com/blog/toshl-medici-expands-with-3000-new-bank-connections-around-the-world/ | 2018-12-23 | low for current state |
| Lunch Money | USD $10/mo or $100/yr. The page says prices are in USD, with a separate CAD/EUR link (not opened). Existing subscribers have a locked price | https://lunchmoney.app/pricing | undated; checked 2026-11-04 | medium-high |
| Lunch Money | Conflict: a third-party review (search snippet only, not fetched) says the annual minimum is $60 from 2026-03-15. The official page shows $100. Treat as UNVERIFIED | https://getfinny.app/blog/lunch-money-review-2026 | 2026 | low |
| Lunch Money | EU coverage via Plaid, listing Austria and Germany among about 18 countries. UK is not listed. Coverage is "some or most" institutions. Other EU banks need paid add-ons (Lunch Flow, Synci); their prices are UNVERIFIED | https://support.lunchmoney.app/guides/automatic-imports | undated; checked 2026-11-04 | medium |
| YNAB | Direct import countries include Austria and Germany, plus 16 other countries; "at least one bank" per country. Provider named as Plaid. Bank list not published | https://support.ynab.com/en_us/direct-import-in-europe-Syae1z_A9.md | last updated 2026-10-05 | high for countries, low for specific banks |
| YNAB | Pricing: $14.99/mo, or $109/yr ($9.08/mo billed annually), USD only. 34 days free, no card. Imports "select US, Canadian, UK, and EU Banks" | https://www.ynab.com/pricing | © 2026, no effective date; checked 2026-11-04 | high |
| YNAB | Conflict: a 2026 third-party review (Freenance) says there is no native PSD2 sync for much of the EU. The official page wins for now; the review is marketing | https://freenance.io/products/ynab-review-2026-budgeting-app-worth-it-european-investors/ | 2026 | low |

## Discrepancies to fix in the repo

1. `product/research/competitors-2026-10.md` section 2: Wallet "~€2–4.5/mo" should be marked UNVERIFIED with the €1.99 DE store figure noted.
2. Lunch Money pricing is no longer "blocked (403)". The page loaded, so the pricing row can be upgraded to $10/mo and $100/yr USD.
3. Emma "EU sync UNVERIFIED" can be upgraded to "no DE/AT coverage found; no ETA since 2021".
4. bunq 2026 monthly prices can be upgraded to the Oct/Nov 2026 official figures. Yearly prices stay UNVERIFIED.

## Still UNVERIFIED after this sweep

- bunq yearly prices and Finn's plan gating in 2026.
- Emma EUR pricing, and any DE/AT bank list.
- Wallet official Premium price (no official page reachable).
- Toshl current EU bank list (DE/AT banks named).
- Lunch Money EUR price and Synci/Lunch Flow prices.
- YNAB specific EU banks (the country list is official; bank-level is not published).
