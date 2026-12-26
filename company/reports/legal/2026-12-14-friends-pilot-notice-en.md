# Jade friends pilot: how your data is handled (DRAFT for Karan to send)

**Draft, not legal advice, not reviewed by a lawyer.** 2026-12-14. For a handful of friends on internal
TestFlight, signed in, during the pilot. Karan fills in the [brackets] and sends it with (or linked from) the friend
message. Revised 2026-12-26 (disconnect, shop list, deletion). German version on request. Facts marked [Eng] are from the code as Legal read it, not re-tested.

**Who is responsible.** [YOUR FULL NAME], an independent developer in [CITY], Austria, is responsible for your
data in this pilot (the "controller" under the GDPR). Contact: [PILOT EMAIL]. No company is involved.

**What stays on your phone.** Your budget, transactions, accounts, portfolio and notes are stored encrypted
on your phone. I cannot see them.

**What leaves your phone, and to whom.**
- **Apple (TestFlight):** your name, email, installs, sessions and crash reports. Apple shows these to me.
- **My server (Supabase):** your login email, your plan (I set it to Max, free) and how many times you used each AI feature
  this month. Region: [Supabase region — Karan to look up].
- **Anthropic (AI, US):** only after you tap **Allow** on that feature's screen, which lists exactly what is sent. You can
  turn each one off in Settings → AI and your data. Turning it off does not take back what was already sent.
- **Web search and Alpha Vantage (market data, US):** on your plan, a question about stocks or markets may also
  start a web search and a lookup there.
- **Enable Banking (bank connections, Finland):** if you connect your real bank (I set this up with you), your bank
  sends your accounts, balances and transactions through Enable Banking and my server to your phone. My server keeps
  only an ID for the connection and your account IDs, not your transactions. You can disconnect any time. Disconnecting in Jade removes the connection from my server, but your bank's permission runs until it expires; to end it at once, remove it in your bank's app or online banking.
  [D-founder-17: production app, no Enable Banking contract yet: Legal's L2 risk, Karan's decision.]
- **Market-data services:** the stock symbols and search words you type, to fetch prices [Eng: providers per
  `market` function: Twelve Data / Alpaca / Alpha Vantage — to confirm].
- **Exchange rates (Frankfurter / ECB data):** a request with no data of yours in it. The service sees your phone's IP address.
- **Shop names you correct:** only if you said yes when Jade asked, the shop name and its category (no amounts)
  go into a shared shop list, under a scrambled ID. You can turn this off in Settings. Separately, Jade looks up names of
  shops it cannot sort in that list; the names are sent to my server for that and not saved in its database.
Services in the US: [transfer basis — e.g. EU–US Data Privacy Framework or standard contractual clauses; to confirm per
provider].

**Why.** To run the app features you use (GDPR Art. 6(1)(b)), and to fix bugs and improve Jade from crash reports
and your feedback (Art. 6(1)(f), my interest in testing the app). [Lawyer to confirm.]

**Stock reads and Discover are experiments, not investment advice.** Don't buy or sell based on them.

**How long.** Your account and plan stay until the pilot ends or you ask me to delete them, whichever comes first.
Feedback you send me: deleted [6 months] after the pilot. Anthropic keeps API data under its own terms [to check].

**Your rights.** You can ask me to show, correct, delete or hand over your data, or object to its use. Write to
[PILOT EMAIL]; I answer within a month. To delete: use Settings → Account → Delete account, or tell me and I do it. There you also choose
whether the data on your phone is erased. You can complain to the Austrian Datenschutzbehörde (dsb.gv.at).

**Taking part.** You must be 18 or over. It's voluntary, unpaid, and you can stop any time.
