// ════════════════════════════════════════════════════════════
// FINLY — shared entitlement gate (imported by every paid edge function)
//
// The client is local-first and UNTRUSTED: enforcement lives here, behind the
// service role, nowhere else. The client only renders what getEntitlement says.
//
// gate(db, userId, feature) → {ok:true, tier, remaining} on success, or
// {ok:false, reason:'upgrade'|'limit', tier, remaining:0, resets} on denial.
//   'upgrade' — a higher tier would lift this (feature not in tier, or a FREE
//               cap ran out). Client shows the paywall.
//   'limit'   — a paid soft cap ran out (abuse brake, not a sales moment).
//               Client shows a kind "resets on {date}" note, never an upsell.
// Functions return HTTP 200 {error:'gate', gate:{...}} on denial — supabase-js
// mangles non-2xx bodies, so the client checks data.gate instead.
//
// Usage counting is ATOMIC via the increment_usage SQL function (see
// migration_2026-07-17_entitlements.sql): increment-if-under-limit in one
// statement, so parallel requests can't slip past a cap.
// comp/trial sources: counted (real meters) but NEVER denied.
// ════════════════════════════════════════════════════════════

// deno-lint-ignore no-explicit-any
type Db = any; // service-role supabase client

export type Tier = "free" | "plus" | "max";
export type GateResult = {
  ok: boolean;
  tier: Tier;
  source?: string | null; // entitlement source ('comp' lets callers skip extra caps)
  remaining?: number;
  reason?: "upgrade" | "limit";
  resets?: string; // ISO date the window reopens (denials only)
};

// ── the ONE central limits map — mirror of the tier table in PLAN_monetisation ──
// n: allowed uses per window; per: the window; null: feature not in tier.
// Features with no metering (treat engine, merchant-dict) never call gate at all.
type Rule = { n: number; per: "month" | "week" | "day" } | null;
export const LIMITS: Record<string, Record<Tier, Rule>> = {
  chat:        { free: { n: 5, per: "month" }, plus: { n: 300, per: "month" }, max: { n: 300, per: "month" } },
  cycle_check: { free: { n: 1, per: "week" },  plus: { n: 1, per: "day" },     max: { n: 1, per: "day" } },
  parse:       { free: { n: 1, per: "month" }, plus: { n: 30, per: "month" },  max: { n: 30, per: "month" } },
  categorize:  { free: { n: 2, per: "month" }, plus: { n: 60, per: "month" },  max: { n: 60, per: "month" } },
  receipt:     { free: { n: 4, per: "month" }, plus: { n: 60, per: "month" },  max: { n: 60, per: "month" } },
  pulse:       { free: null, plus: null, max: { n: 4, per: "month" } },
  stock_read:  { free: null, plus: null, max: { n: 60, per: "month" } },      // on-demand per-stock AI read (cheap Haiku), Max-only soft cap
  discover:    { free: null, plus: null, max: { n: 20, per: "month" } },       // watchlist-driven educational discovery (Sonnet), Max-only soft cap
  quotes:      { free: null, plus: null, max: { n: 0, per: "month" } },        // tier-only, n unused (never metered)
  market:      { free: null, plus: null, max: { n: 0, per: "month" } },        // finly Finance data (charts/fundamentals): Max tier-only, cached server-side
  bank:        { free: null, plus: { n: 3, per: "month" }, max: { n: 5, per: "month" } }, // n = connection cap, not a counter
};
// tier-only features: gate checks membership, never touches usage_counters
const UNMETERED = new Set(["quotes", "market", "bank"]);

const GRACE_MS = 3 * 86400000; // 3 days past expiry before dropping to free

const pad = (n: number) => String(n).padStart(2, "0");
function isoWeek(d: Date): string {
  // ISO-8601 week number, UTC. Thursday of the current week decides the year.
  const t = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
  t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7));
  const yearStart = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
  const week = Math.ceil(((t.getTime() - yearStart.getTime()) / 86400000 + 1) / 7);
  return `${t.getUTCFullYear()}-W${pad(week)}`;
}
export function periodKey(per: "month" | "week" | "day", now = new Date()): string {
  if (per === "month") return `${now.getUTCFullYear()}-${pad(now.getUTCMonth() + 1)}`;
  if (per === "week") return isoWeek(now);
  return now.toISOString().slice(0, 10);
}
export function resetDate(per: "month" | "week" | "day", now = new Date()): string {
  if (per === "month") return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1)).toISOString().slice(0, 10);
  if (per === "day") return new Date(now.getTime() + 86400000).toISOString().slice(0, 10);
  const dow = now.getUTCDay() || 7; // next Monday
  return new Date(now.getTime() + (8 - dow) * 86400000).toISOString().slice(0, 10);
}

