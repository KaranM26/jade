# Apple 5.1.2(i) third-party-AI consent · age-rating questions

2026-11-16 · General Counsel (lead, no staff) · **Issue-spotting, not legal advice.**
Asked by Radar (sweep 2026-11-16, items 2–3). Guideline text as quoted by Radar from
developer.apple.com/app-store/review/guidelines (fetched 2026-11-16).
**Date corrected 2026-11-19:** Radar (reports/radar/2026-11-19-sweep.md) dates the rule to 13 Nov 2025
(TechCrunch, secondary — confirm on Apple's page), so it has been in force ~1 year; not 16 Oct 2026.
Apple news ?id=hx9s63c5 is a 2020 ATT post — do not cite it. Verdict unchanged.

## 1. 5.1.2(i): "disclose … third-party AI, and obtain explicit permission before doing so"

**What Jade has today (code read 2026-11-16):**
- Disclosure: only inside the bundled privacy policy (`native/ios/JadeApp/Sources/JadeUI/Legal/legal.json`,
  Android `app/src/main/assets/legal.json`), the same text as `web/privacy.html`: "a summary … is sent
  from your device to Anthropic's API". That policy is already known to be incomplete (2026-11-12 redline).
- Permission: **no AI permission prompt found on either platform.** The only "consent" strings are for the
  bank connection (Android `strings.xml:65-69, 513-560`, `OverviewScreen.kt`); iOS grep for consent/Anthropic
  hit only `legal.json` and `Classifier.swift`.

**Verdict: does NOT meet 5.1.2(i) as quoted. Launch-blocking for the App Store (new gate).**
A link to a policy is disclosure, not "explicit permission before" sharing.

**What would meet it (draft for Design/Engineering, both platforms):**
1. A just-in-time sheet before the **first** call of each AI path in the launch build: Ask Jade, PDF statement
   parse, receipt parse, AI categorisation (and suggest-treat if it ships). Names the recipient
   ("Anthropic, an AI provider in the US"), what is sent, that it is not stored by Jade / not used for training
   (only once the Anthropic DPA is read — L8), and two equal buttons: Allow / Not now.
2. Stored per path; revocable in Settings ("Where your data goes", which C14 needs anyway).
3. **Not now must not break the app**: AI categorisation falls back to the on-device rules; PDF import falls
   back to CSV/XLSX; Ask Jade stays locked. If any AI path runs **automatically today** (e.g. categorize on
   import), it must wait for the permission. Engineering to confirm which paths fire without a tap.
4. Copy goes through Legal (claims) and Design (flow, /journey first — charter non-negotiable 6).

**Privacy promise:** this narrows nothing and widens nothing: it adds a gate in front of paths
the promise already allows. No charter change. GDPR legal basis stays contract (Art. 6(1)(b)) for
features the user asks for; Apple's "permission" is a store rule, not a switch to GDPR consent —
lawyer to confirm the policy wording does not muddle the two (L4).

### Addendum 2026-11-26 — AI calls that fire without a tap (Engineering, `reports/engineering/2026-11-23-weekly/README.md`)
These are the calls the permission sheet must hold back until the user allows that path:

| Call | Fires on | Gate it behind | Fallback when "Not now" |
|---|---|---|---|
| ask-finly recap check-in | app launch when a recap is pending (iOS JadeRootView.swift:546→:735; Android MainActivity.kt:353→:306) | Ask Jade permission | recap without the AI line |
| categorize | every bank write, launch sync, after statement import (iOS :539/:547/:242; Android :353, BankUI.kt:145/154, AddData.kt:268) | AI categorisation permission | on-device rules + merchant dictionary |
| suggest-treat | **every data revision** (iOS JadeRootView.swift:575→:635; Android MainActivity.kt:356→TreatModel.kt:26) | its own permission, or the Ask Jade one | iOS: Apple on-device model; **Android: none → hide the card** |
| ask-finly chat re-send | after sign-in (AskModel.swift:163; AskUI.kt:251) | Ask Jade permission | keep the draft, do not send |
| merchant-dict lookup | inside categorize (not a model, not AI) | not a 5.1.2(i) path; disclosed in the policy | — |

Verdict sharpened: suggest-treat and the recap check-in send financial data to Anthropic **with no
user action at all** — the clearest 5.1.2(i) breach and the first two to gate. Tap-only paths (chat
send, cycle summary, concierge, receipt server read, statement PDF/image parse) need the sheet at
first tap. iOS parse-statement `.task` preload is unconfirmed (StatementImportSheet.swift:62).

## 2. Age-rating questions (dating/relationships, shared location) — answers due 12 Jan 2027

- **Dating / relationships:** no such feature. Answer no.
- **Shared location:** no location API found in either app (grep for CoreLocation/CLLocation and Android
  location permissions: no hits, 2026-11-16). Answer no.
- **Watch item (unverified):** Apple's age-rating set also asks about in-app chat / AI-generated content
  capabilities. Ask Jade is an AI chat. Answer truthfully that the app has an AI assistant; terms already
  say 18+ — check whether an 18+ rating is wanted for a money app with bank sync (Karan's call).
- Store answers are submitted by Karan (approval list).

## Gates
Add to GTM's launch gates: **G13 — AI permission sheet per 5.1.2(i), iOS + Android parity** (Android:
Play's AI/User Data policy likely wants the same; unverified). Blocks external TestFlight if Ask Jade or
AI parsing is in the cohort build.
