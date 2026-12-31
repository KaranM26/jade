# App screens: inventory (step A)

Every screen, sheet and important state of the iOS app, placed in a user journey, with the way to reach it. Written from the code at `claude/co-engineering-7d1f90` @ `755a8446`; nothing has been built or photographed yet. The pictures come from the next build, so the History rows follow the order decided on 2026-12-31 (chart first).

**195 pictures planned: 177 screens and states in 12 journeys, plus 18 variants** (6 tabs, 3 ways). A further 16 groups of screens will not be photographed, or only if they hold still.

| Journey | Pictures |
|---|---|
| 1. First run and setup | 19 |
| 2. Bring in money data | 24 |
| 3. Check where I stand | 16 |
| 4. Review and correct | 15 |
| 5. History | 14 |
| 6. Plan, Savings, Loans, Subscriptions, Shop | 20 |
| 7. Ask | 9 |
| 8. Month end and coming back | 9 |
| 9. Investing | 18 |
| 10. Plans and limits | 3 |
| 11. Settings, privacy and account | 23 |
| 12. Widgets, notifications and Shortcuts | 7 |
| Variants | 18 |

## How to read "Reach"

| Code | Meaning |
|---|---|
| L | Fresh install, no flags: the sign-in door |
| D | The app's own demo: *Try it first, no account*. Every tab shows a DEMO bar |
| F | Fresh install with `-JadeNoLogin YES`: setup from the start |
| S | `-JadeNoLogin YES -JadeSeedDemo`: a small made-up budget on the phone, no DEMO bar |
| B | S, with a made-up backup file restored to reach a state the demo does not have |
| `-Jade…`, `-jadeTier` | Launch flags already in the debug build. No app code is changed |

All pictures: English, light, normal text, except the variants. A row marked with a sheet or question is a separate picture because a person sees it as its own step.

## 1. First run and setup

Open the app for the first time, see what it is, and answer a few money questions.

Folder `01-first-run/`, 19 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-welcome-login` | Sign-in door: tree, Get started, Try it first, Sign in | L |
| `02-create-account` | Create your free account (sheet, empty) | L > Get started |
| `03-sign-in` | Sign in (sheet, empty) | L > Sign in |
| `04-hello` | Setup 1: Hi, I'm … | F |
| `05-about-you` | Setup 2: name, country, month start | F, step 2 |
| `06-goals` | Setup 3: What should I help with most? | F, step 3 |
| `07-money-in` | Setup 4: money in, how steady, gap | F, step 4 |
| `08-money-out` | Setup 5: usual bills and saving | F, step 5 |
| `09-your-plan` | Setup 6: the plan with its sum | F, step 6 |
| `10-your-plan-skipped` | Setup 6 with the money questions skipped | F, skip 4 and 5 |
| `11-change-tabs` | Switched on for you: choose tabs (sheet) | F, step 6 > Change |
| `12-reminders` | Setup 7: Want me to keep watch? | F, step 7 |
| `13-doors` | Setup 8: Where's your money? | F, step 8 |
| `14-face-id-offer` | Lock this with Face ID? (sheet) | F > I'll add it later; simulator Face ID enrolled |
| `15-overview-empty` | Overview before any payment | F > I'll add it later |
| `16-setup-checklist` | Finish setting up (four ways in) | S or B: setup card / Start fresh with new data |
| `17-restore-backup` | Bring your data over (from the first screen) | F > Import a backup |
| `18-restore-passphrase` | Passphrase for a backup (sheet) | choose the made-up backup |
| `19-restore-wrong-passphrase` | Wrong passphrase | type a wrong one |

## 2. Bring in money data

Get payments into the app: from the bank, a file, a receipt, or by typing.

Folder `02-bring-in-data/`, 24 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-add-menu` | The + menu on Overview | S > + |
| `02-bank-trust` | Connect a bank: what it can and cannot do | S > Settings > Connect a bank |
| `03-bank-how` | How the data stays here (sheet) | bank-trust > How |
| `04-bank-sign-in` | The connection needs an account (form, empty) | bank-trust > Continue |
| `05-bank-settings` | Connected banks in Settings | D > Settings |
| `06-bank-disconnect` | Disconnect a bank? (question) | bank-settings > swipe |
| `07-statement-pick` | Statement: choose a file | S > + > Import a statement |
| `08-statement-columns` | Statement: columns matched, payments listed | S -JadeImportFile made-up CSV |
| `09-statement-repeats` | The same file again: already in the app | import the CSV twice |
| `10-statement-broker-file` | A broker's file is refused | S -JadeImportFile made-up broker CSV |
| `11-statement-unreadable` | A damaged Excel file is refused | S -JadeImportFile damaged xlsx |
| `12-statement-ai-question` | May it read this statement with AI? | S -JadeConsent stmt |
| `13-statement-pdf-read` | A PDF statement read (canned answer) | D with made-up PDF |
| `14-check-what-came-in` | Check what came in, after an import | after the CSV import |
| `15-check-select-many` | The same, several picked at once | > Select |
| `16-receipt-pick` | Scan a receipt: camera, photo or file | S > + > Scan a receipt |
| `17-receipt-read` | Receipt read: shop, date, total, split by category | S -JadeReceiptFile made-up receipt |
| `18-receipt-unreadable` | No text could be read | S -JadeReceiptFile blank image |
| `19-receipt-ai-question` | May it read this receipt with AI? | S -JadeConsent rcpt |
| `20-receipt-to-shop` | Items on this receipt, for Smart Shop | D, receipt without lines |
| `21-add-expense` | Add an expense by hand | S > + > Add by hand |
| `22-add-income` | Add income by hand | add-expense > Income |
| `23-add-duplicate` | You already have an identical expense | add the same expense twice |
| `24-add-from-link` | Opened from a Shortcuts link, amount filled in | S, expense link |

