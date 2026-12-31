# Replacing the app's privacy page: what Karan must supply

2026-12-31 · Legal · Draft for Karan. **Issue-spotting, not legal advice.** Nothing published or sent. All examples are made up; put the real details in the Founder session, not in the repo.

**Short answer.** For the friends' version, Karan supplies five things (items 1–5), about half an hour. Legal recommends giving friends a corrected version **before** the lawyer has seen it, because the page they have now is wrong in ways that matter. The public version needs the lawyer first.

## What is wrong today
The app shows the 5 September text, in English only. It was written for the web app. Checked against the code on 31 December:

| The page says | What happens |
|---|---|
| Our servers hold only your login | They also hold the plan, AI usage counts, bank connection and account IDs, and shop votes from people who said yes to sharing |
| You can end bank access in the app | Disconnect only deletes our record; the bank's permission runs until it expires (up to 89 days). Fixed by Security, not deployed |
| The encryption key is released by Face ID | It isn't. Face ID is a separate app lock |
| AI gets a summary (budget, categories, pantry, holdings) | Ask also sends your recent chat messages, your ten latest grocery purchases (shop, amount, date), country, age range and goal |
| Not mentioned | Web search and Alpha Vantage in Ask, the market-data services, the exchange-rate service, Apple sign-in, automatic shop-name lookup, the in-app delete button |
| Not mentioned, but GDPR Art. 13 requires it | Legal bases, how long data is kept, transfers to the US, the rights to object and to withdraw consent |

## Needed for the friends' version

| # | What Karan supplies | Why | Made-up example | Blocks friends' version? |
|---|---|---|---|---|
| 1 | **A yes to the corrected text and how it goes out:** a message now, the page in the next build, or both | Publishing is Karan's call. The page is built into the app, so changing it needs a new TestFlight build and a small exception to the web freeze (its source is `web/privacy.html`) | "Yes, message now and page in the next build" | **Yes** |
| 2 | **Name and city to show, and a contact email** | People must know who is responsible and how to reach them. The page already shows a name, city and personal email, which is enough for friends; a separate address is better | Alex Muster, Graz · privacy@example.com | **Yes**, to confirm. A new address can follow |
| 3 | **Anthropic account:** is it on the commercial terms, with the data-processing agreement included? Any special retention setting? | The page says Anthropic doesn't train on the data and names the basis for sending it to the US. Both depend on the account | "Commercial terms accepted 3 March, no special retention" | **Yes** for those two sentences |
| 4 | **Supabase account:** is the data-processing agreement accepted? | It is the contract that lets Supabase hold friends' data for us | "Accepted 3 March" | **Yes** |
| 5 | **What the friends have had so far:** was the 14 December notice sent, which version, who has connected a bank, does anyone need German? | If the old notice went out, its lines on disconnecting, the shop list and deletion need correcting. Friends who disconnected a bank must be told to end access at the bank | "Old version sent to 2 friends; 1 bank connected; English is fine" | **Yes** (no names in the repo) |
| 6 | **When pilot data is deleted** | The page must say how long data is kept. No code deletes it on a schedule, so Karan would have to do it | "Within 30 days after the pilot ends" | No. Legal can write "until you delete your account or the pilot ends" |
| 7 | **Bank fix: deploy or not yet** (D-legal-8) | Decides the disconnect sentence | "Deployed 5 January" | No. The text can state today's behaviour. The fix itself is urgent |

## Needed only for the public launch

| # | What Karan supplies | Why | Made-up example | Lawyer first? |
|---|---|---|---|---|
| 8 | **Who is responsible at launch:** Karan as an individual or a company, with a full postal address | Goes in the page, the Impressum and the App Store trader details, so it becomes public. As an individual that probably means a home address and phone number | Muster Apps e.U., Beispielgasse 1, 8010 Graz | **Yes** (L1, L7) |
| 9 | **A privacy email that isn't personal** | Public contact; it must also be registered with Apple to answer hidden-email users | privacy@example.com | No |
| 10 | **Enable Banking papers:** contract, their role, their data-protection terms | The page must state their role correctly, and bank sync at launch depends on it | "Contract signed 1 March, they act as …" | **Yes** (L2) |
| 11 | **Launch services:** is Alpha Vantage licensed or off (D-legal-6), is RevenueCat live, which market-data services stay | The page must list who receives data | "Alpha Vantage off, RevenueCat on" | No |
| 12 | **Fixed retention periods** for usage counts, bank IDs and logs | Our draft promises periods that no code enforces | "Counters 3 months, bank IDs 30 days after expiry" | **Yes**, then Engineering builds the clean-up |
| 13 | **Lawyer chosen and package sent** | Policy, DPIA and German texts need review | n/a | n/a |

## What the lawyer must settle first (public version)
Controller and address (8); Enable Banking's role and whether we need our own permission (10); legal bases, including shop sharing; whether chat and shop names can reveal sensitive data (Art. 9); the wording on US transfers; retention periods; sign-off of the DPIA; the German AT and DE texts.

## Can friends get a corrected version before the lawyer?
**Yes, Legal recommends it.** The duty to inform them applies now, and leaving a page we know is wrong is worse than an unreviewed correct one. Conditions:
1. It states only facts checked in the code or confirmed in items 1–5.
2. It is dated and marked as the pilot version.
3. It leaves Enable Banking's exact legal role open instead of guessing.
4. It goes only to the pilot friends, not to a store listing.

It does not settle the open legal questions, above all real bank data without an Enable Banking contract (D-founder-17).
**Fastest route:** Karan sends the corrected notice (`2026-12-14-friends-pilot-notice-en.md`, revised 26 December) as a message, no build needed. The in-app page follows in the next build.

## Already answered, nothing needed from Karan
- **Supabase region:** Frankfurt, eu-central-1 (read from the account, 31 Dec), so that line on the page is right for the database. Our server functions run in the region nearest the user and the code doesn't pin them, so the page can't promise everything stays in the EU.
- **Supabase plan:** Free. Supabase lists no automatic backups and one day of logs on it (supabase.com/pricing, read 31 Dec).

## After Karan answers
Legal writes the final friends' text, Engineering puts it in the app, Karan approves before it goes out. Not checked for this page: Android, the vendors' account settings, and whether any friend received the notice. The Terms page (13 June) also needs an update; that is separate.
