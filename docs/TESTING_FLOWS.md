# Testing flows 01 / 02 / 03 + motion layer II

Written 2026-08-02. Everything below runs in the browser at `http://localhost:5173/app.html?demo=1`
after `npm run serve`. Open the console (⌥⌘J in Chrome, ⌥⌘C in Safari with dev tools on).

## Why you need this file

Demo mode deliberately hides most of the new work:

| Feature | Visible in `?demo=1`? | Reason |
|---|---|---|
| Stale banner | **yes** | demo's bank last synced 2026-06-21 → 42 days → over the 7-day threshold |
| Motion layer II | **yes** | — |
| Verdict hero (Form A/B/over) | no | demo has a bank balance, so the *balance* hero renders instead of the budget one |
| Setup card + setup nudge | no | explicit `if(DEMO)return false` — flow 01 spec §8 requires demo never shows it |
| Trust screen | no | demo has 2 bank connections, so the first-connect gate is skipped |

The snippets below override that for inspection only. **Nothing here changes stored data** —
every one is undone by a page reload.

---

## Flow 03 · the verdict

The budget hero only renders when there is no bank balance. Drop the balances first:

```js
BANKCONN.forEach(c => c.balance = null); renderCycle();
```

Now force each form. `heroMood` is a top-level function, so it can be reassigned live:

```js
// Form A — payday. Leads with the whole cycle budget.
heroMood = () => 'shape';   renderCycle();

// Form B — the verdict. The sentence the product exists to say.
heroMood = () => 'verdict'; renderCycle();

// Over budget. One factual sentence, no adjective, fixed-costs line suppressed.
heroMood = () => 'over';    renderCycle();
```

The 17:00 tilt (label sharpens from `A DAY` to `LEFT FOR TODAY`):

```js
heroMood = () => 'verdict';
Date.prototype._gh = Date.prototype.getHours;
Date.prototype.getHours = () => 18;   // pretend it is evening
renderCycle();
// undo:
Date.prototype.getHours = Date.prototype._gh; renderCycle();
```

German, for the line-length check (the German is ~20% longer everywhere):

```js
setLang('de');   // and setLang('en') to go back
```

**Staleness** already fires in demo — the amber banner above the hero. To see it clear:

```js
BANKCONN.forEach(c => c.last_synced = new Date().toISOString()); renderCycle();
```

To see the `as of {date}` marker on the hero itself, keep the data stale and force a
verdict form — the marker only appears when the number has stopped being current.

---

## Flow 01 · the setup card and checklist

```js
// the card, above the hero
setupNeeded = () => true; renderCycle();

// the four-row checklist (works in demo as-is)
openSetupChecklist();
```

The checklist reads real state, so in demo the bank row shows **connected** and the others
**not started**. To watch a row flip, add a manual transaction and reopen it.

**Dismissal behaviour** — this one writes to localStorage, so it is worth doing on a real
(non-demo) account, or clean up after:

```js
localStorage.getItem('finly_setup_v1');    // inspect
localStorage.removeItem('finly_setup_v1'); // reset
```

**Onboarding steps 3 and 4** (situations, and the live income line):

```js
startOnboarding();
```

Step 3 · each goal states the situation then what Jade does differently.
Step 4 · type an income and watch the `≈ €X a day` line appear under the field; clear the
field and it disappears again. Switch to `setLang('de')` first to check the two-line wrap.

---

## Flow 02 · the trust screen

```js
TRUST_PASSED = false; BANKCONN = [];
openImportModal(); setImportTab('bank');
```

You should get the trust screen, **not** the bank picker. Check:

- the on-device sentence leads, alone, in its own tinted block
- four facts under it in plain language
- **“How can the data stay on my phone?”** opens the architecture sheet — including the
  trade-off stated plainly (lose the phone with no backup and the data is gone)
- **“Import a statement instead”** reaches the statement tab in one tap
- “Continue to your bank” → the picker

The sheet on its own:

```js
trustHowSheet();
```

**No-match escape** — type nonsense into the bank search box; the empty state should offer
the statement rail rather than dead-ending on “No banks match.”

**Free-tier pane** (paywall plus the free rail beside it):

