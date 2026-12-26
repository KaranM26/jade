# Selling Jade as a sole trader: tax and social-insurance issues for a Steuerberater · 2026-12-26

**I am not a licensed Steuerberater. This is issue-spotting to prepare an adviser meeting, not advice, and nothing here may be relied on (charter: approval list).** Sources read 2026-12-26 unless stated. "Unverified" = not read on an official page by me. Case worked: Austrian tax resident, no company (D-founder-14). Residence and any job are NOT on file; marked "if DE" or "if job" where it changes.

## Figures: confirmed or corrected

| Figure | Result | Source |
|---|---|---|
| Bands 13,539 / 21,992 / 36,458 / 70,365 / 104,859 at 20/30/40/48/50 % (55 % above EUR 1m to 2029) | **Confirmed 2026** | wko.at/steuern/einkommen-koerperschaft-2026 (fetched) |
| GSVG 18.5 + 6.8 + 1.53 %, min base 551.10/month, accident 12.95/month | **Confirmed 2026** (minimum total 160.81/month: PV 101.95, KV 37.48, SV 8.43, UV 12.95) | wko.at/sozialversicherung/gewerbliche-sozialversicherungsbeitraege-ausmass (Stand 01.01.2026) |
| Basic profit allowance 15 % up to 33,000 profit | **Confirmed by search results only** (WKO OÖ, Sparkasse); WKO page not opened. Note: the investment-linked part drops securities from 2027 (finanz.at), irrelevant at small profit | wko.at/ooe/steuern/der-gewinnfreibetrag |
| Versicherungsgrenze Neue Selbständige 2026 | **EUR 6,613.20 a year** (= 12 x 551.10) | wko.at/sozialversicherung/neue-selbstaendige (Stand 01.01.2026); BMF "Anmerkungen zur Sozialversicherungspflicht" |
| Income tax 2027 | Reported: 13,846 / 22,491 / 37,285 / 71,960 / 107,236 (+2.27 %). Regulation BGBl. II 260/2026 of 31 Aug 2026 exists, but I could not read its text; figures are from ORF, 2026-09-01 (orf.at/stories/3440836). **Secondary: verify on usp.gv.at/BMF** | |
| SV 2027 | KPMG (Oct 2026): Geringfügigkeitsgrenze 551.10 "unchanged", **expected, not yet in the BGBl.** (odd for an indexed value; check). **2027 Versicherungsgrenze, GSVG minimum base, accident amount: not found.** If the limit follows the Geringfügigkeitsgrenze it stays 6,613.20: unverified | kpmg.com/at/de/media/newsletter/tax-news/2026/10/tn-kmu-sozialversicherungswerte-2027.html |

The price check's SV estimate (EUR 160.81 minimum) reconciles with these figures. Its 2026 inputs hold.

## 1. Registering the activity
- Software development is a **free trade** (freies Gewerbe, no qualification): wording "Dienstleistungen in der automatischen Datenverarbeitung und Informationstechnik"; registered with the Gewerbebehörde via WKO service; starts on registration; WKO membership and Grundumlage follow (wko.at/oe/gruendung/gewerberecht, AMS, read today). **Open: whether selling one's own app is a Gewerbe at all, or "Neue Selbständige" (no Gewerbe; SVS notice within one month, else the SVS may assume a full year).** Answer decides the SV route in 3.
- Also: Finanzamt start notice (Fragebogen, via FinanzOnline; usp.gv.at/gruendung, not read in detail). Register **before** the first sale. Apple tax forms and the developer-account legal entity address also depend on it.
- If DE: Gewerbeanmeldung at the municipality plus Fragebogen zur steuerlichen Erfassung (unverified, from general knowledge).