## 3. Check where I stand

See what is left this month, what is still to come, and whether a purchase fits.

Folder `03-where-i-stand/`, 16 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-overview` | Overview: the month at the top | D |
| `02-overview-lower` | Overview: pace, recent, insight, spending | D, scroll |
| `03-overview-bottom` | Overview: income and fixed costs, end of the page | D, scroll |
| `04-overview-over` | Overview when more went out than came in | B over |
| `05-overview-pay-expected` | Overview before the pay has arrived | B pay expected |
| `06-bills-to-come` | Bills still to come (sheet) | S > Still to come |
| `07-bills-question` | Is this your Gym? (a payment that may be a bill) | typed bill + similar payment |
| `08-bills-choose-payment` | Choose the payment for a bill | bills-to-come > Choose the payment |
| `09-bills-paid-skipped` | Bills paid and not this cycle, with Undo | after both answers |
| `10-overview-bills-lines` | Overview lines after a bill is skipped | after Not this cycle |
| `11-summary-card` | The app's read of the cycle | D > summary card |
| `12-treat` | A treat you have room for | D or S -JadeDemoTreat |
| `13-customise-overview` | Customise Overview (sheet) | D > Customise this screen |
| `14-same-purchase` | Same purchase? Receipt and bank payment | B pair |
| `15-pay-day-question` | Start your month on pay day? | B pay day |
| `16-data-ends` | Payments go up to a date: add newer ones | CSV that ends earlier |

## 4. Review and correct

Put a payment where it belongs and have the app remember it.

Folder `04-review-and-correct/`, 15 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-review-card` | Payments need a category (Overview card) | B other |
| `02-sort-them-out` | Sort them out | review-card > Sort them out |
| `03-payment` | One payment: change its category | S > a recent payment |
| `04-payment-just-this-one` | The same, only this payment | payment > Just this one |
| `05-saved-with-undo` | Remembered, with Undo | after a change |
| `06-share-question` | Help other users? (asked once) | D, after the first change |
| `07-find-edit` | Find & edit: the list | S > History > Find & edit |
| `08-find-edit-selected` | Find & edit: rows picked, what is this? | pick two rows |
| `09-by-merchant` | By merchant | Find & edit > By merchant |
| `10-put-on-loan` | Put a payment on a loan (sheet) | Find & edit > Loan |
| `11-purchase` | A split purchase and its lines | D > BILLA receipt |
| `12-purchase-link-bank` | Link a purchase to a bank payment | D -JadeDemoBankTip |
| `13-purchase-delete` | Delete this whole purchase? (question) | purchase > Delete |
| `14-foreign-money` | Amounts in another currency | S -JadeFXDemo > review |
| `15-sort-ai-question` | May it sort the rest with AI? | S -JadeConsent sort |