```js
entTier = () => 'free'; BANKCONN = []; renderBankPane();
```

**Not testable in the browser:** the real consent round-trip (system Safari → bridge page →
`com.karan.finly://` deep link). That needs `npm run device`. None of its logic changed —
only the copy shown while `finalizeBankConnect()` runs.

---

## Flow 04 · trust and correct

The review card only appears above a threshold — **≥5 unplaced rows, or ≥10% of cycle spend**.
Demo data is fully categorised, so nothing shows until you break some rows on purpose:

```js
// unplace six transactions
TX.slice(0,6).forEach(x => x.category = 'other'); renderCycle();
```

You should get an amber card naming the count and the amount. Then:

```js
// the single-large-row case — one transaction at >10% of the cycle
TX.forEach(x => x.category = 'groceries');
TX[0].category = 'other'; TX[0].amount = Math.abs(TX[0].amount) * 8;
renderCycle();
```

That should *also* raise the card, on the share test alone — this is the case that actually
distorts the number, and it is the reason the second threshold exists.

**Below threshold must be silent:**

```js
TX.forEach(x => x.category='groceries'); TX[0].category='other'; renderCycle();  // expect: no card
```

**The filtered sheet** — tap “Sort them out”, or:

```js
openCategorizeModal({onlyUnplaced:true});
```

Check: only unplaced merchants, **largest first**, each row showing count and total so the size
of the decision is visible before it is made. Setting a category should raise the
“will put {merchant} in {category} from now on” toast — the promise that the second correction
won't be needed.

**Dismissal is until the next import**, not forever:

```js
reviewDismiss();                          // card goes
renderCycle();                            // still gone
TX.push({...TX[0], id:'test-'+Date.now(), category:'other'}); renderCycle();  // returns
```

**Escaping check (§9 item 8)** — a merchant name with a quote must not break the inline handler:

```js
TX[0].merchant = "Barbara's Flowers \"Ltd\""; TX[0].category='other';
openCategorizeModal({onlyUnplaced:true});
```

The row must render the name intact and still be clickable.

---

## Flow 05 · ask Jade

Open the AI tab. **The empty state must appear with the chat counter unmoved** — it is computed
locally and must never call the edge function.

Check three things:
- an **opener** stating a real fact about this cycle (pace, days left) — not a greeting
- three **questions** under `ASK`
- two **tasks** under `DO`, styled as visibly different objects — accented and raised, because
  questions get answers and tasks change the app

```js
// force the no-data fallback (never a blank box)
const _tx = TX; TX = []; renderAIChat();
TX = _tx; renderAIChat();
```

**The undo.** Ask Jade to change something — “set my income to 2600” — then check the AI bubble
carries a one-line `field: before → after` diff and an Undo button. Or simulate:

```js
AI_UNDO = {fields:['income'], before:{income:2400}, after:{income:2600}};
renderAIChat();
```

Tapping Undo must restore the value **and post a “Reverted” line into the thread** — the
transcript stays honest about what happened.

The disclaimer under the input is persistent and must be present in both languages
(`setLang('de')`).

---

## Flow 06 · cycle close and recap

Demo has no closed cycles yet, so fabricate a history. **This writes only to the in-memory
array — a reload clears it.**

```js
CYCHIST = [
  {start:'2026-05-01', end:'2026-05-31', budget:1400, actual:1250, verdict:'under',
   top:[{category:'groceries',amount:420},{category:'transport',amount:180},{category:'fun',amount:150}]},
  {start:'2026-06-01', end:'2026-06-30', budget:1400, actual:1310, verdict:'under',
   top:[{category:'groceries',amount:520},{category:'fun',amount:210},{category:'transport',amount:160}]},
  {start:'2026-07-01', end:'2026-07-31', budget:1400, actual:1180, verdict:'under',
   top:[{category:'groceries',amount:380},{category:'transport',amount:220},{category:'fun',amount:190}]}
];
localStorage.removeItem('finly_recap_seen');
RECAP_ROW = CYCHIST[CYCHIST.length-1]; RECAP_IDX = 0; renderRecap();
```

