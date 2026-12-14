# D-legal-5 iOS AI-permission copy, read as claims

2026-12-14 · General Counsel (lead, no staff) · **Issue-spotting, not legal advice.**
Read: `reports/founder/2026-12-13-ai-consent-ios/CHECKLIST.md`; the copy in
`native/ios/JadeApp/Sources/JadeUI/AiConsentUI.swift`. I compared each "What is sent" line against the
request body the code builds: `AskContext.swift`, `Categorize.swift:115-124`, `Insights.swift` (treat),
`StatementImport.swift:556` with `StatementImportSheet.swift:267`, `ReceiptItems.swift:31-38`, and
`supabase/functions/ask-finly/index.ts:63-75`. Code read 2026-12-14. The English strings were checked;
the German ones were not compared line by line.

**Overall: the gate meets 5.1.2(i) as Legal proposed it** (16 Nov report §1): a sheet at the first
tap of each path, two equal buttons, a working "Not now", revocable in Settings, and no-tap paths held.
The sheet avoids "anonymous", "not stored" and "not used for training", which is right until L8.
The footer "It can't take back what was already sent" is honest. Keep it.

| Copy | Verdict | Fix |
|---|---|---|
| Intro "…sends the data below to **Anthropic**, an AI provider in the US." | **APPROVE IF** | The request goes through Jade's own server (Supabase edge function) on its way to Anthropic. Say so: "…sends the data below, through {app}'s server, to Anthropic, an AI provider in the US." |
| **Ask** "What is sent" | **APPROVE IF** completed | The context also carries your **country, currency, age range and money goal** (if set), your **investing goal**, your billing-cycle day, income received per cycle, and days left. The current line omits the personal ones. Add: "…plus your country, age range and money goal if you set them, and your savings and investing goal." |
| **Ask** on **Plus** | **BLOCK for Plus** until D-legal-6 | Paid tiers turn on web search and the Alpha Vantage connection for research-type questions (`ask-finly/index.ts:64-75`). Anthropic then passes the question to further services. The sheet names only Anthropic. That is fine for Free (the friends round, where research is off). For Plus: switch the Alpha Vantage connection off (D-legal-6), and add one line: "For questions about markets, the answer may use a web search." |
| **Statements** "The text of the statement, read on this phone, and your country. Not the file itself." | **APPROVE** | Matches: `redact` runs on the phone (`StatementImportSheet.swift:267`), then the text and country are sent. |
| **Statements / Receipts** "Your name, email, phone number, and account and card numbers **are removed**." | **APPROVE IF** softened | The removal is done by pattern matching, so it can miss one. Say: "{app} removes your name, email, phone number, and account and card numbers wherever it finds them." The sign-in footer ("Names, IBANs, card and account numbers are removed on this phone first", `StatementImportSheet.swift:41`) needs the same "wherever it finds them". |
| **Receipts** "The text this phone read from the receipt, your category names and your currency. Not the photo." | **APPROVE** | Matches `ReceiptItems.body`. |
| **Sorting** "Shop or sender names and amounts…, your category names, your fixed costs, a few examples…, and your country." | **APPROVE** | Matches `Categorize.body`. No account holder is sent. Whether money is in or out is also sent, which is trivial. |
| **Treat** "How much you could spare this cycle, your currency, and the names and categories of your recent shops." | **APPROVE** | Matches: surplus, cap, currency, language and recent merchants. |
| Masking line "Names of people are masked first. Masking can miss a name…" | **APPROVE** | It is honest about its limits. |
| "Not now" lines | **APPROVE** | Ask: "the rest of the app works as before" holds; the recap just loses its AI line. |
| Link "How this is handled" → bundled privacy policy | **APPROVE IF** | It opens the **old** `legal.json`, which does not describe these paths, this gate, Supabase as the server, or the exchange-rate call. The sheet is now more accurate than the policy it links to. Before external testers: replace `legal.json` with the 2026-11-26 English and German policy drafts, marked as drafts. Karan's call, because the drafts are not lawyer-read. For the friends round (no sign-in, so no sheet is ever seen) it can wait. |

**Not gated, and correctly so:** merchant-dict (not AI; disclosed in the policy) and bank sync (its own
consent flow). **Framing check:** the sheet says "Allow", not "consent", so it does not muddle Apple's
permission with a GDPR legal basis (Art. 6(1)(b) stays). Lawyer to confirm (L4).

**Still open:** Android parity (G13 is iOS + Android); VoiceOver not run (accessibility, not legal); the
German strings read only through the checklist's simulator note.
