# Jade Privacy Policy — DRAFT (English)

Revised 2026-12-26 (voice, account deletion, Alpha Vantage)

**Draft — not legal advice — not reviewed by a lawyer.** Prepared 2026-11-19 by the GDPR/DPO specialist, Jade Co. Legal. Not to be published or submitted to any store until a real lawyer has reviewed it and Karan has approved it (charter approval list).

Code anchors are in HTML comments (`<!-- functions/x/index.ts:NN -->`, paths under `supabase/`). They are for Legal to check and must be stripped before publication. Text in `[square brackets]` is a placeholder, a conditional, or a point to confirm. The factual base is `company/reports/legal/2026-11-12-ropa-and-policy-redline.md` and `2026-11-12-partner-terms-register.md`. The AI section is written to work with or without D-legal-5.

---

**Last updated: [DATE]**

## 1. Who we are

Jade is a personal finance app for iPhone and Android. The controller of your data is [CONTROLLER NAME], [ADDRESS] ("we", "us"). Contact for anything in this policy: [CONTACT EMAIL]. [We have not appointed a data protection officer. / DPO contact: to confirm.]

This policy covers the Free and Plus plans. Features not yet available are not covered; this policy will be updated before they launch.

## 2. The short version

Your financial data is stored encrypted on your phone, not on our servers.

Some features need a server to work. When one runs, the data it needs is sent off your phone for that request. Most run when you tap something; a few run on their own (for example, sorting new transactions into categories) [if D-legal-5 ships: but only after you have allowed them]. Each of these is listed in section 5. We keep a small amount of account data on our servers. It is listed in section 4.

We do not sell your data. We do not use it for advertising. The app has no analytics or advertising trackers of our own.

## 3. What stays on your phone

Your transactions, budgets, income, pantry items, goals, chat history and profile are stored on your phone in an encrypted file. The key is kept in your phone's secure storage and is never sent to us. We cannot read this data and cannot recover it. If you lose your phone and have no backup, it is gone.

Because we do not receive this data, we cannot access, correct or delete it for you. You can do that in the app.

## 4. What is on our servers

Our servers are run by Supabase. We keep only this:

- **Your login.** Your email and a password hash, or your Google sign-in identity, plus sign-in timestamps. <!-- Supabase-managed auth.users; JWT check functions/ask-finly/index.ts:26, functions/bank/index.ts:65 -->
- **Your plan.** Your plan (Free or Plus), when it expires, and how you got it (for example, an App Store or Google Play subscription). <!-- functions/revenuecat-webhook/index.ts:66-98; functions/_shared/entitlements.ts:80 -->
- **Usage counters.** How many times you used each AI feature in the current period, so we can apply fair-use limits. <!-- functions/_shared/entitlements.ts:126 -->
- **Bank connection ledger** [if bank sync is in the launch build]. An ID for each bank connection and the IDs of the accounts under it, so we can enforce the limit on connections that comes with your plan. We do not keep your transactions or balances. <!-- functions/bank/index.ts:139-140; functions/_shared/entitlements.ts:141,151 -->
- **Merchant-dictionary votes** [only if you share them; see 5.8]. A shop name, a category, and a pseudonymous device code. <!-- functions/merchant-dict/index.ts:89-91,106 -->

The device code is a scrambled version of your account ID. It is pseudonymous, not anonymous. We can recompute it, so a vote can be linked back to your account. <!-- functions/merchant-dict/index.ts:89-91: SHA-256 of user id plus a server secret salt -->

We do not keep your transactions, balances, budgets, holdings or chat history on our servers.

Our servers also keep technical logs (for example request time and IP address) and cost counters (which function ran, how many tokens it used). The cost counters do not contain your user ID or your prompt. <!-- functions/_shared/usage.ts:38-50 per 2026-11-12 RoPA row 23; platform request logs are unverified --> [Log content and retention: to confirm.]

## 5. Where your data goes when you use a feature

In each case your phone sends the data to our server, and our server passes it on. Unless stated, we do not save the request or the answer.