## 5. History

See where the money went, this month and before.

Folder `05-history/`, 14 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-history` | History: the chart first (new order) | D > History |
| `02-history-payments` | History: the payments | D, scroll |
| `03-history-past-month` | An earlier month | D, cycle picker |
| `04-history-category` | One category's payments (sheet) | D > a slice |
| `05-history-more-charts` | More charts (list) | D, scroll to the end |
| `06-chart-in-and-out` | Money in and out, month by month | D > More charts |
| `07-chart-over-time` | Spending over time | D > More charts |
| `08-chart-compare` | Compare categories | D > More charts |
| `09-chart-by-shop` | By shop | D > More charts |
| `10-chart-period` | One bar's payments (sheet) | tap a bar |
| `11-history-search` | Search finds payments | type a shop |
| `12-history-search-question` | A question becomes Ask | type a question |
| `13-history-customise` | Customise History (sheet) | D > Customise this screen |
| `14-history-empty` | No payments yet: four ways in | F > History |

## 6. Plan, Savings, Loans, Subscriptions, Shop

Look ahead and keep the regular things in order.

Folder `06-plan-and-tools/`, 20 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-plan` | Plan | D > Money > Plan |
| `02-plan-empty` | Plan with nothing planned | S > Plan |
| `03-plan-add-out` | Add a planned expense | plan > Add |
| `04-plan-add-in` | Add income coming | plan > Add |
| `05-take-a-moment` | Sit with it for a moment (a big planned cost) | plan-add-out, large amount |
| `06-savings` | Savings: all your money and the tree | D > Savings |
| `07-savings-projection` | If you keep saving | D, scroll |
| `08-savings-empty` | Savings with nothing in it | S > Savings |
| `09-savings-add-other` | Add other savings (sheet) | savings > Add more |
| `10-accounts` | Accounts and balances (sheet) | savings > an account |
| `11-loans` | Loans | D > Loans |
| `12-loans-empty` | No loans yet | S > Loans |
| `13-loan-new` | New loan (form) | loans > Add a loan |
| `14-loan-repayment` | Record a repayment (question) | loans > Repayment |
| `15-loan-link-sender` | Link a sender to a loan (sheet, name typed) | loans > Link |
| `16-subscriptions` | Subscriptions | D > Subscriptions |
| `17-subscriptions-empty` | No subscriptions yet | F > Subscriptions |
| `18-shop` | Smart Shop: weekly budget and list | D > Shop |
| `19-shop-pantry` | Smart Shop: pantry tracker | D, scroll |
| `20-shop-add-item` | Add a pantry item (form) | shop > Add |

## 7. Ask

Ask a question about my own money, or tell the app to change something.

Folder `07-ask/`, 9 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-ask-start` | Ask: suggestions | D > Search or ask |
| `02-ask-answer` | An answer (sample text from the demo) | D, send a question |
| `03-ask-search` | A search inside Ask | type a shop |
| `04-ask-change-undo` | A change it made, with what it was before | S > Chats > second chat |
| `05-ask-ai-question` | May it answer with AI? | S -JadeConsent ask |
| `06-ask-sign-in` | Ask needs an account (form, empty) | S, send a question |
| `07-chats` | Chats | S > Chats |
| `08-chats-empty` | No chats yet | F > Chats |
| `09-changes` | Changes made by the app | chats > Changes |

## 8. Month end and coming back

Close a month, and pick up again after time away.

Folder `08-month-end/`, 9 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-story-1` | Month story: first card, how did it feel? | D, on start |
| `02-story-2` | Month story: next card | D > Next |
| `03-story-3` | Month story: next card | D > Next |
| `04-story-last` | Month story: last card, start the new cycle | D > Next |
| `05-welcome-back` | Welcome back after a missed month | B lapsed |
| `06-welcome-back-long` | Welcome back after a long time, start fresh | B lapsed long |
| `07-old-numbers` | The old numbers, with the out-of-date note | > Show the old numbers |
| `08-bank-access-ending` | Bank access runs out soon | B consent soon |
| `09-bank-access-ended` | Bank access has run out | B consent expired |

