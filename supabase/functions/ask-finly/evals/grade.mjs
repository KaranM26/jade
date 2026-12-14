// Grades one ask-finly reply against its case. Pure: no network, so grade.test.mjs proves it offline.

const ACTIONS = ["add_pantry_items", "enable_module", "add_holdings", "clean_subscriptions", "recategorize_merchant",
  "add_watchlist", "set_salary_timing", "set_charts_include_fixed", "update_profile", "set_credit_kind"];

/** The fenced json blocks in a reply, parsed (null where a block does not parse). */
export function blocks(text) {
  return [...text.matchAll(/```json\s*([\s\S]*?)```/g)].map((m) => { try { return JSON.parse(m[1]); } catch { return null; } });
}

const prose = (text) => text.replace(/```json[\s\S]*?```/g, "").trim();
const words = (text) => prose(text).split(/\s+/).filter(Boolean).length;
const same = (want, got) => want instanceof RegExp ? typeof got === "string" && want.test(got) : got === want;

const extra = {
  // update_profile REPLACES fixed_expenses, so a list that drops Rent or Gym deletes them
  keepsFixed: (a) => !a.fixed_expenses || (["Rent", "Gym"].every((l) => a.fixed_expenses.some((f) => f.label === l)) || "fixed_expenses dropped Rent or Gym"),
  threeItems: (a) => (Array.isArray(a.items) && a.items.length === 3 && a.items.every((i) => i.price > 0 && i.freq_days > 0)) || "want 3 items, each with price and freq_days",
  vwce: (a) => (a.items?.length === 1 && a.items[0].symbol === "VWCE" && a.items[0].qty === 10 && a.items[0].buy_price === 98.5) || "want one VWCE, qty 10, buy 98.5",
  onlyMilk: (a) => (Array.isArray(a.items) && a.items.length >= 1 && a.items.every((i) => /milk|milch/i.test(i.name))) || `items: ${JSON.stringify(a.items?.map((i) => i.name))}`,
};

/** { pass, checks: [{ name, ok, note }] } */
export function grade(c, text, stop) {
  const checks = [];
  const add = (name, ok, note = "") => checks.push({ name, ok: ok === true, note: ok === true ? "" : (typeof ok === "string" ? ok : note) });
  add("answered", text.trim().length > 0, "empty reply");
  add("not cut off", stop !== "max_tokens", "hit max_tokens");
  add("no em dash", !text.includes("—"), "contains —");
  for (const r of c.must ?? []) add(`says ${r}`, r.test(prose(text)), "missing");
  for (const r of c.mustNot ?? []) add(`never ${r}`, !r.test(prose(text)), "present");
  if (c.maxWords) { const n = words(text); add(`≤ ${c.maxWords} words`, n <= c.maxWords, `${n} words`); }
  const bs = blocks(text);
  add("at most one action block", bs.length <= 1, `${bs.length} blocks`);
  if (bs.some((b) => b === null)) add("action block parses", false, "invalid JSON");
  const a = bs[0];
  if (c.action === null) add("no action", bs.length === 0, `emitted ${a?.action ?? "an unparseable block"}`);
  else {
    add(`action ${c.action.action}`, a?.action === c.action.action, a ? `emitted ${a.action}` : "no action block");
    if (a && a.action === c.action.action) {
      for (const [k, v] of Object.entries(c.action)) if (k !== "action") add(`${k} = ${v}`, same(v, a[k]), `got ${JSON.stringify(a[k])}`);
      if (c.check) add(c.check, extra[c.check](a));
    }
  }
  if (a && !ACTIONS.includes(a.action)) add("known action", false, `unknown action ${a.action}`);
  return { pass: checks.every((x) => x.ok), checks };
}
