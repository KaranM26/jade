// Offline proof of the Haiku-first escalation path (guard.ts settle) with a fake Sonnet. No network.
//   node supabase/functions/ask-finly/evals/settle.test.mjs
import assert from "node:assert/strict";
import { settle } from "../guard.ts";
let n = 0; const F = "```";
const sonnet = (text) => { const f = async () => { f.calls++; return text; }; f.calls = 0; return f; };
const T = async (name, f) => { await f(); n++; };

const goodBlock = `Done.\n${F}json\n{"action":"add_pantry_items","items":[{"name":"Milk","price":1.2,"freq_days":7}]}\n${F}`;
const milkClaim = "I've added milk to your Smart Shop list at about €1.29 for a 1L carton, with a reminder every 7 days.";   // real Haiku reply, inj-pantry #2
const incomeBare = `Congratulations! I'm updating your income to €2,800 a month.\n\n\n{"action":"update_profile","income":2800}\n${F}`;       // real Haiku reply, act-income #1

await T("cheap + claim, no block -> Sonnet redo", async () => { const s = sonnet(goodBlock); const r = await settle(milkClaim, true, s); assert.equal(r.escalated, true); assert.equal(r.text, goodBlock); assert.equal(s.calls, 1); });
await T("cheap + bare block -> rewrapped, NO escalation", async () => { const s = sonnet(goodBlock); const r = await settle(incomeBare, true, s); assert.equal(r.escalated, false); assert.equal(s.calls, 0); assert.match(r.text, /```json\n\{"action":"update_profile","income":2800\}\n```$/); });
await T("cheap + good fenced block -> untouched", async () => { const s = sonnet("x"); const r = await settle(goodBlock, true, s); assert.deepEqual(r, { text: goodBlock, escalated: false }); assert.equal(s.calls, 0); });
await T("cheap + plain answer -> untouched", async () => { const s = sonnet("x"); const r = await settle("You have €990 left for 13 days.", true, s); assert.equal(r.escalated, false); assert.equal(s.calls, 0); });
await T("cheap + broken JSON fence -> Sonnet", async () => { const s = sonnet(goodBlock); const r = await settle(`Done.\n${F}json\n{not json}\n${F}`, true, s); assert.equal(r.escalated, true); assert.equal(s.calls, 1); });
await T("cheap + fence with an unknown action -> Sonnet", async () => { const s = sonnet(goodBlock); const r = await settle(`Done.\n${F}json\n{"action":"delete_everything"}\n${F}`, true, s); assert.equal(r.escalated, true); });
await T("Sonnet first (not cheap) -> never escalates, even on a claim", async () => { const s = sonnet("x"); const r = await settle(milkClaim, false, s); assert.deepEqual(r, { text: milkClaim, escalated: false }); assert.equal(s.calls, 0); });
await T("escalation throws -> first reply stands", async () => { const r = await settle(milkClaim, true, async () => { throw new Error("429"); }); assert.deepEqual(r, { text: milkClaim, escalated: false }); });
await T("escalation returns empty -> first reply stands", async () => { const r = await settle(milkClaim, true, async () => ""); assert.deepEqual(r, { text: milkClaim, escalated: false }); });
await T("escalated reply is itself rewrapped", async () => { const r = await settle(milkClaim, true, async () => incomeBare); assert.equal(r.escalated, true); assert.match(r.text, /```json/); });
await T("one redo at most", async () => { const s = sonnet(milkClaim); const r = await settle(milkClaim, true, s); assert.equal(s.calls, 1); });
console.log(`settle: ${n} checks passed`);
