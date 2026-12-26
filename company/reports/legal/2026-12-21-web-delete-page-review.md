# Web page for deleting an account (D-founder-5)

_Legal · 2026-12-21 · for Design (`web/delete-account.html`, claude/co-design-a0a486 @ 197684f0). Issue-spotting, not legal advice. The page is a draft and is not published._

**Verdict: APPROVE IF** the wording below goes in and the three "before publishing" items are done.

## Wording to change

| # | Where | Why | English | German |
|---|---|---|---|---|
| 1 | How long it takes | GDPR Art. 12(3): tell the person what was done "without undue delay and in any event within one month". 30 days can be longer than a month (February). | "We delete your account and confirm it by email as soon as we can, at the latest one month after your request." | „Wir löschen dein Konto und bestätigen es dir per E-Mail so schnell wie möglich, spätestens einen Monat nach deiner Anfrage.“ |
| 2 | Without the app, last sentence | A sender address can be faked. As written, we could delete before the owner has answered. | "We email that address to check it's you. Answer that email, and we delete the account." | „Wir schreiben an diese Adresse, um zu prüfen, dass du es bist. Antworte auf diese E-Mail, dann löschen wir das Konto.“ |
| 3 | Payment records line | Drop it. See answer 2. | (none) | (none) |
| 4 | Merchant names line | "Anonymous" is a legal claim we avoid until the lawyer has looked (as in the 12-14 consent review). Change the app string too (`DeleteAccountUI.swift:53`). | "Merchant names already in the shared list, with a count and no link to you" | „Händlernamen, die schon in der gemeinsamen Liste sind, mit einer Anzahl und ohne Bezug zu dir“ |
| 5 | What we keep, new line, only if the Supabase plan has backups | Deleted rows stay in backups until those expire. | "Copies in our server backups, until they expire after [N] days" | „Kopien in unseren Server-Backups, bis sie nach [N] Tagen ablaufen“ |
| 6 | What is on your phone, after "removes it from your phone" | Exported backup files survive an uninstall. | "Backups you saved yourself stay where you put them." | „Backups, die du selbst gespeichert hast, bleiben, wo du sie abgelegt hast.“ |
| 7 | Last line | A name alone is not enough. See answer 4. | "Jade is run by [OPERATOR NAME]. Legal notice · Privacy policy" (two links) | „Jade wird betrieben von [NAME DES BETREIBERS]. Impressum · Datenschutzerklärung“ |

## Answers

1. **Period:** one month from the request, covering the deletion and the confirmation. An extension of two months exists for complex requests; do not advertise it. The policy's "We reply within one month" is compatible; Legal will align it.
2. **Payment records:** drop the line. Our server holds only a plan record (tier, source, expiry) and `delete-account` already deletes it, so the line would be untrue. Apple and Google take the payments. Tax retention (Austria 7 years, BAO § 132; Germany 8 years for vouchers and 10 for books, AO § 147(3)) applies to the operator's own books, such as store payout reports. A tax adviser should confirm that those reports name no customers.
3. **The two added lines:** both are right to have. Uninstall needs change 6. For hidden Apple addresses, replying only to the Apple address is the correct check. Add where to find it: "iPhone Settings → your name → Sign in with Apple → Jade" (check the path on a current iPhone).
4. **Operator:** Germany (§ 5 DDG) and Austria (§ 5 ECG) ask commercial services for a name, a postal address and an email address, easy to reach. A link to one Impressum page does that; the address need not be on this page. This makes a postal address public, so it is Karan's choice (L7). Whether a service address is enough is a question for the lawyer.
5. **Rest of the wording:** fine in both languages. Google asks that the page name the app or developer as on the store listing, make the steps prominent, and accepts an email request.

## Before publishing

1. **BLOCKING, updated 2026-12-26: Security says a by-hand procedure cannot delete the merchant votes, because the stored salt cannot be read back. The page needs an operator version of `delete-account` first. Do not publish before that exists.** Original condition: **a written manual procedure (Security).** `delete-account` only deletes the signed-in caller. An email request has no session, so someone must do the same steps by hand: revoke the bank sessions, delete the merchant votes (needs the server salt), the three tables, then the login. Without it we promise something we cannot yet do reliably.
2. **Apple relay.** Apple forwards mail only from sender addresses registered in the developer account, with SPF or DKIM. Register the privacy address and send one test, or Apple users never get our reply.
3. **Blanks filled by Karan:** privacy address, operator name, Impressum page, Supabase plan (for line 5).

Later, before Plus is sold: decide how the RevenueCat customer record is deleted. `delete-account` does not touch it.

## Sources (read 2026-12-21)

- https://gdpr-info.eu/art-12-gdpr/ and https://gdpr-info.eu/art-17-gdpr/ (reprint)
- https://www.gesetze-im-internet.de/ddg/__5.html · https://www.gesetze-im-internet.de/ao_1977/__147.html (primary)
- https://www.jusline.at/gesetz/ecg/paragraf/5 · https://www.jusline.at/gesetz/bao/paragraf/132 (reprint)
- https://support.google.com/googleplay/android-developer/answer/13327111 (primary)
- https://developer.apple.com/help/account/configure-app-capabilities/configure-private-email-relay-service/ (primary, read as a search summary)
- https://supabase.com/docs/guides/platform/backups (primary, read as a search summary: Pro keeps 7 days of daily backups; the free plan is reported to have none)

## Not verified

Our Supabase plan; how long server logs keep IP addresses after deletion; § 25 MedienG (page did not load); Slovenia and Denmark.
