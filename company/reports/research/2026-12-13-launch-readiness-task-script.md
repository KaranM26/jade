# Real-user task script for the friends pilot (Research, 2026-12-13)

**Real people only.** Karan plus 3-5 friends on TestFlight. The persona panels are synthetic and
prove nothing here. Five people find the big problems; they do not measure how common they are.

## Before you start
- One person at a time, 30-40 minutes, their own iPhone, you beside them or on a call.
- **Their money, their choice.** You sit with each friend and connect their real bank (D-founder-17).
  If it is refused or they prefer not, use their own statement file (CSV from the bank's website).
  Statement parsing and AI sorting can send payment text to Anthropic (the app asks first): say so
  before they choose, and let them say no. Write down which route they used. They type their own bank
  login; you do not watch or type it.
- Do not collect their numbers, screenshots, recordings or files. Note what happened, not amounts.
  TestFlight's "send screenshot" feedback would send you their finances: ask them not to use it.
- Run it on yourself first, with your own bank. Do not start friends while a "must" task fails for you.
- Run Karan and each friend on the same build. Write the build number down.

## What to say
"I'm testing the app, not you. Say out loud what you're looking for. I won't help unless you're
stuck; stuck is exactly what I need to see." Then read one task and stay quiet. If they ask, answer
"what would you try?". After 2 minutes stuck, help, and mark it **fail**.

## Tasks (read the sentence as written; never name a button)
| # | Job | Say this (EN) | Sag das (DE) | Watch for |
|---|---|---|---|---|
| T0 | J0 | "Before you put anything in: what happens to your data?" | „Bevor du etwas eingibst: Was passiert mit deinen Daten?“ | Can they find it and say it back correctly? Do they hesitate or refuse? |
| T1 | J1 | "Get the last three months of your spending into the app." | „Bring deine Ausgaben der letzten drei Monate in die App.“ | Where do they look first; file export confusion; do they know what arrived and which dates |
| T2 | J2 | "How much came in last month, and how much went out?" | „Wie viel ist letzten Monat reingekommen, wie viel rausgegangen?“ | Salary counted; own transfers; do they read any income as spend or the reverse |
| T3 | J3 | "Check that it understood what you paid for." | „Schau, ob die App verstanden hat, wofür du bezahlt hast.“ | Do they open a merchant to see its payments; cut-off names; when they give up |
| T4 | J4 | "Find something it put in the wrong place and fix it, for next time too." | „Finde etwas, das falsch einsortiert ist, und korrigiere es, auch für die Zukunft.“ | One or all; do they trust it stuck; do they look for undo. None wrong: pick one and ask them to move it |
| T5 | J5 | "You want to track something the app has no group for, like your dog. Set that up." | „Du willst etwas verfolgen, wofür es keine Gruppe gibt, z. B. deinen Hund. Richte das ein.“ | Do they expect to do it while sorting or in Settings |
| T6 | J6 | "Find that time you paid about 40 euros at a shop you name." | „Finde die Zahlung von ungefähr 40 Euro in einem Geschäft, das du nennst.“ | Search or scroll; result for a long bank text |
| T7 | J7 | "You paid a friend back in cash, 15 euros. Make the app know. Then: one payment shouldn't count, deal with it." | „Du hast einem Freund 15 Euro bar gegeben. Sag der App das. Dann: Eine Zahlung soll nicht zählen.“ | Delete vs exclude mix-up; do totals move as they expected |
| T8 | J8 | "Can you afford a 60 euro dinner on Saturday? How do you know?" | „Geht sich am Samstag ein Essen um 60 Euro aus? Woher weißt du das?“ | Which number they use; can they explain it; do they believe it |
| T9 | J9 | "What did you spend most on this month? Show me the payments." | „Wofür hast du diesen Monat am meisten ausgegeben? Zeig mir die Zahlungen.“ | Do parts and total make sense; can they get to last month |
| T10 | J10 | "Your pay day is different from what it thinks, and you get a 14th salary. Tell it." | „Dein Zahltag ist anders, und du bekommst ein 14. Gehalt. Sag der App das.“ | Where they look; does anything else change that they notice |
| T11 | J11 | "Something looks off in this number. What do you do?" | „Diese Zahl kommt dir komisch vor. Was machst du?“ | Do they find a way to fix it without you |
| T13 | J13 | "Is what the app says the same as your bank?" (they check in their bank app) | „Stimmt das mit deiner Bank überein?“ | Any difference: note the kind (missing row, double, pending, sign), not the amount |
| T14 | J14 | *3-5 days later:* "Bring it up to date." | *Nach 3-5 Tagen:* „Bring es auf den aktuellen Stand.“ | Doubles; were T4/T5 fixes kept; what made them open it, if they did at all |
| T12 | J12 | *Last:* "You're done with this app. Take your data and remove it all." | *Zum Schluss:* „Du willst die App loswerden. Nimm deine Daten mit und lösch alles.“ | Do they believe it is gone. **Deleting is real: ask first; if they want to keep using the app, stop at the confirm step.** |

## Score and pass
Ask after each task: "How easy was that, 1 to 5?" (1 = very hard, 5 = very easy).
Result: **done** (alone), **struggled** (alone, with a wrong turn or doubt), **fail** (needed help,
gave up, or believes something false).
A job passes when at least 4 of 5 people are done or struggled, the median ease is 4 or more, and
**nobody ends up believing a wrong thing about their money**. One such case blocks, whatever the score.

## Notes sheet (one per person)
Person: P__ · date · build __ · language DE/EN · iPhone model · data: live bank / own file · bank name

| Task | done / struggled / fail | Ease 1-5 | First place they tried | What they said (their words) | Believed something false? | Bug or confusion |
|---|---|---|---|---|---|---|
| T0 | | | | | | |
| T1 | | | | | | |
| T2 | | | | | | |
| T3 | | | | | | |
| T4 | | | | | | |
| T5 | | | | | | |
| T6 | | | | | | |
| T7 | | | | | | |
| T8 | | | | | | |
| T9 | | | | | | |
| T10 | | | | | | |
| T11 | | | | | | |
| T13 | | | | | | |
| T14 | | | | | | |
| T12 | | | | | | |

At the end, three questions: "What would stop you opening this next week?" · "What did you expect
that wasn't there?" · "What would you tell a friend it does?"
