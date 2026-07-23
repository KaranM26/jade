# Plan — notifications: the cycle retention loop

Read CLAUDE.md + HANDOFF.md first. This is the "reach out" layer from the journey map — the thing that
turns Finly's cycle rhythm (payday → pace → harvest) from screens you must remember to open into
moments that come to you. Client-first, config-driven, i18n + reduced-friction from day one.

## The one decision: local notifications, NOT push

**Recommendation: on-device local notifications (`@capacitor/local-notifications`), no server, no push.**
- Scheduled on-device from the user's own data. **Nothing leaves the device** — a perfect fit with
  Finly's local-first, privacy-is-the-product architecture. No APNs certs, no device-token registry,
  no notification server, no data egress, no new backend to run or secure.
- The only tradeoff: a local notification's text is fixed when it's scheduled, so it can go slightly
  stale between opens. **We solve that by rescheduling the upcoming window on every app open** —
  cancel Finly's pending notifications, recompute from current state, reschedule the next ~3 weeks
  with fresh numbers baked in. Someone who doesn't open for a while still gets the pre-scheduled
  cycle-anchored ones (acceptably stale). This is the standard pattern and it's robust.
- Push would mean a server that reads your finances to decide when to ping you — the exact thing
  Finly promises never to do. So push is off the table unless we ever add a genuinely server-side
  signal; the abstraction below leaves room for it without touching any rule.

## Architecture

- **`NOTIF_RULES` registry** — each rule is a self-contained descriptor that, given current state,
  returns zero or more notifications `{id, at, title, body}`. Adding/removing/reordering a nudge is a
  one-entry change (same pattern as `ONB_STEPS` / `MODULES` / `SETTINGS_PAGES`).
- **`notifyAPI` platform abstraction** — native → Capacitor `LocalNotifications`; web → best-effort
  Web Notifications (immediate only) or no-op. Rules never touch the platform; they just describe.
- **`rescheduleNotifications()`** — single entry point: check opt-in → ensure OS permission →
  `cancelAll()` Finly's pending → collect from enabled rules → schedule the soonest ~32 (iOS caps
  ~64 pending; stay well under). Called on boot (after data load), after budget/cycle edits, and
  after the monthly check-in.
- **Stable numeric ids** per rule+occurrence (iOS requires int ids) so cancel/replace is clean and we
  never touch a notification another app scheduled.

## The nudge menu (cycle-anchored, computed from `cycle_day` + data)

Ship the clean cycle-anchored three first; the pace/bill ones need a little more logic.

1. **Cycle start / payday** — "New cycle — about {CUR}{X} to work with." Fires on cycle-start day.  ← M1
2. **Weekly safe-to-spend** — "{CUR}{Y} safe to spend this week." The core habit; weekly.            ← M1
3. **Cycle close / harvest** — "Your cycle just closed — open Finly to harvest your tree."           ← M1
4. **Near the edge** — "Careful — {CUR}{Z} left with {N} days to go." Scheduled only when the pace
   projection says they're heading tight (computed on open).                                          ← M2
5. **Bill heads-up** — "Your {label} (~{CUR}{amt}) is due this week." From fixed costs w/ known timing.← M2
6. Later: subscription renewals, savings-goal milestones, "income hasn't landed yet."

All copy through `t('notif.*')`, EN + DE, `checkStrings()` clean.

## Permission + opt-in

- Onboarding already stores the opt-in at `finly_notify_<uid>` (the M5 nudges step). First real enable
  requests the OS permission (`LocalNotifications.requestPermissions()` native / `Notification.request`
  web). If denied, we degrade silently and the Settings toggle reflects it.
- **Settings → new "Notifications" page** (mirrors Monarch's Notification settings): a master switch +
  per-nudge toggles (persisted in localStorage), and a note if OS permission is off with a path to fix.

## Extensibility (the recurring requirement)

- Rules are data → new nudge = one entry.
- Copy is `t()` → a new language is already a data-only add.
- `notifyAPI` is a seam → a future channel (push, email digest) slots behind it without touching rules.
- Per-rule enable flags are data → the Settings page renders itself from the registry.

## Native dependency (Karan runs these)

`npm i @capacitor/local-notifications` then `npx cap sync ios`. Until that's done the code degrades to
web/no-op — **fully testable in the browser and it lights up automatically once synced** (no code
change). iOS also needs the notifications capability (Xcode adds it on first schedule / via the plist).

## Out of scope (v2+)

Remote push, any notification server, rich/actionable buttons, quiet-hours scheduling windows
(add in M3 if wanted), badge counts.

## Build order

- **M1** — `notifyAPI` + `NOTIF_RULES` + `rescheduleNotifications` + permission flow + rules 1–3 +
  reschedule-on-boot + Settings "Notifications" page + i18n. Degrades gracefully w/o the plugin.
- **M2** — pace + bill rules (the state-computed ones).
- **M3** — polish: quiet hours, "test notification" button, per-rule copy tuning.

M1 is the keystone: once the abstraction + registry + reschedule loop exist, every later nudge is one
registry entry — which is the whole point.