## 9. Investing

Follow what I own and what I am watching.

Folder `09-investing/`, 18 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-portfolio` | Portfolio: value and holdings | D > Invest |
| `02-portfolio-charts` | Portfolio: return, concentration, currencies, sectors | D, scroll |
| `03-portfolio-empty` | No holdings yet | S > Portfolio on |
| `04-holding-add` | Add a holding (form) | portfolio > Add |
| `05-holding-edit` | Edit a holding | portfolio > a holding > Edit |
| `06-stock` | A holding's page: chart and return | D > AAPL |
| `07-stock-read` | The app's read and key stats | D, scroll |
| `08-stock-fund` | A fund: no company figures | D > VWCE |
| `09-price-target-new` | Price alert (form) | stock > alert |
| `10-price-target-hit` | A price target reached | D > AAPL |
| `11-how-it-watches` | How the app watches prices (sheet) | after the first alert |
| `12-watchlist` | Watchlist | D > Watchlist |
| `13-watchlist-discover` | Watchlist: Discover | D, scroll |
| `14-watchlist-empty` | Nothing on the watchlist yet | S > Watchlist on |
| `15-watch-add` | Add to watchlist, with search | watchlist > Add, -JadeMarketDemo |
| `16-basics` | The basics (list) | portfolio > The basics |
| `17-basics-topic` | The basics: one topic | basics > a topic |
| `18-invest-ai-question` | May it read stocks with AI? | S -JadeConsent invest |

## 10. Plans and limits

Find out what costs money. There is no price page or purchase screen in the app yet.

Folder `10-plans-and-limits/`, 3 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-free-modules` | Free: Portfolio locked in Modules | S -jadeTier free > Settings > Modules |
| `02-free-stock` | Free: a stock without live data | S -jadeTier free, Watchlist |
| `03-free-price-alerts` | Free: price alerts paused | S -jadeTier free > Price alerts |

## 11. Settings, privacy and account

Change my budget, protect my data, take it with me, or leave.

Folder `11-settings-privacy/`, 23 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-settings` | Settings: top | S > Settings |
| `02-settings-data` | Settings: your data, start over, about | S, scroll |
| `03-budget` | Budget | Settings > Budget |
| `04-profile` | Profile | Settings > Profile |
| `05-modules` | Modules | Settings > Modules |
| `06-categories` | Categories | Settings > Categories |
| `07-category-new` | New category (form) | categories > Add |
| `08-notifications` | Notifications | Settings > Notifications |
| `09-price-alerts` | Price alerts and targets | D > Notifications > Price alerts |
| `10-ai-and-data` | AI and your data | S > Settings |
| `11-ai-path` | One AI feature: what is sent | ai-and-data > a row |
| `12-backup-save` | Portable backup: choose a passphrase | Settings > Save a backup |
| `13-backup-replace` | Import a newer backup | Settings > Restore from a backup |
| `14-start-fresh-budget` | Start fresh and keep your budget? (question) | Settings |
| `15-start-fresh-banks` | Start fresh and keep your banks? (question) | D > Settings |
| `16-delete-everything` | Delete everything on this phone? (question) | Settings |
| `17-delete-account` | Delete your account (top) | S -JadeDeleteAccount |
| `18-delete-account-choice` | Delete your account: keep or erase the phone | scroll |
| `19-sign-out` | Sign out? (question) | D > Settings |
| `20-locked` | Locked: unlock with Face ID | S, lock on, relaunch |
| `21-locked-failed` | Locked: Face ID did not match | simulator non-matching face |
| `22-privacy-policy` | Privacy policy (top only) | Settings |
| `23-terms` | Terms of use (top only) | Settings |

## 12. Widgets, notifications and Shortcuts

Know where I stand without opening the app.

Folder `12-widgets-notifications/`, 7 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-widget-small` | Small widget | S, home screen |
| `02-widget-medium` | Medium widget | S, home screen |
| `03-widget-locked` | Widget when the app is locked | S, lock on |
| `04-widget-no-payments` | Widget before any payment | F, home screen |
| `05-widget-lock-screen` | Lock Screen widget | S, Lock Screen |
| `06-notification` | A notification (the test one) | Notifications > Send a test |
| `07-shortcuts` | The app's actions in Shortcuts | Shortcuts app |