## 2. VAT
- **Apple's role:** Apple's page (developer.apple.com/help/app-store-connect/making-payments-to-apple/understanding-taxes) does not say. Press and PwC report CJEU C-101/24 (Xyrality, 9 Oct 2025): the store acts as commissionaire, so the developer is deemed to supply the app **to the store**, located where the store is established (Ireland), not to the consumer (pwc.nl, via search summary, unverified). Apple names Apple Distribution International Ltd (Cork) for developers outside its own regions.
- **So the developer's own supply is to Apple, a B2B service with place of supply abroad.** Whether it counts to the EUR 55,000 limit: USP counts only "im Inland steuerbare" supplies and excludes incoming reverse-charge supplies (usp.gv.at, Kleinunternehmen, Stand 01.01.2026). A supply located in Ireland probably does not count, but **I found no source saying so. Ask.** Also ask whether the Austrian exemption even applies to an Irish-located supply, and what the EU-wide EUR 100,000 test means for Apple payouts.
- **Limit and mechanics (usp.gv.at, Stand 01.01.2026):** EUR 55,000, 10 % tolerance in the year it is passed, none the next year; no input VAT deduction; waiver (Verzicht, written to Finanzamt, form U12) binds **5 years**; UID only on need for EU B2B (form U15).
- **UID and EU sales listing (Zusammenfassende Meldung):** USP is silent on the ZM. Likely needed for B2B services to Apple in Ireland: **unverified**.
- **Reverse charge, Anthropic (US), Supabase, Enable Banking (Finland):** services received from abroad. USP says they do not count to the limit. **CFO addition: WKO does say a Kleinunternehmer must report and pay this tax and cannot deduct it** (wko.at/steuern/kleinunternehmerregelung-umsatzsteuer, Stand 01.06.2026, read through a fetch tool 2026-12-21). So the price check's EUR 105/month stands on that page, if the exemption is used; the adviser should confirm it per supplier.
- **Opting out:** regular taxation would allow input VAT back on all three suppliers and on the Apple EUR 99 (if charged), while sales to Apple carry no Austrian VAT. That may make waiving cheaper than the exemption, but costs a yearly VAT return and a 5-year bind. A hypothesis for the adviser, not a finding.
- If DE: Kleinunternehmer limits differ (EUR 25,000 / 100,000 since 2025, unverified).

## 3. Social insurance
- Neue Selbständige: insured only if **Einkünfte** (profit, not turnover) exceed EUR 6,613.20 in 2026; that is also the lowest contribution base; voluntary opt-in before an assessment exists; late notice brings a 9.3 % surcharge (wko.at/sozialversicherung/neue-selbstaendige). **2027: not found** (table above).
- Someone with a Gewerbe is GSVG-insured differently; a "Kleinunternehmer" exception from compulsory insurance appears in a WKO Wien presentation (undated, via search): the exact turnover and profit tests are **unverified**.
- Beside a job: Mehrfachversicherung; SVS settles any excess over the combined Höchstbeitragsgrundlage by itself (WKO, via search; 2026 GSVG maximum 8,085/month). Whether the job changes the exception: **unverified**.
- If DE or abroad: EU coordination (which state insures) decides everything; not researched.

## 4. Costs before the first revenue
Apple EUR 99 and AI bills are plausibly pre-start operating expenses (vorweggenommene Betriebsausgaben) if the activity is later carried out; with the VAT exemption they are gross (20 % included). Risks: no revenue for years can be read as hobby (Liebhaberei); losses against a job's income; loss carry-forward for a cash-basis taxpayer. **All unverified: no source read.**

## 5. Personal liability (question only)
A sole trader answers with all private assets. For a finance app that handles bank data and answers money questions, ask what a claim could look like, whether professional/cyber insurance is available, and whether that changes the "no company" call (D-founder-14).

## Questions for the adviser
1. Is selling Jade a Gewerbe or Neue Selbständigkeit, and when must it be registered, with whom (Gewerbebehörde, Finanzamt, SVS)?
2. Under the commissionaire model, is my supply to Apple (Ireland) outside Austrian VAT, and does it count to the EUR 55,000 limit and the EU EUR 100,000 test?
3. Do I need a UID, ZM filings, and reverse-charge returns for Anthropic, Supabase and Enable Banking, and what do they cost in the exemption?
4. Is waiving the exemption (5-year bind) cheaper, given input VAT on those suppliers?
5. What are the 2027 Versicherungsgrenze, GSVG minimum base and accident amount, and what exactly is the small-profit exemption (tests, deadline) for a Gewerbe and for Neue Selbständige?
6. How does a job change the SV result, and the income tax at the job's marginal rate?
7. Can pre-launch costs (Apple EUR 99, AI bills) be deducted, from when, and what is the Liebhaberei risk?
8. What changes if I am resident in Germany or move?
9. Is liability for a finance app a reason to incorporate or insure, and in which country?
10. Which taxes does Apple's payout to me involve (withholding, tax forms in App Store Connect)?