**5.1 Asking Jade (AI chat).** What is sent: your question, recent chat messages, and a summary built on your phone (for example budget figures and category totals). <!-- functions/ask-finly/index.ts:41 --> To: Anthropic, which provides the AI. Why: to answer you. Stored by us: no, except the usage counter. If you ask about markets, investing or similar topics on Plus, Anthropic may also run a web search [only if a commercial Alpha Vantage licence is in place at launch (D-legal-6): , and may query the Alpha Vantage market-data service], using your question text. <!-- functions/ask-finly/index.ts:64-68,74-75: research is on only when the tier is not free; Alpha Vantage MCP used when a key exists --> [Lawyer and Engineering: confirm this research path is in the Plus launch build. See Annex item A10.] Anything you type may be sent. Please do not type things you would not want a service provider to process. **Speaking instead of typing (iPhone).** If you tap the microphone, your voice is turned into text on your phone. We do not save the recording or send it anywhere. You see the text first, and it goes to Anthropic only when you send it, like a typed question. <!-- iOS VoiceInput.swift:48-68, D-founder-20; not on Android --> The first time, your iPhone may download Apple's speech files for your language. **Recap check-in.** When a recap is waiting, Jade also asks Anthropic for a short check-in line when you open the app, without you tapping anything. <!-- iOS JadeRootView.swift:546→:735; Android MainActivity.kt:353→:306 --> This uses the same kind of summary as a chat question. [if D-legal-5 ships: it runs only after you have allowed Ask Jade.]

**5.2 Importing a statement (PDF).** What is sent: the text extracted from your PDF on your phone. Before sending, your phone replaces IBANs, card numbers, email addresses and phone numbers with placeholders, and our server removes email addresses, IBANs and card numbers again. <!-- functions/parse-statement/index.ts:46,76; functions/_shared/redact.ts:16-34 --> What is left: dates, amounts, and the names of shops and people you paid. It may also contain other numbers, addresses or an employer name. To: Anthropic. Why: to turn the text into transactions. Stored by us: no. The PDF file itself never leaves your phone. CSV and spreadsheet imports are read on your phone and send nothing. [Confirm with Engineering that CSV/XLSX parse on device.]

**5.3 Scanning a receipt.** The photo is read on your phone. The extracted text, your currency and your category names are sent to Anthropic to list the items. <!-- functions/parse-receipt/index.ts:47,71 --> Receipt text can include shop details, items and sometimes payment remnants. Stored by us: no.

**5.4 Automatic categorising.** What is sent: merchant names, whether the amount is money in or out, the amounts, your category names, your country, the labels and amounts of your fixed expenses, and a few examples of your past choices. <!-- functions/categorize/index.ts:37 --> To: Anthropic. Why: to suggest a category. Stored by us: no. Jade also first tries rules on your phone and the shared merchant list (5.8), and calls the AI only for names it cannot place. [Confirm in client code.] This runs automatically, without a tap: after each bank sync and after each statement import. <!-- iOS JadeRootView.swift:539/:547/:242; Android MainActivity.kt:353, BankUI.kt:145/154, AddData.kt:268 --> [if D-legal-5 ships: it runs only after you have allowed it.] The server code currently also accepts the account holder's name in this request <!-- functions/categorize/index.ts:37,91 -->; this policy assumes Security's change that stops it is deployed first (Annex A1).

**5.5 Treat ideas.** This is its own AI path, and it runs automatically: every time your data changes, Jade may refresh the treat idea, without you tapping anything. <!-- iOS JadeRootView.swift:575→:635; Android MainActivity.kt:356→TreatModel.kt:26 --> What is sent: your spare budget amount, a spending cap, your currency, and names and categories of recent merchants. <!-- functions/suggest-treat/index.ts:46,66 --> On iPhone, Jade first tries Apple's on-device model, which keeps the data on your phone; [confirm with Engineering what happens when that model is unavailable or fails: server call or no idea]. On Android, Jade always calls our server, which sends the data to Anthropic. Stored by us: no. [if D-legal-5 ships: it runs only after you have allowed it; on Android, if you say Not now, the treat card is hidden.]

**5.6 Bank sync** [if bank sync is in the launch build]. You choose your bank and give consent at the bank. Access is read-only. Consent lasts about 89 days. <!-- functions/bank/index.ts:103-117 -->
- Bank list: your country (two letters) goes to Enable Banking Oy. <!-- functions/bank/index.ts:97-101 -->
- Connecting: the bank name, country and the app's return address go to Enable Banking. <!-- functions/bank/index.ts:103-117 -->
- Returning to the app: the code the bank gives back passes through one of our functions, which hands it to the app. <!-- functions/bank-callback/index.ts:22-27 -->
- Finishing the connection: we exchange the code with Enable Banking. We save the connection ID and the account IDs (section 4). <!-- functions/bank/index.ts:118-145 -->
- Reading transactions: our function asks Enable Banking for your booked transactions and passes them to your phone. They pass through our server but are not saved there. Counterparty names may identify other people. <!-- functions/bank/index.ts:147-221 -->
- Disconnecting: we delete the connection row. <!-- functions/bank/index.ts:91-95 -->

