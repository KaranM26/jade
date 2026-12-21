# Broker import (D-founder-38): advice, tax and privacy wording

_Legal · 2026-12-21 · for Design (claude/co-design-a0a486 @ 83c6a141, 03-blueprint and 05-decisions). Issue-spotting, not legal or tax advice. Planning only; nothing is built._

**Verdict: APPROVE IF** conditions 1 to 5 are written into the design. Nothing in it reads as a recommendation to buy, sell or hold. The risk is figures being mistaken for tax figures or for the whole return.

## Conditions, with wording

| # | Problem | Use instead |
|---|---|---|
| 1 | "Average price paid" can be taken for the tax cost, and it leaves fees out. | One line under the holdings in the preview (4b) and on the holding page (6b): **"Average of the buys in your file, without fees. For tax, use your broker's tax report."** DE: **"Durchschnitt der Käufe in deiner Datei, ohne Gebühren. Nimm für die Steuer den Steuerreport deines Brokers."** |
| 2 | "Paid €950" is wrong after a sale: in the worked example the person paid €810 for 15 shares, and the row would say "Paid €540". "Paid in" (deposits) sits near it with another meaning. | Row: **"Paid for these 10: €540"**. Total: **"Deposited"** instead of "Paid in". |
| 3 | "Dividends" does not say before or after tax. The reader also recognises tax lines, but no screen total shows them. | Say which the file gives: **"Dividends, after tax"** or **"Dividends, before tax"**. Show **"Tax taken by your broker"** as its own total when the file has such lines. If the file does not say, use **"Dividends, as listed in your file"**. |
| 4 | Return by holding: an imported return would leave out dividends, fees and shares already sold, without saying so. | Under the bars when any imported holding is in them: **"Price change on the shares you still hold. Dividends, fees and past sales are not included."** Leave out holdings with no price or no known average price. |
| 5 | "Is doing the most work" is chosen by highest percentage (`Portfolio.swift:323`), so a tiny holding can win. That is inaccurate, not advice. It is live today; fix it when this is built. | **"VWCE is up the most: +8.0%."** |

"Fees" is fine as it is.

## Answers

1. **Advice:** a record of the person's own trades, with no view on what to do next, stays on the information side of the line drawn in `2026-11-12-fin-regulation.md` part B. The bars do name a best holding, so do not describe the feature as having "no ranking".
2. **Average cost:** acceptable with condition 1. It matches neither country's tax figure reliably.
   - Germany: for shares in collective custody, the first bought count as the first sold (§ 20 Abs. 4 Satz 7 EStG). So Jade's average can differ from the tax figure after any partial sale.
   - Austria: a moving average, per depot and per securities number, in euro (§ 27a Abs. 4 Z 3 EStG), without purchase fees for private investors at the special rate (Z 2). Close to Jade's method, but not a tax figure: currency and corporate actions can differ.
   - Slovenia and Denmark: not checked.
3. **Portfolio screen:** fine with conditions 4 and 5.
4. **"Not sent anywhere":** true of the file, too broad for what follows on Max.
   - Everyone: **"Your file is read on your phone and never leaves it."**
   - Max, add: **"For live prices, Jade sends only the symbols, not your shares or amounts."**
   - This holds on iOS as read today: `quotes` sends symbols (`MarketAPI.swift:60`); holdings are kept out of Ask Jade (`AskContext.swift:10`).
   - Exception: tapping for a stock read also sends a percentage and dates (`StockDetail.swift:183`). For imported holdings, send no month unless there was exactly one buy. That is why the line says "for live prices".
   - Privacy policy: yes, one line under what stays on the phone: **"If you import a file from your broker, it is read on your phone. The movements in it are stored there and in backups you make, and are not sent to us."** The symbols line belongs with the Max features, which the draft does not cover yet (5.10).
5. **PDF (D5):** agree, keep it out. Read on the phone, it needs nothing new from Legal. Sent to the server AI, it needs Karan's sign-off as a new data flow, the AI permission step, removal of name, depot number and tax number, a policy change to 5.2, a DPIA entry and Security's review.

## Sources (read 2026-12-21)

- https://www.gesetze-im-internet.de/estg/__20.html (primary)
- https://www.jusline.at/gesetz/estg/paragraf/27a (reprint of the statute; RIS not read)

## Not verified

The broker and its file layout (F1, F2), so whether dividends are before or after tax. German screen copy beyond condition 1. For a tax adviser before launch: the condition 1 wording.
