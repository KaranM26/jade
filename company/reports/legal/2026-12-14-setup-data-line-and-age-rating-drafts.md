# Two drafts for Karan: setup "what leaves the phone" line · App Store age-rating answers

2026-12-14 · General Counsel · **Drafts and issue-spotting, not legal advice. Nothing submitted or sent.**

## 1. Flow 15 §3 step 4 ("Where's your money?"): the one line (walk B13)

Source: Design's `f15-body.html` on `claude/co-design-2c8ffb` (commit 1e37865), step 4. The step has four
doors: bank (Plus), statement import, card statement, typing by hand. The facts below are from code read
on 2026-12-13/14: CSV/XLSX is parsed on the phone; PDF and photo parsing, AI sorting and the
treat suggestion are behind the D-legal-5 sheets; the bank connection goes through the `bank`
function to Enable Banking; `merchant-dict` lookup sends shop names to Jade's server when the user is signed in.

**EN**
> What you import or type is kept on this phone. A bank connection goes through Enable Banking (Finland)
> and {app}'s server. AI reads nothing unless you allow it. **How this is handled ›**

**DE (AT and DE are the same)**
> Was du importierst oder eintippst, wird auf diesem Handy gespeichert. Eine Bankverbindung läuft über
> Enable Banking (Finnland) und den Server von {app}. Eine KI bekommt nur etwas, wenn du es erlaubst.
> **So gehen wir damit um ›**

Why it is worded like this:
- **"Kept on this phone", not "stays on" or "never leaves".** Storage is local, but not everything stays on the
  phone: when signed in, shop names are checked against the shared shop list, and the exchange-rate call reveals
  the phone's IP address. "Kept" is a claim about storage, and storage is local, so it is true.
- **No "licensed" for Enable Banking.** Its FIN-FSA registration is still unverified (Karan's lookup).
- **"AI reads nothing unless you allow it"** is true only because the D-legal-5 gate is in place. Android must have the
  same gate before this line ships there.
- **The link** must open a page that lists every path, including the shop list, exchange rates and market data (C14).
  Until that page exists, link to the privacy policy, and that must be the new draft, not the old `legal.json`.
- **Bank door:** if bank sync is not in the build (C15, L2), drop the second sentence.
- Use the `{app}` token; never hardcode the name.

## 2. App Store age-rating questionnaire: draft answers (due 12 Jan 2027)

Source: Apple news "Upcoming: New age rating content descriptors in App Store Connect" (2 Nov 2026;
developer.apple.com/news/?id=yxkh08us, read in full 2026-12-14). The descriptor list comes from Apple's
"Age ratings values and definitions" page, read through a summary on 2026-12-14, so **labels are not
verbatim. Match them in the live form.** I could not confirm the answer options (None / Infrequent /
Frequent or Yes / No).

| Group | Descriptor | Answer | Basis |
|---|---|---|---|
| In-App Controls | Parental Controls | No | none in the app |
| | Age Assurance | No | no age check or estimation |
| Capabilities | Unrestricted Web Access | No | no in-app browser; no openURL/SFSafari found (code grep 2026-12-13). Ask's web search returns an answer, not browsing |
| | User-Generated Content | No | nothing a user writes is shown to other users. The shared shop list is name → category, not shown as content |
| | Social Media | No | |
| | Messaging and Chat | No | Ask Jade is a chat with an AI, not between people. **Watch:** if the form's definition includes AI chat, answer Yes |
| | Shared Location | No | no location API (2026-11-16 grep) |
| | Advertising | No | no ads |
| Mature Themes | Profanity or Crude Humor / Horror / Alcohol, Tobacco, Drugs | None | Merchant names such as a bar are the user's own data, not app content |
| | Dating and Relationships | No | no such feature, no companion (an 18+ minimum would apply if Yes) |
| Medical or Wellness | Medical or Treatment Info / Health or Wellness Topics | None | money only. **Watch:** if Ask Jade ever gives "financial wellbeing" or stress content, re-check |
| Sexuality or Nudity | all three | None | |
| Violence | all four | None | |
| Chance-Based | Gambling / Simulated Gambling / Contests / Loot Boxes | None / No | no betting, prizes or random purchases. Stock prices are not gambling under Apple's definition ("betting or wagering") |

**Likely result: 4+.** The content gives the lowest band.

**Decision for Karan (D-founder-6, open):** Jade's terms say **18+** (a contract with a money app, bank
connections, Plus subscription). The store rating describes content, not contract age, so a 4+ rating
does not break the terms. If you want the store to show 18+ as well, check whether App Store Connect
offers a "higher age rating" override (unverified). Never answer a descriptor untruthfully to reach 18+.
My recommendation: answer truthfully, keep 18+ in the terms and onboarding, and use the override if there is one.

Karan submits the answers himself (store answers are on the approval list). They are needed with the first
submission that includes the new descriptors, and in any case for every app by 12 Jan 2027.