Enable Banking's role under data protection law: [to confirm; see Annex A4]. Its own privacy notice: [LINK].

**5.7 Subscriptions.** Plus is bought through the App Store or Google Play. Apple or Google handles payment; we never see your card number. We use RevenueCat to manage subscriptions. It links your purchase to your Jade account ID and tells us your plan and expiry. <!-- functions/revenuecat-webhook/index.ts:55-100 --> RevenueCat also receives technical data from the app's purchase component (the exact list is unverified; Annex A6). RevenueCat uses sub-processors, including some that provide AI features. [To confirm: whether this can be switched off for Jade.]

**5.8 Shared merchant list.** Jade uses a shared list that maps shop names to categories, so it needs the AI less. <!-- functions/merchant-dict/index.ts:75-83 --> When your phone looks up names, it sends up to 300 normalised shop names. When you share, it sends a shop name and the base category you chose, for example "Billa — groceries". It sends no amounts, dates or account details, and not custom categories. Only these categories are ever shared: eating out, groceries, subscriptions, shopping, travel, fitness, gifts, utilities, phone and internet, insurance, fun, and transport. Housing, debt repayments, credit card, health, household, cash, bills, gambling and gaming are never shared. <!-- merchant-dict/index.ts:31-38, D-security-15 2026-12-14 --> <!-- functions/merchant-dict/index.ts:31,86-132 --> We store one vote per device (section 4). A name joins the shared list only when at least five users agree. <!-- functions/merchant-dict/index.ts:114-127 [confirm k=5 in code] --> [if D-legal-5 or a settings toggle makes sharing optional: Sharing is optional and you can switch it off in Settings. / otherwise: state the basis and the opt-out; see Annex A7.]

**5.9 Account sign-in.** Email and password go to Supabase. If you use Google sign-in, Google also processes your sign-in under its own privacy policy.

**5.10 Features not covered.** Features not yet available are not covered; this policy will be updated before they launch.

## 6. About the AI features

The assistant is an AI, not a person. Its answers can be wrong and are not financial, tax or legal advice.

AI features are provided by Anthropic, a US company. Anthropic's commercial terms say it does not train its models on API customer content, and that API inputs and outputs are deleted within 30 days by default, with exceptions for legal needs and for requests flagged by its safety systems. (Source: Anthropic Commercial Terms and privacy.claude.com article on data retention, read 2026-11-12 via the contracts register; Legal to re-read the live pages before publication.) Anthropic DPA and sub-processors: [to confirm].

[if D-legal-5 ships] Before you use each AI feature for the first time, Jade shows a sheet that names Anthropic, says what is sent, and asks Allow or Not now. If you choose Not now, that feature does not send anything. You can change this later in Settings. [Without the sheet, delete this paragraph. The legal basis in section 9 does not change either way: the sheet is an app-store requirement, not a GDPR consent switch.]