Page through with the button. Check:
- **card 1** one number, no adjective
- **card 2** the three biggest, plus which moved most against the previous cycle
- **card 3** appears *only* if a merchant repeated ≥6 times — its absence is correct behaviour,
  not a bug
- **card 4** the streak, plus the best run

```js
streak();   // expect {current:3, best:3, total:3}
```

**A break must reset the run but keep the best:**

```js
CYCHIST[1].verdict = 'over'; streak();   // expect {current:1, best:1, total:3}
```

**Seen-once behaviour** — dismissing at any card counts as seen:

```js
recapDismiss();
maybeRecap();                 // nothing — correct
localStorage.removeItem('finly_recap_seen'); maybeRecap();   // returns
```

**A thin cycle must produce no recap at all** — `closeCycle()` refuses below 4 transactions, so
a two-transaction cycle never enters history in the first place.

> The streak is the success signal and is **on-device only**. Worth confirming with the network
> inspector open through a full close: nothing about it should appear in any request.

---

## Flow 07 · lapse and return

All three states are guarded on `DEMO`, so `lapseState()` returns `null` in demo. Override:

```js
DEMO = false;
BANKCONN.forEach(c => c.last_synced = '2026-06-15T08:00:00Z');   // ~7 weeks
renderCycle();
```

Expect **Welcome back** to *replace* the hero — three lines, one button. Check the wording
contains nothing about how long you were away.

```js
WB_OVERRIDE = true; renderCycle();    // "Show the old numbers anyway" — hero returns, still dated
WB_OVERRIDE = false; renderCycle();
```

**The ladder** — each threshold in turn:

```js
const set = d => { const iso=new Date(Date.now()-d*864e5).toISOString();
  BANKCONN.forEach(c=>c.last_synced=iso); renderCycle(); };
set(2);    // nothing at all
set(8);    // stale banner + dated hero
set(45);   // welcome back replaces the hero
set(200);  // welcome back + "start fresh"
```

**Consent expiry** — banner from T-14, and nothing once already expired:

```js
BANKCONN[0].valid_until = new Date(Date.now()+10*864e5).toISOString(); renderCycle(); // banner
BANKCONN[0].valid_until = new Date(Date.now()-1*864e5).toISOString();  renderCycle(); // none — repair route leads
```

**Slot priority — only ever one occupant.** Force several at once and confirm exactly one shows,
in the order welcome-back > setup > consent > stale > review:

```js
setupNeeded = () => true;
BANKCONN.forEach(c => c.last_synced = '2026-06-01T00:00:00Z');
BANKCONN[0].valid_until = new Date(Date.now()+5*864e5).toISOString();
TX.slice(0,6).forEach(x => x.category='other');
renderCycle();     // expect: welcome-back ONLY
```

Reload to restore demo (`DEMO` is re-read from the URL).

---

## Motion layer II

All of it respects `prefers-reduced-motion`. Toggle that in Chrome:
DevTools → ⌘⇧P → “Emulate CSS prefers-reduced-motion”.

| What | How to see it |
|---|---|
| Scroll reveal | Scroll down the Overview — sections past the 8th rise as you reach them |
| Pressure | Press and hold a card or quick tile; it drops an elevation rung, not just scale |
| Rail grow | Switch tabs away and back — the cycle rail's bars rise from the baseline, left to right |
| Sheet spring | Open any modal — the card springs, the backdrop only fades |
| Skeleton | `document.querySelector('.hero-amount').classList.add('skel')` |
| Icon micro-motion | `document.querySelector('.bnav-item svg').classList.add('ico-attn')` |

With reduced motion on, **every one of those must go still — and nothing may disappear.**
The `.reveal` rule is the one that would bite: it has to land at `opacity:1`, not merely lose
its transition. That is the specific thing to check.

---

## Known gaps (deliberate, tracked in HANDOFF.md)

- `markDelta()` exists but is unwired — needs a previous-cycle value nothing stores yet
- Flow 01 G13: Settings cannot re-request notification permission after a denial
- Flow 02: the bank door's description doesn't carry the tier consequence; “bank returned no
  accounts” is still an `alert()` rather than a pane state