type Ent = { tier: Tier; source: string | null };
export async function resolveTier(db: Db, userId: string): Promise<Ent> {
  const { data } = await db.from("entitlements")
    .select("tier,source,expires_at").eq("user_id", userId).maybeSingle();
  if (!data) return { tier: "free", source: null };
  if (data.expires_at && Date.now() > new Date(data.expires_at).getTime() + GRACE_MS) {
    return { tier: "free", source: null }; // lapsed past grace → free (row kept for Phase 2 renewals)
  }
  const tier: Tier = data.tier === "plus" || data.tier === "max" ? data.tier : "free";
  return { tier, source: data.source ?? null };
}

export async function gate(db: Db, userId: string, feature: string): Promise<GateResult> {
  const table = LIMITS[feature];
  if (!table) return { ok: true, tier: "free" }; // unknown feature: never brick a deploy skew
  const { tier, source } = await resolveTier(db, userId);
  const rule = table[tier];
  if (!rule) return { ok: false, reason: "upgrade", tier, source, remaining: 0 };
  if (UNMETERED.has(feature)) return { ok: true, tier, source };
  const comp = source === "comp" || source === "trial";
  const period = periodKey(rule.per);
  // comp: count for real meters, but with an unreachable limit — never denied
  const limit = comp ? 2147483647 : rule.n;
  const { data: newCount, error } = await db.rpc("increment_usage", {
    p_user: userId, p_metric: feature, p_period: period, p_limit: limit,
  });
  if (error) return { ok: true, tier, source }; // metering outage must not take features down
  if (newCount == null) {
    // free caps are lifted by upgrading; paid soft caps are just abuse brakes
    return { ok: false, reason: tier === "free" ? "upgrade" : "limit", tier, source, remaining: 0, resets: resetDate(rule.per) };
  }
  return { ok: true, tier, source, remaining: Math.max(0, rule.n - Number(newCount)) };
}

// HTTP 200 denial body every gated function returns (client checks data.gate)
export function gateDenial(g: GateResult, feature: string): unknown {
  return { error: "gate", gate: { ...g, feature } };
}

// ── read-only view for the client UI (entitlement fn) — never enforcement ──
export async function getEntitlement(db: Db, userId: string) {
  const { tier, source } = await resolveTier(db, userId);
  const metered = Object.entries(LIMITS)
    .filter(([f, t]) => !UNMETERED.has(f) && t[tier])
    .map(([f, t]) => ({ feature: f, rule: t[tier] as Exclude<Rule, null> }));
  const periods = [...new Set(metered.map((m) => periodKey(m.rule.per)))];
  const counts: Record<string, number> = {};
  if (periods.length) {
    const { data } = await db.from("usage_counters")
      .select("metric,period,count").eq("user_id", userId).in("period", periods);
    for (const r of data ?? []) counts[`${r.metric}|${r.period}`] = r.count;
  }
  const usage: Record<string, { limit: number; used: number; remaining: number; resets: string }> = {};
  for (const { feature, rule } of metered) {
    const used = counts[`${feature}|${periodKey(rule.per)}`] ?? 0;
    usage[feature] = { limit: rule.n, used, remaining: Math.max(0, rule.n - used), resets: resetDate(rule.per) };
  }
  // bank cap comes from the sessions ledger, not a counter
  let bankCap = 0, bankUsed = 0;
  const bankRule = LIMITS.bank[tier];
  if (bankRule) {
    bankCap = bankRule.n;
    const since = new Date(Date.now() - 90 * 86400000).toISOString(); // consents live ≤ 90 days
    const { data } = await db.from("bank_sessions")
      .select("session_id").eq("user_id", userId).gte("created_at", since);
    bankUsed = (data ?? []).length;
  }
  return { tier, source, usage, bank: { cap: bankCap, used: bankUsed } };
}

// how many bank consents this user currently holds (server truth for the cap)
export async function activeBankSessions(db: Db, userId: string): Promise<number> {
  const since = new Date(Date.now() - 90 * 86400000).toISOString();
  const { data } = await db.from("bank_sessions")
    .select("session_id").eq("user_id", userId).gte("created_at", since);
  return (data ?? []).length;
}
