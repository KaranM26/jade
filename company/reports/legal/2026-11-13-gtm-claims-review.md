# Legal review: GTM store listings (C1–C25) and launch gates (G1–G12)

2026-11-13 · General Counsel (lead, no staff) · **Issue-spotting, not legal advice.**
Reviewed: `company/reports/gtm/2026-11-13-store-listings.md`, `.../2026-11-13-launch-plan.md`.
Basis: legal reports of 2026-11-12, Security verdicts of 2026-11-12, code read 2026-11-12.
Native code could not be re-grepped today (iCloud-evicted files time out), so every "IF verified"
below is Engineering's to confirm against the build, not Legal's.

Test applied to each claim: is it literally true of what ships, and would an average consumer
read it as more than it is (misleading-practice rules under the UCP Directive 2005/29/EC as
implemented in AT UWG and DE UWG — general knowledge, verify)?

## Verdicts

| ID | Verdict | Condition / change |
|---|---|---|
| C1 | APPROVE | — |
| C2 | APPROVE | — |
| C3 | APPROVE IF | PDF import live on iOS **and** Android (parity). |
| C4 | APPROVE IF | Receipt capture live on both. Android OCR is ML Kit → see C11. |
| C5 | APPROVE IF | Parity confirmed. |
| C6 | APPROVE IF | Required disclosure — but the in-app AI label (Art. 50(1)) must ship first (G8). The listing does not discharge the in-app duty. |
| C7 | APPROVE IF | Actions are undoable or confirmed in-app (D-security-11). "kann Dinge erledigen" must not cover anything that moves money (it cannot: AIS is read-only). |
| C8 | APPROVE IF | Matches `_shared/entitlements.ts` at submission. |
| **C9** | **APPROVE IF — rewrite recommended** | "Stays on your phone by default" implies every off-device path is opt-in. Not established: the login account (email) is on the server by design, server tables hold `bank_sessions`, `entitlements`, `usage_counters`, `merchant_votes`, and Engineering has not confirmed whether categorize / merchant-dict contribution run without a user action. **Safer and true today:** EN "Your financial data is stored encrypted on your iPhone, not on our servers." DE "Deine Finanzdaten werden verschlüsselt auf deinem iPhone gespeichert, nicht auf unseren Servern." Keep the next sentence ("Manche Funktionen müssen Daten senden …"). Use "by default" only if Engineering confirms every path is user-triggered. |
| C10 | APPROVE IF | No ad SDK in either build (Engineering: grep for AdMob/GoogleMobileAds/ad networks). |
| **C11** | **iOS: APPROVE IF · Android: omission APPROVED** | iOS: true in Apple's ATT sense only if no third-party SDK collects data and the App Privacy label says "Data Not Used to Track You"; label and copy must say the same thing. Prefer the narrower "keine Werbe-Tracker / no ad trackers". Android: keep it out; ML Kit sends usage metrics to Google, which must also go in the Play **Data safety** form and the privacy policy. |
| C12 | APPROVE | "No commissions" / "keine Provisionen" is true. |
| **C12 EN gloss** | **BLOCK** | "Jade earns nothing from selling you anything" is false: Jade sells you a subscription. Replace with "Jade earns no commission on other companies' products." |
| C25 | APPROVE | DE "nichts daran, dir etwas zu vermitteln" (brokering) is accurate. |
| C13 | APPROVE | Framed as examples ("etwa", "such as"); fine because the in-app page (C14) is the full list. |
| **C14** | **BLOCK until shipped** | A store listing may not point to a page that does not exist. APPROVE once "Where your data goes" ships on both platforms, lists every path (incl. merchant dictionary, market data, ML Kit on Android) and the title matches the copy exactly. |
| **C15** | **BLOCK for now** | Bank-sync line stays out until L2 (Enable Banking cover for AT/DE) and Apple 3.2.1(viii) / Play financial-services declaration are answered by a lawyer (G6). No bank names or coverage — correct. |
| C16 | APPROVE IF | 13./14. Gehalt handled on both platforms (verdict pass). Otherwise delete. |
| C17 | APPROVE IF | DE + EN localisation present in both builds. |
| C18 | APPROVE | — |
| C19 | APPROVE IF | True only while Max/investing features are out of the launched build and Ask Jade's holdings answers follow the fin-regulation guardrails. A disclaimer does not cure advice-like output (fin-regulation B4). |
| C20 | APPROVE IF | Price shown per store rules, and paid-tier consumer terms exist first (L5: renewal, cancellation, withdrawal). |
| C21 | APPROVE | Free tier is a real €0 plan, not a trial. "Gratis testen / kostenlos testen" is fine; do not imply the free plan ends. |
| C22 | APPROVE IF | PO parity sign-off. |
| **C23** | **APPROVE IF** | "Jade" is a common word: a trademark clearance (EUIPO + AT/DE, classes 9 and 36) before launch. New lawyer item **L11**. |
| C24 | APPROVE IF | Soften the promise: "Jade zeigt dir, wie viel voraussichtlich bleibt" / "Jade shows what's likely left" — the number depends on the user's entries. |

**Missing from the listings (must exist before submission, not copy):** provider identity — EU
trader status under the DSA (Apple and Google show trader name/address for EU listings; general
knowledge, verify) and the Impressum (L7). Both depend on G1.

## Launch gates G1–G12 vs Legal's LAWYER list

They match: G1=L1, G3=L4, G4=deletion BLOCK, G5=L10, G6=L2, G7=L3, G8=L6, G9=L5/L7/L8/L9,
G10=Security verdicts, G12=this review. Add or correct:

1. **Add L11 trademark** (C23) to G9 or as its own gate.
2. **Add DSA trader declaration** to G1/G2 (public address of the entity in both stores).
3. **G4 note "not for a cohort with no account creation"**: check the cohort build. If it has a login (Android has a login gate; Supabase Auth holds the email), 5.1.1(v) applies at TestFlight external review too, and the privacy policy's deletion promise applies to testers.
4. **G3 tester notice**: Legal owns it; drafting starts after D-legal-1. The cohort needs it before the first invite.
5. **G11/G12**: Play **Data safety** form (ML Kit) belongs next to the App Privacy label — add it to G12.
6. "Does external TestFlight need G1" — open; treat as yes until a lawyer says otherwise (external builds go through App Review).

## For GTM (routing)
Rewrite C9, C12-EN, C24 as above; hold C14 and C15; everything "IF" goes to Engineering's
verification list before Karan sees a submission package.
