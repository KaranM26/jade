# Board memo · Product lens · meeting 1 · 2026-12-13

Lens: the Product lens (lenses.md). Sources: charter.md, brief.md, org.md, state/founder.md,
reports/founder/2026-12-13-testflight-friends/CHECKLIST.md, reports/founder/2026-11-22-simplify.md.
No numbers below are new; every one is from the brief or the files it cites. There is no conflict between the brief and the charter.

**Score 5/10 | Vote FUND IF**

## The one thing (one sentence)
Import your bank statement and Jade tells you, correctly, what you can spend each day until payday, with nothing leaving your phone.
The store lead line ("check the number on your own statements, free, no bank link") and the flip the price panel names (the number proven right over 1–3 cycles) already say this. The company's surface area does not: Max, Discover, Pulse, Treat ideas, research mode, market data, the savings tree, bank sync and Android parity all compete with it.

## A friend's first five minutes with today's build
They accept an App Store Connect invite (an odd first step for a budgeting app), install TestFlight, and open Jade. Onboarding is about 15 steps (package D, which cuts it to about 8, is not built). They meet screens for things they cannot have: Max is hard-coded (D-engineering-3), bank sync has no contract and is not on Free, and the assistant (half the product sentence) needs the sign-in they were told to skip. If they read the privacy text, it is the old one that Legal called materially inaccurate. If they import a CSV, the first payday figure comes from code with 38 confirmed discrepancies whose fixes (A + B) are built, uncommitted and never seen on a phone. Real feedback so far is n=1, and that person was confused by the tree copy. **Net: what it feels like is "a demo of a bigger app with locked doors", not "one number I trust".** The friend is asked to work around the product before they see it.

## What is strong
- The local, statement-first path works with no account, so the friends trial can test the one thing, and the privacy claim, in their purest form.
- Taste is present: Karan's rule ("easy and seamless not complicated"), a 317-rule logic audit, Swift-vs-Kotlin differentials, and Design drawing flows before code.
- The fixes are already designed: Flow 09 §10 (tier), Flow 14 (AI consent), and packages A–D. Execution is not the gap. Deciding is.

## Top 3 things that would kill it
1. **The first number is wrong or unclear.** Trust is the main reason personas would not pay (12 of 24). The 38 discrepancies include wrong budgets in reminders and −690 instead of 360 in a short first cycle. One wrong first number loses a friend for good.
2. **Seams the user can see.** Max screens the server refuses, a sign-in the user must avoid, bank sync that cannot happen, and a privacy text that does not match reality. Each one breaks the privacy-and-trust promise, which is the whole pitch.
3. **Building faster than deciding.** Ten departments have produced 19 open decisions, the oldest from 2026-11-15/16, and finished work is left unmerged (A, B, the Ask crash fix 5043352, Security's patch). The pipeline between department, Founder, Karan, phone and commit is where work gets stuck. One founder cannot review this volume.

## What to cut
- **For this trial and launch v1:** every entry point that is not the one thing. That means Max, research mode, Treat ideas (answer D-design-q1 "not at launch"), the bank-sync button while there is no contract, and the sign-in button in the friends build. A friend should not be able to reach a refusal.
- **In the company:** keep Founder, Engineering, Design and Legal running. Pause Radar and GTM press. Move Research from synthetic panels to friends' verbatim feedback. Finance works only on the entity, burn and runway questions. Ten departments → five active until the trial reports.
- **In the decision queue:** decide package C (D-engineering-6…10) as one sitting, since all five are "yes" recommendations. Park D-finance-7 and D-legal-6 behind "Max/research off at launch". 19 → about 8.

## Seams and what breaks there
| Seam | What breaks |
|---|---|
| App tier vs server entitlement | The UI promises Max and the server refuses it (D-engineering-3) |
| Signed out vs signed in | Signing in sends financial data to Anthropic with no tap (D-legal-5). Telling friends "don't sign in" is the only control |
| Bank's CSV vs Jade's parser | The friends' Austrian bank exports are untested; if the import fails, there is no number at all |
| Department → Founder → Karan → phone → commit | Built work sits uncommitted; nothing from A or B has been seen on a device |
| In-app text vs real data flows | The old privacy text contradicts the promise |
| iOS vs Android | Parity doubles every fix, and the Android sign-in bug is still open. The trial is iPhone only |
| Friend → Karan | "Tell me what confused you" has no script and no thresholds (D-gtm-4), so the trial produces anecdotes, not a verdict |

## Questions for the founder
1. Can you say the one thing in one sentence without the word "assistant"? If not, why does the trial hide the assistant?
2. Is bank sync part of launch v1 at all, given the €6,000/yr floor with no funding and Free having none? Or is "statements, no bank link" the product?
3. Which banks do the friends use, and has an export from each been imported?
4. What would a friend have to say after two weeks for you to call the trial a yes?
5. Will you clear package C and D-engineering-3 in one 30-minute sitting this week?

## Conditions (checklist)
- [ ] **Founder (Karan decides):** before the first invite, A + B are committed and Karan has walked a fresh, signed-out install on his own iPhone. The build is from a commit, not the working tree.
- [ ] **Engineering:** the friends build has no reachable sign-in, Max, bank-sync or Treat entry point. Check: on a fresh install, tap through every tab, and zero screens end in a refusal, paywall or sign-in wall. Ship the D-engineering-3 slice, or a TestFlight-only flag if Karan has not decided it.
- [ ] **Legal:** the bundled privacy text is replaced with a short, accurate signed-out statement, or Legal writes that the current text is not wrong for signed-out use. It is not lawyer-reviewed and is labelled as such.
- [ ] **Engineering:** CSV/XLSX exports from each friend's bank (list from Karan) import and give a payday figure that Engineering checks by hand against the statement.
- [ ] **Research + GTM:** a one-page feedback script (what is your number, do you believe it, what confused you, recorded verbatim) and go/no-go thresholds for D-gtm-4, both set before the invite.
- [ ] **Founder:** by the next board meeting, open decisions are ≤ 8, package C is decided, and Radar and GTM press are paused until the trial reports.
- [ ] **Design:** package D (onboarding about 8 steps, Overview with Spent + Budget) is drawn for the build after this one.
