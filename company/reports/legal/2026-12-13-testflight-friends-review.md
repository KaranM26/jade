# TestFlight friends round (D-founder-11): Legal review

2026-12-13 · General Counsel (lead, no staff) · **Issue-spotting, not legal advice.**
Reviewed: `reports/founder/2026-12-13-testflight-friends/CHECKLIST.md`. I read the iOS code directly
on 2026-12-13 to check what the app sends when nobody signs in.

## 1. Is the §5 friend message + bundled privacy text enough? **APPROVE IF** (3 fixes)

**What the code shows with no sign-in:** every Jade server call goes through `CloudClient.invoke`. That
function throws `notSignedIn` when there is no session (`JadeCore/Cloud.swift:259`). This covers
ask-finly, categorize, suggest-treat, parse-statement, parse-receipt, merchant-dict and bank. So
without an account no financial data leaves the phone. **One exception:** `FX.swift:25,173` makes a bare
GET to `api.frankfurter.app` (ECB exchange rates) when the Savings or Portfolio screens open and when
foreign rows are converted. Per the code comment and the request it builds, it sends no amount, merchant
or currency, only `from=EUR`. Frankfurter still sees the phone's IP address. That is minor, but it is
personal data, and the bundled policy does not mention it.

For a handful of friends on **internal** TestFlight, a short plain message is a reasonable first
round. Its points need to be true. Fixes:

1. **Close the "please don't sign in" gap.** It is only a request. If one friend signs in anyway, the
   three no-tap calls send their real statements to Anthropic. The bundled policy is the old,
   incomplete one, and there is no permission sheet (5.1.2(i), D-legal-5). Preferred fix: **hide the
   sign-in entry in this TestFlight build** (Engineering, small change). Minimum fix: add to the message:
   "If you sign in, some of your data goes to an AI service (Anthropic, US) to sort and summarise it.
   Please don't, for this round."
2. **Say what Apple tells Karan.** Internal testers are App Store Connect users, so Karan sees their
   name and Apple ID email. TestFlight also gives him installs, sessions and crash logs (Apple
   TestFlight & Privacy page, read 2026-11-12, re-check). Add: "Through TestFlight Apple shows me your
   name, email, crash reports and how often you open the app. Nothing else."
3. **Exit and deletion line.** Add: "You can stop any time. Tell me and I'll delete anything you've sent
   me." Line 4 ("Your data stays encrypted on your phone. I can't see it.") is true without sign-in.
   Keep it, and do not add "nothing leaves your phone" (the FX call).

Not needed for this round: the formal tester notice (it waits on the entity and a lawyer), Beta App
Review, 5.1.1(ix) (internal testing has no review), and account deletion (no accounts are made). These
**come back the moment** anyone signs in, the group goes external, or anyone joins who is not a friend.

Security note, not Legal's: give friends the lowest App Store Connect role, because they will see the
app's App Store Connect record.

## 2. Export-compliance answer: **APPROVE** "exempt, OS encryption only" → `ITSAppUsesNonExemptEncryption = NO`

Code: encryption is Apple's CryptoKit `AES.GCM` and CommonCrypto (`JadeStore/JadeStore.swift:2-3,131-170`).
`Security` is used for the Keychain, and network calls use `URLSession` HTTPS. I found no third-party
crypto library and no Package.swift dependencies.

Apple, "Complying with Encryption Export Regulations", read 2026-12-13 via the docs JSON:
"Typically, the use of encryption that's built into the operating system—for example, when your app
makes HTTPS connections using URLSession—is exempt from export documentation upload requirements."
Apple's page on the `ITSAppUsesNonExemptEncryption` key, also read 2026-12-13, says to set it to NO
when the app "only uses encryption that's exempt".

- In App Store Connect: choose the answer that says the app uses only encryption that is exempt or
  built into Apple's operating system, with no proprietary or non-standard algorithms. **I could not
  read the exact option label** (Apple does not publish it). Karan should pick the "none of the
  above / exempt" path in the live dialog, not the "standard algorithms in addition to Apple's OS"
  option.
- Then set `ITSAppUsesNonExemptEncryption` = NO in Info.plist (Engineering), so the question is not
  asked for every build.
- Caveat 1: Apple's example names URLSession, not CryptoKit. CryptoKit is an Apple OS framework, so I
  read it the same way. That is my inference, not Apple's words.
- Caveat 2: Apple says exempt apps "might alternatively be required to submit a year-end
  self-classification report" to the US BIS. My understanding, from memory and unverified, is that
  BIS's 2021 rule removed that report for most mass-market items. Added to the lawyer list.
- Caveat 3: Apple's help page says France controls encryption apps, including "Secure Storage".
  This does not matter for friends in Austria. Before a store launch, either leave France out of the
  release or check with ANSSI (L12, new).
