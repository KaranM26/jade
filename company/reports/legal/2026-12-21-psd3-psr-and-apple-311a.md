# PSD3 + PSR status and Apple 3.1.1(a) - 2026-12-21

Issue-spotting and a draft, not legal advice. Checked 2026-12-21. No conflict with the charter.

## Verdict for Jade
**APPROVE (no change needed now)** for launch in 2027, with two LAWYER items.
- PSD3/PSR is adopted and signed but not yet in force; nothing applies in 2027 (earliest expected application late 2028).
- Nothing I read in the Council final-compromise text of the PSR imposes a duty on an AISP's clients (like Jade) or limits consent length; the 89-day setting is Jade's own choice, not a legal ceiling.
- **LAWYER 1:** whether Jade, as a non-licensed party relaying AIS data through its own server, needs its own AISP status. Unchanged from A5/item 15 of the 2026-11-12 report. I could NOT read the PSD3 licensing text (see Not verified).
- **LAWYER 2:** read the signed OJ text (not the Council compromise) before relying on any article number below.

## Q1 Status
- Parliament adopted at second reading on **15 Dec 2026** (OEIL: PSR T10-0415/2026, PSD3 T10-0414/2026). The radar's "17 Dec" is not supported by the primary source; 14 Dec was only the indicative date.
- Council: its first-reading position was published 05 Nov 2026 (PSR 08543/1/2026; PSD3 08535/1/2026; a secondary source dates adoption 29 Oct). In second reading, Parliament approving that position completes adoption, so no further Council vote. Both acts show "final act signed 16/12/2026".
- OJ: **not listed** as of today. PSD3's OEIL stage label still says "Awaiting Council decision, 2nd reading", which contradicts its own events table (stale page).
- Entry into force: 20th day after OJ publication (Art 297(2) TFEU default; secondary sources say the acts use this). Application: PSR 21 months after entry into force, same date for PSD3 transposition (secondary; I did not read the final article); verification-of-payee 27 months (Council text recital 143, primary-ish). **Expected, not fixed:** if published January 2027, application about Q4 2028.

## Q2 Does the text change anything for Jade
Source: Council final compromise text ST 8221/26 (17 Apr 2026). Article numbers may shift after legal-linguistic review; the OJ text is not read.
- (a) AISP status: the PSR is conduct rules; licensing sits in PSD3, which I did not read. Art 87 (outsourcing agreement) only covers a technical service provider that provides and verifies SCA elements for the payer's PSP. It does not turn a data-relaying app into a licensee. No new rule on AISPs serving businesses found. Open: LAWYER 1.
- (b) SCA: **Art 86(3)** bank applies SCA only at the AISP's first access, unless reasonable grounds to suspect fraud. **Art 86(4)** the AISP applies SCA when the user accesses data at least 180 days after SCA was last applied, using its own or the bank's SCA. So re-authentication stays but sits with the AISP (Enable Banking), at 180 days. Wording "at least 180 days" is ambiguous; lawyer to read it.
- (c) Consent: **Art 43** bank dashboard showing AISP name, account, purpose, validity period and grant date, data categories, access dates (43(2)(a)); withdraw one or all providers free (b); re-establish within 48 h (c); 2-year record (d). **Art 43(2b)** on withdrawal the AISP stops using and deletes the data without undue delay, not before 48 h, unless the user explicitly chooses to keep it. **Art 43(3b)/(4)** the AISP must pass consent details and changes to the bank without undue delay. No consent-length limit found. These duties fall on the AISP; whether the relaying app must mirror the delete-on-withdrawal (Art 43(2b)) is a LAWYER question and a Jade design point (a withdrawn consent should wipe synced data).

## Deadlines
| What | Date | Touches Jade pre-2027? |
|---|---|---|
| OJ publication | expected Q1 2027 (expected, unconfirmed) | No |
| Entry into force | OJ + 20 days | No |
| PSR / PSD3 transposition | entry into force + 21 months (secondary), about late 2028 | No |
| Verification of payee | + 27 months | No |
| EBA SCA technical standards | within 12 months of entry into force (Stibbe, secondary) | No |
| Current PSD2 rules | keep applying until then | Yes, unchanged |

## What would change in the 89-day consent
Nothing is forced. 89 days is Jade's own value (bank/index.ts:104); Enable Banking's default is 180 days. After application, 180-day AISP re-authentication (Art 86(4)) would allow up to 180. Do not change it on this evidence: the current-regime reason for 89 (RTS Art 10/10a) was not re-verified here. Decide with the lawyer and Enable Banking.

## Apple 3.1.1(a)
- Guidelines page reads "Last Updated: October 16, 2026" (primary, 2026-12-21). Radar date confirmed.
- 3.1.1(a): developers may apply for entitlements to link to a permitted destination to buy digital content. No entitlement is needed for buttons, links or calls to action in US-storefront apps. Elsewhere, outside entitlement regions, no external links.
- Jade selling Plus via IAP: **no obligation** is imposed; IAP stays valid. **Options:** US storefront can link out without entitlement. EU: Apple's DMA page (undated; says terms effective 1 Oct 2026) allows alternative payment or out-of-app link offers, with commissions listed there (IAP 26%, link-out 15%, reduced 15%/10%) and a 12-month commitment to keep any options. Fees and the 12-month commitment are a CFO and Karan decision; signing terms is on the approval list. LAWYER for the DMA terms before accepting.

## Claims
| Claim | Source | Read | Type |
|---|---|---|---|
| PSR Parliament 2nd reading 15/12/2026, signed 16/12/2026, OJ not listed | https://oeil.europarl.europa.eu/oeil/en/procedure-file?reference=2023/0210(COD) | 2026-12-21 | primary |
| PSD3 same dates; stage label stale | https://oeil.europarl.europa.eu/oeil/en/procedure-file?reference=2023/0209(COD) | 2026-12-21 | primary |
| Art 43, 86(3)-(4), 87; recital 143 (27 months VoP) | https://data.consilium.europa.eu/doc/document/ST-8221-2026-INIT/en/pdf | 2026-12-21 | primary (compromise text, not OJ) |
| 15 Dec adoption, entry into force 20 days after OJ, 21 and 27 months | https://www.stibbe.com/publications-and-insights/what-changes-now-that-the-european-parliament-has-adopted-psd3-and-the | 2026-12-21 | secondary |
| 21/27 months, Art 297 TFEU default | https://gencompl.ai/news/psd3-psr-official-journal-status (status as of 2026-10-14) | 2026-12-21 | secondary |
| Council position 29 Oct 2026 | WebSearch snippet via tracker (not opened) | 2026-12-21 | secondary, weak |
| Guidelines last updated 16 Oct 2026; 3.1.1(a) text | https://developer.apple.com/app-store/review/guidelines/ | 2026-12-21 | primary |
| EU alternative terms and fees | https://developer.apple.com/support/dma-and-apps-in-the-eu/ | 2026-12-21 | primary (undated page) |

## Not verified
- The signed act and OJ text (not published); article numbers may change.
- PSD3 licensing text, definitions of AISP and any registration or "agent" route; Art 3 definitions.
- The 21-month figure in the final act's entry-into-force article (secondary only).
- Parliament press room release; EUR-Lex.
- Current RTS 2018/389 Art 10/10a text and why 89 was chosen.
- Which storefronts besides US and EU get the external-link entitlement; whether 3.1.1(a) changed on 16 Oct versus earlier (I did not diff).
- Enable Banking's contractual stance on relaying data through Jade's server.
