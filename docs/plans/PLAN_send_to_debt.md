# Prompt for Claude Code — "Send to Debt": link a sender to a debt

Copy everything below the line into Claude Code. Read CLAUDE.md and HANDOFF.md first. Client-only (app.html), no edge functions, no migrations, nothing to deploy. Test in `app.html?demo=1` (demo has the "Sister" debt + transfers).

---

Build the debt-link feature: a person's transfers auto-feed a debt instead of polluting income/spending. Example: a family member sends money toward the user's credit-card bill every month; each transfer must (a) never count as income, (b) increase the "owed to them" debt balance automatically. Symmetrically, transfers the user sends them should be able to count as repayments.

## Data model

On each debt row (local `debts` table): `linked_keys: string[]` (merchant keys via `cleanMerchant`) and `link_repay: boolean` (default true — outgoing transfers to a linked key count as repayments). Every transaction/income row consumed by a link gets `debt_linked: <debtId>` set — this is the idempotency marker; a row with `debt_linked` is NEVER processed again, by anything.

## Creation paths (both, same underlying helper `linkSenderToDebt(debtId, key, backfill)`)

1. **Find & edit**: new button in the "Apply to selected" box: "Send to debt…" → small picker modal listing existing debts + "New debt…". Works on selected income AND expense rows; learns `linked_keys` from the selected rows' merchant keys.
2. **Debt module**: per-debt "Link a sender…" button → input with datalist of recent income labels.

On creation, offer backfill: show count + total of existing unprocessed matching rows ("Found 4 past transfers totalling €2,140 — add them to this debt?"). Backfill respects the idempotency marker and sets `excluded:true` on every consumed row.

## Auto-apply on new data

`applyDebtLinks()` — mirror the shape of `applyExcludeRules()`: called on boot and after sync/import (same call sites). For each unprocessed row whose merchant key matches a `linked_keys` entry:
- **Income row** → `excluded:true`, `debt_linked`, debt `balance += amount` (and `principal += amount`).
- **Expense/outgoing row** (only when `link_repay`) → `excluded:true`, `debt_linked`, `balance = max(0, balance - amount)`.
- Round to cents; persist debt + row updates via `eq` filters only; update in-memory arrays; if the Debt tab is visible re-render.

## UI

- Debt card: show linked senders as small chips ("↔ milo anselm varnholt ✕") — ✕ unlinks (stops future auto-apply; already-consumed rows stay as they are, note this in the confirm text).
- Rows consumed by a link show a small tag ("→ debt") in Find & edit and drill-downs, alongside the existing "not counted" tag.
- The AI context (`buildAIContext`) debts line should mention auto-linked senders so Jade can explain the flow.

## Guardrails

- Never double-count: the `debt_linked` marker wins over everything, including manual "Count"/"Don't count" toggles (manageBulkExclude must skip rows with `debt_linked` and say why in the alert).
- Deleting a debt clears `debt_linked` markers referencing it? NO — leave rows excluded (they still weren't income) but strip the dangling marker lazily when encountered.
- `contributeMerchants` must never receive linked-sender keys (they're personal names — the existing own-name filter doesn't know the sister's name). Exclude any key present in any debt's `linked_keys` from contribution.
- Demo mode: everything works in-memory; add one linked sender to the demo "Sister" debt so the feature is visible.

## Verify

Backfill math (count/total matches what's applied), idempotency (run `applyDebtLinks` 5× — balances unchanged), repayment direction, unlink behaviour, demo render, both themes. Update HANDOFF.md per session-end convention.