## Variants

The main tabs again in dark mode, in German and at the largest text size.

Folder `variants/`, 18 pictures.

| Picture | Screen or state | Reach |
|---|---|---|
| `01-dark-overview` | Overview: dark mode | D, dark |
| `02-dark-history` | History: dark mode | D, dark |
| `03-dark-money` | Money (Plan): dark mode | D, dark |
| `04-dark-invest` | Invest (Portfolio): dark mode | D, dark |
| `05-dark-chats` | Chats: dark mode | D, dark |
| `06-dark-settings` | Settings: dark mode | D, dark |
| `07-german-overview` | Overview: German | D, german |
| `08-german-history` | History: German | D, german |
| `09-german-money` | Money (Plan): German | D, german |
| `10-german-invest` | Invest (Portfolio): German | D, german |
| `11-german-chats` | Chats: German | D, german |
| `12-german-settings` | Settings: German | D, german |
| `13-largest-text-overview` | Overview: largest text | D, largest-text |
| `14-largest-text-history` | History: largest text | D, largest-text |
| `15-largest-text-money` | Money (Plan): largest text | D, largest-text |
| `16-largest-text-invest` | Invest (Portfolio): largest text | D, largest-text |
| `17-largest-text-chats` | Chats: largest text | D, largest-text |
| `18-largest-text-settings` | Settings: largest text | D, largest-text |

## Will not be photographed, or only if it works

| Screen or state | Why |
|---|---|
| Bank list, bank working, connected and failed screens | Need a real sign-in and the live bank service. The demo refuses to connect. |
| Bank's own consent page and Enable Banking's pages | Outside the app, and a real bank. |
| Renewing a bank (Opening …) | Needs a real sign-in. |
| Create account and sign-in results (check your email, wrong password), Sign in with Apple | No real sign-in allowed. The empty forms are photographed. |
| Document camera for a receipt | The simulator has no camera. |
| Reading and waiting states (statement, receipt, Ask, summary) | On screen too briefly for a clean picture. Taken only if one holds still. |
| AI limit reached (statement, receipt, Ask, summary, stock read) | The answer comes from the server for a signed-in account. |
| Offline alert before sending | Needs a signed-in account with the network off. |
| Deleting your account: working, failed, deleted | Needs a real account. |
| Can't open the data on this device | Needs a damaged store. A normal use cannot reach it. |
| Voice question: listening | The simulator's speech model is not reliable. Taken if it works. |
| Voice answers from Siri | Need a paid Apple developer account. |
| Scheduled notifications (week, new cycle, cycle closed, check your left over, planned cost, bank access, finish setup, price target) | They arrive hours or days later. README gives their wording as text. |
| Price page, purchase, manage subscription | Not built. |
| Placeholder screens (Not built yet, module coming, sample data banner) | Left in the code, but no path in the app leads to them. |
| Privacy cover in the app switcher | A system view between two apps. Taken if it holds still. |

## Found while reading the code (not fixed)

1. The demo data, and the example text in the *Link a sender* sheet, use one full personal name as the sender on a loan. If it belongs to a real person it must go from the app and the repo. Until that is known, no picture shows it.
2. The demo signs in under a sample email address, which Settings shows. The pictures of Settings leave that row out.
3. Five messages in the investing screens say to sign in under *Settings → Banks*. Signing in is under *Settings → Account*.
4. The app has no page that says what Free, Plus and Max cost or contain. The words *Plus* and *Max* appear in setup, stocks and price alerts with nothing to tap.
5. The phone build treats everyone as Max for now (a temporary switch in the code), so the Free pictures need a launch flag.
6. From the code, three small texts stay English in every language: the loan count (*1 loan*), *applied* and *reverted* in Changes, and *synced* on a bank row. To be checked on screen in German.