Some AI paths run without a tap: the recap check-in when you open the app (5.1), automatic categorising after a bank sync or statement import (5.4), and treat ideas whenever your data changes (5.5). [if D-legal-5 ships: When it ships, none of these runs before you allow it. If you choose Not now, that path sends nothing, and Jade uses rules on your phone, the shared merchant list, and (on iPhone, for treat ideas) Apple's on-device model instead.] Every other AI feature sends data only when you use it. [Without D-legal-5, the automatic paths run as described above.]

## 7. Android: on-device text recognition

On Android, Jade reads photos and scans with Google ML Kit text recognition, built into the app. <!-- native/android/app/build.gradle.kts:34 --> The image and the text are processed on your phone and are not sent to Google. ML Kit does send Google technical metrics about how the component performs and is used. Google's terms require us to tell you this (Google ML Kit terms, https://developers.google.com/ml-kit/terms, checked 2026-11-12). We do not receive these metrics and cannot control them. Google acts as an independent controller of them [to confirm]. See Google's privacy policy: [LINK]. On Android, your own name is not yet removed from text before it is sent for reading [Annex A2; delete this sentence when the fix ships].

## 8. Who receives your data

| Recipient | Role | Location | Transfer mechanism |
|---|---|---|---|
| Supabase (Pte. Ltd. and group) | Processor: login, database, server functions | Project region [to confirm: Frankfurt?]; group also in the US and Singapore | EU Standard Contractual Clauses in its DPA (checked 2026-11-12, https://supabase.com/legal/dpa); function execution region [to confirm] |
| Anthropic | Processor: AI features (5.1–5.5) | US [to confirm] | [to confirm: SCCs or EU-US Data Privacy Framework]; DPA text not yet read |
| Enable Banking Oy [if bank sync] | [to confirm: processor or independent controller] | Finland/EU [to confirm] | [to confirm] |
| RevenueCat | Processor: subscription management | US [to confirm] | EU SCCs per its DPA (read 2026-11-12 via the register); DPF not mentioned |
| Apple (App Store) | Independent controller: payments, distribution | per Apple | Apple's own terms |
| Google Play | Independent controller: payments, distribution | per Google | Google's own terms |
| Google (sign-in) | Independent controller for Google sign-in | US | per Google [to confirm] |
| Google (ML Kit), Android only | Independent controller for ML Kit metrics [to confirm] | US [to confirm] | [to confirm] |
| Alpha Vantage and web-search provider used by Anthropic's research tool (Plus research questions only) | Sub-recipients of your question text [to confirm role] | US [to confirm] | [to confirm] |

We do not sell personal data.

## 9. Why we use your data (legal bases)

- **To provide the features you ask for** (login, plan, AI requests, imports, bank sync, subscription status, usage limits): Art. 6(1)(b) GDPR, performance of a contract with you.
- **Bank data:** Art. 6(1)(b). Your consent at the bank under the payment-services rules is a separate thing from GDPR consent. [Lawyer to confirm.]
- **Fair-use limits and abuse prevention; server security logs:** Art. 6(1)(f), our legitimate interest in running the service safely and affordably. You can object (section 11).
- **Keeping purchase and tax records:** Art. 6(1)(c), legal obligation [period: Annex A5].
- **Shared merchant list:** [Art. 6(1)(a) consent if opt-in, or Art. 6(1)(f) with a balancing test; to be decided, Annex A7].

If you ask Jade a question that reveals sensitive information (for example health), you chose to type it. We do not seek it out. [Lawyer: Art. 9 question, Annex A11.]

Providing the data for a feature is needed to use that feature. You can use Jade without the AI and bank features.

## 10. How long we keep data

All periods are [proposed] and need lawyer and Finance review.

| Server table | What it holds | Retention [proposed] |
|---|---|---|
| Login (Supabase Auth) | email, password hash, provider identity | Until you delete your account. Supabase backup period: [to confirm] |
| Plan record (`entitlements`) | plan, source, expiry | Deleted when you delete your account. |
| Usage counters | feature, period, count | Current period plus 3 months, and deleted with your account |
| Bank connection ledger | connection ID, account IDs | Until you disconnect, or 30 days after consent expires, and deleted with your account |
| Merchant votes | shop name, category, device code | Until you delete your account or withdraw sharing |
| Server logs | request metadata, cost counters | [to confirm; Supabase default] |

Anthropic: see section 6. Server rows are deleted when you use the app's delete-account flow. <!-- decision D-security-13, D-legal-4 (company/decisions.md:25-26); function deployed 2026-12-14 per HANDOFF -->

## 11. Your rights

You can ask us to give you access to, correct, delete, restrict or export the data we hold. You can object to processing based on our legitimate interests, and withdraw consent at any time where we rely on it. We reply within one month.

**Delete your account:** use the delete-account flow in the app. It deletes your login and the server rows listed in section 4 straight away, and you choose whether the data on your phone is erased or stays. <!-- functions/delete-account/index.ts; iOS DeleteAccountUI.swift:59-64 --> You can also ask us by email; we then check that the account is yours, delete it and confirm, at the latest one month after your request. [Email route: only once the manual procedure exists, see 2026-12-21-web-delete-page-review.md.] Deleting the app does not delete your account. Backups you saved yourself stay where you put them.

For anything else, write to [CONTACT EMAIL]. You can complain to the data protection authority where you live or work. In [country], that is [SUPERVISORY AUTHORITY].

## 12. Children

Jade is for people aged 18 and over, as in our Terms. We do not knowingly collect data from anyone under 18. If you think a child has an account, contact us.

## 13. Security

Data on your phone is encrypted, with the key in secure storage. Traffic to our servers is encrypted. Our API keys stay on our servers. Our servers require a signed-in account. We cannot recover data on a lost phone.

## 14. Changes

We will update this policy before new features that change what is sent. We will show the date at the top and tell you in the app of material changes.

## 15. Contact

[CONTROLLER NAME], [ADDRESS], [CONTACT EMAIL].

---

## Annex for the lawyer

Every placeholder and "[to confirm]", with why.

**Placeholders**

| Item | Why |
|---|---|
| [CONTROLLER NAME], [ADDRESS] | Country of incorporation and entity undecided (L1). Art. 13(1)(a). Apple 5.1.1(ix) also wants the legal entity. |
| [CONTACT EMAIL] | Must not be Karan's personal Gmail. A role address is needed. |
| [SUPERVISORY AUTHORITY] | Depends on the entity and the user's residence: AT DSB, DE state authority, SI IP RS, DK Datatilsynet. |
| [DATE], [LINK]s | Fill at publication. |
| [if bank sync is in the launch build] | Depends on open question L2 (agent or customer of the AISP; Enable Banking contract). |
| [if D-legal-5 ships] | Approved 2026-12-13 and built on iOS. Android pending. |
| [proposed] periods (section 10) | No retention exists in code. |

**To confirm**

| # | Item | Why |
|---|---|---|
| A1 | `categorize` still reads `account_holder` (`functions/categorize/index.ts:37,91`) | Policy does not say the name is sent, per Karan's decision, but deployed code still accepts it. Security's change must be deployed before publication. |
| A2 | Android has no own-name detector; server backstop covers only email, IBAN, card (`functions/_shared/redact.ts:16-34`) | The Android sentence in section 7 is a stopgap. Delete when fixed. |
| A3 | Supabase region and function execution region; log and backup retention | Not in repo; Frankfurt claim unverified. |
| A4 | Enable Banking role, licence status, DPA, transfers | Controller or processor depends on L2; DPA not found. Do not state licence status until verified. |
| A5 | Proposed 2026-12-26: no exception. Our server holds no payment records, only the plan record, which deletion removes. Tax retention applies to the operator's own books (store payout reports) | Tax adviser to confirm those reports name no customers. |
| A6 | RevenueCat: data sent by the SDK, DPF status, AI sub-processors, retention after deletion | Register 2026-11-12 gives SCCs only. |
| A7 | Merchant votes: consent vs legitimate interest; whether sharing is opt-in in both apps; k=5; device hash recomputable | Client not audited; pseudonymous, not anonymous. |
| A8 | Resolved 2026-11-26 from the 5.1.2(i) addendum: recap check-in (ask-finly), categorize (bank sync, statement import) and suggest-treat fire without a tap; the old "nothing is sent if you do not use it" sentence is replaced. Open: the chat re-send after sign-in (AskModel.swift:163; AskUI.kt:251) is not described; iOS parse-statement `.task` preload unconfirmed (StatementImportSheet.swift:62) | Apple 5.1.2(i). Engineering to confirm line numbers. |
| A9 | Resolved 2026-11-26: `suggest-treat` is in the build on both platforms (iOS tries Apple's on-device model first; Android always calls the server). Open: iOS fallback when the on-device model is unavailable | Section 5.5 rewritten. |
| A10 | Plus research path in `ask-finly`: web search plus Alpha Vantage MCP for non-free tiers (`functions/ask-finly/index.ts:64-68,74-75`) | Contradicts the spirit of "no live prices" scope; Alpha Vantage free key is non-commercial per register §7; API key goes to Anthropic in the MCP URL. Decided 2026-12-21 (D-legal-6): commercial licence by launch, or the tool off. |
| A11 | Art. 9: free-text chat and merchant inference | Should chat have an explicit gate? |
| A12 | Anthropic DPA, sub-processors, SCC/DPF; the 30-day retention line | Source read via summary only. |
| A13 | Google sign-in and ML Kit controller roles and transfers | Google terms do not name roles. |
| A14 | DPO: none appointed | Art. 37 applicability unverified. |
| A15 | German-language version | Art. 12(1); AT/DE launch. |
| A16 | Third persons named on statements (Art. 14) | Not addressed in the text. |
| A17 | Whether bank-sync consent flow wording matches section 5.6 | Client not audited. |

Client-side payload builders (what Swift and Kotlin actually put into `context` and `texts`) were not audited here; the edge functions show only what the server accepts. `market` is not used for currency conversion in the code read (no matching `from=` or conversion in `functions/market/index.ts`), so market-data vendors are left out of this policy (live prices and charts are out of launch scope).
