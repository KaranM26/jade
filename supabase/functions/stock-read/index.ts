// ════════════════════════════════════════════════════════════
// JADE — "stock-read" Edge Function (on-demand per-stock AI read)
// Given ONE instrument's PUBLIC market data, Claude writes the "Jade's read"
// shown in the stock-detail sheet, in TWO parts:
//   moved   — what the price has been DOING across three horizons, which single
//             sessions did the damage, and (only where a supplied headline
//             supports it) what that lines up with
//   reading — what the fundamentals MEAN in plain language
// Works for any stock the user taps, held or watchlist. Education only, never advice.
//
// ── Why "moved" exists, and its one hard rule ────────────────────────────────
// A 3-month percentage cannot answer "it jumped $100 this week, what happened?",
// which is the question people actually open this sheet with. So the client now
// sends a computed TREND block (horizons, biggest daily moves WITH DATES, range
// position, volatility shift, streak) and the 'market' fn's news op supplies
// dated HEADLINES.
// The rule: headlines are the ONLY licence to state a cause. With none supplied,
// the prompt requires the model to say so and stop. A confident invented reason
// about a stock someone actually holds is the worst output this feature has, and
// it is worse than saying nothing — hence the explicit no-headlines instruction
// written into the data block rather than left to the system prompt alone.
//
// Cheap by design: Haiku 4.5, no tools. Max-only, metered (soft cap).
//
// ── PRIVACY: what this function receives, exactly ────────────────────────────
// Public data: the symbol, market metrics, headlines, and a TREND block computed
// on device from the already-cached daily closes. All of it describes the
// INSTRUMENT.
//
// One user fact, added 2026-09-05 with explicit sign-off, and only when the user
// HOLDS the symbol: an optional `position` block of {basis, month, months_held,
// pct}. That is the smallest payload that supports the line the build plan asks
// for ("up 12% since you bought in March"), and it is deliberately not one field
// larger:
//   · pct is a PERCENTAGE against the average buy price — never an amount
//   · month is YYYY-MM — never the day
//   · there is no quantity, no position value, no cost basis, no budget
// So this function still cannot tell how much anyone owns. It can tell what a
// share cost them, since that follows from the percentage and the public price;
// that is the whole of what the widening gives away, and it is written here
// rather than left for someone to discover.
//
// A read on a symbol the user only WATCHES carries no `position` at all, so the
// watchlist path is byte-for-byte what it was before this change.
//
// Deploy:  supabase functions deploy stock-read
// Secret:  ANTHROPIC_API_KEY (already set)
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (payload: unknown, status = 200) =>
  new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

// build a compact, human-readable data block from whatever the client has
function dataBlock(b: Record<string, unknown>, cur: string): string {
  const lines: string[] = [];
  lines.push(`Instrument: ${String(b.symbol || "").slice(0, 8)}${b.name ? ` (${String(b.name).slice(0, 60)})` : ""}`);
  if (b.price != null) lines.push(`Latest price: ${Number(b.price).toFixed(2)} ${cur}`);
  if (b.change_3mo_pct != null) lines.push(`3-month change: ${Number(b.change_3mo_pct) >= 0 ? "+" : ""}${Number(b.change_3mo_pct)}%`);

  // ── the recent move, broken into the features a person actually asks about ──
  const sgn = (n: number) => `${n >= 0 ? "+" : ""}${n}`;
  const tr = b.trend as Record<string, unknown> | null;
  if (tr && typeof tr === "object") {
    lines.push("");
    lines.push("RECENT PRICE TREND (computed from daily closes, not estimated):");
    const horizon = (label: string, p: unknown, a: unknown) => {
      if (p == null) return;
      lines.push(`  ${label}: ${sgn(Number(p))}%${a != null ? ` (${sgn(Number(a))} ${cur} per share)` : ""}`);
    };
    horizon("Past week", tr.change_1w_pct, tr.change_1w_abs);
    horizon("Past month", tr.change_1m_pct, tr.change_1m_abs);
    horizon("Past 3 months", tr.change_3m_pct, tr.change_3m_abs);
    // An EMPTY list is a finding, not missing data: the client only lists sessions
    // that clear a notability floor, so "none" means the move was a grind rather
    // than an event. Saying so stops the model reaching for a headline to explain
    // a slide that no single day caused.
    const moves = Array.isArray(tr.biggest_daily_moves) ? tr.biggest_daily_moves : [];
    if (moves.length) {
      lines.push(`  Biggest single-day moves recently: ${
        moves.map((m: Record<string, unknown>) => `${String(m.date)} ${sgn(Number(m.pct))}%`).join(", ")
      }`);
    } else {
      lines.push("  No single session stands out: the move accumulated gradually rather than on one day. Do not attribute it to a single event.");
    }
    const rg = tr.range_3m as Record<string, unknown> | null;
    if (rg && rg.high != null && rg.low != null) {
      lines.push(`  3-month range: ${rg.low} to ${rg.high} ${cur}${
        rg.position_pct != null ? ` — currently ${rg.position_pct}% of the way up that range` : ""
      }`);
    }
    if (tr.daily_vol_recent_pct != null && tr.daily_vol_prior_pct != null) {
      lines.push(`  Typical daily swing: ${tr.daily_vol_recent_pct}% over the past month vs ${tr.daily_vol_prior_pct}% before it`);
    }
    const st = Number(tr.streak_sessions ?? 0);
    if (st) lines.push(`  Current streak: ${Math.abs(st)} consecutive ${st > 0 ? "up" : "down"} sessions`);
  }

  // ── headlines: the ONLY licence the model has to state a cause ──
  const news = Array.isArray(b.news) ? b.news as Record<string, unknown>[] : null;
  if (news && news.length) {
    lines.push("");
    lines.push("RECENT HEADLINES for this ticker (public news, most recent first):");
    for (const n of news.slice(0, 8)) {
      lines.push(`  ${String(n.date ?? "")} — ${String(n.title ?? "").slice(0, 160)}${
        n.sentiment ? ` [${String(n.sentiment)}]` : ""
      }`);
    }
  } else if (tr) {
    lines.push("");
    lines.push("NO HEADLINES ARE AVAILABLE for this ticker. Describe the shape of the move, and say plainly that you cannot see what drove it. Do NOT guess at a cause.");
  }
  // ── the user's own position, when they hold it. The read's job here is to
  // ANCHOR the move against what it did to them, not to restate a number the
  // sheet already prints two inches above. Sizes are absent by construction, so
  // the instruction says so outright: a model told nothing about size will
  // otherwise reach for "a significant holding".
  const po = b.position as Record<string, unknown> | null;
  if (po && typeof po === "object" && po.pct != null && po.month) {
    const pct = Number(po.pct);
    const bought = po.basis === "bought";
    const mo = Number(po.months_held);
    lines.push("");
    lines.push("THE USER'S OWN POSITION IN THIS INSTRUMENT:");
    lines.push(`  They have held it since ${String(po.month).slice(0, 7)}${
      Number.isFinite(mo) && mo > 0 ? `, about ${mo} month${mo === 1 ? "" : "s"}` : ""
    }.`);
    lines.push(`  Their holding is ${pct >= 0 ? "up" : "down"} ${Math.abs(pct)}% against their average buy price.`);
    lines.push(bought
      // "bought" is a date the user typed. "added" is when the row was created,
      // which is NOT a purchase date — saying "since you bought" off it would put
      // a fact in Jade's mouth that nobody ever gave it.
      ? "  That date is one the user entered, so you may say 'since you bought'."
      : "  IMPORTANT: no purchase date was ever entered. This is only when the holding was ADDED to the app. Say 'since you added it' and never 'since you bought' — you do not know when they bought.");
    lines.push("  You do NOT know how many shares they hold or what the position is worth, and you never will. Never state, estimate or imply a size, and never call it large, small or significant.");
  }

  const f = b.fundamentals as Record<string, unknown> | null;
  // The client sends the tagged record from the 'market' fn. "No fundamentals" is
  // NOT the same claim as "this is a fund" — saying the latter about someone's
  // European stock holding puts a falsehood in the model's mouth.
  const kind = f && typeof f === "object" ? String(f.type || "equity") : "unknown";
  if (kind === "etf" || kind === "fund") {
    lines.push(`Instrument type: ${kind === "etf" ? "ETF" : "fund"} — no per-share fundamentals are published for it.`);
  } else if (kind !== "equity") {
    lines.push("Per-share fundamentals are not available for this listing (the data provider does not cover it). Do NOT describe it as a fund or ETF; discuss only the price trend, and say plainly that the detailed figures are unavailable.");
  }
  if (kind === "equity" && f && typeof f === "object") {
    if (f.sector) lines.push(`Sector: ${String(f.sector).slice(0, 60)}${f.industry ? ` / ${String(f.industry).slice(0, 60)}` : ""}`);
    const kv: [string, unknown][] = [
      ["EPS", f.eps], ["P/E", f.pe], ["PEG", f.peg], ["P/B", f.pb],
      ["Market cap", f.marketCap], ["Dividend yield (fraction)", f.divYield],
      ["Profit margin (fraction)", f.profitMargin], ["Beta", f.beta],
      ["52-week high", f.wk52hi], ["52-week low", f.wk52lo],
    ];
    for (const [k, v] of kv) if (v != null && Number.isFinite(Number(v))) lines.push(`${k}: ${v}`);
  }
  return lines.join("\n");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return json({ error: "Not signed in" }, 401);

    const body = await req.json().catch(() => ({}));
    const symbol = String(body.symbol || "").trim().toUpperCase().slice(0, 8);
    if (!symbol) return json({ error: "No symbol" }, 400);

    // ── entitlement gate: Max-only, metered soft cap (cheap call, but not unlimited) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "stock_read");
    if (!g.ok) return json(gateDenial(g, "stock_read"));

    const cur = String(body.currency || "EUR").slice(0, 3);
    const lang = body.lang === "de" ? "de" : "en";
    const langLine = lang === "de"
      ? "Antworte auf Deutsch (informelles 'du'). Der JSON-Schlüssel bleibt englisch: {\"read\":\"...\"}.\n\n"
      : "";

    const system =
      langLine +
      "You are Jade's stock explainer inside a personal budgeting app. The user is a retail saver, not a trader. " +
      "You are given ONE instrument's public market data. Write a short, plain-language reading in TWO labelled parts.\n\n" +
      "PART 1 — \"moved\": what the price has been DOING and, where the headlines support it, WHY. This is the part people " +
      "actually want: they open this because a stock jumped or slid and they want to know what happened. Lead with the " +
      "horizon that is most striking (a sharp week beats a flat quarter), give the move in both percent and currency per " +
      "share, and where a specific session did most of the damage, name that date. Then account for it. " +
      "CAUSATION IS THE ONE THING YOU MUST NOT INVENT: you may state a reason ONLY if a supplied headline supports it, and " +
      "then attribute it plainly ('the drop lines up with reports that...'). If no headlines are supplied, or none line up " +
      "with the move, say so in as many words ('nothing in the recent headlines explains this one') and stop. A confident " +
      "wrong reason about someone's real holding is the worst thing you can produce here. Never say a headline CAUSED a " +
      "move; say it coincided with it. Markets move for reasons no headline records, and it is fine to say that. " +
      "IF, and only if, a position block is supplied, close PART 1 by anchoring the move against the user's own return: " +
      "'that week gave back about a third of what you were up since you bought in March'. Use the exact verb the block " +
      "tells you to ('bought' or 'added'), and the month it gives, never a day. This is a FRAME for the move, not a " +
      "restatement: the exact figure is already printed on the screen directly above your text, so repeating it alone " +
      "wastes the sentence. Never mention or guess the size of the holding in shares or money, never tell them what to " +
      "do about it, never congratulate or commiserate, and never say what they should have done. With no position block, " +
      "say nothing at all about the user owning it.\n\n" +
      "PART 2 — \"reading\": what the numbers MEAN. Translate metrics into meaning (e.g. 'a P/E of 30 means investors pay 30x " +
      "current earnings, high vs the ~18-20 typical for its sector'). For a fund/ETF with no per-share fundamentals, explain " +
      "what it tracks and its expense ratio if given. Only call something a fund or ETF when the data block says it is one: " +
      "missing figures usually mean the provider does not cover that listing, and calling a user's shares a fund is a factual error.\n\n" +
      "Each part is 2 to 3 sentences, at most ~65 words. STRICT RULES: education only. Never tell the user to buy, sell, hold, " +
      "or whether it is a good or bad investment, and never predict where the price goes next. Do not describe a move as " +
      "'concerning', 'healthy' or any other verdict. No jargon without a one-line explanation. No em dashes. Prices may be delayed. " +
      "Respond with STRICT JSON only, no prose or markdown fences: {\"moved\":\"...\",\"reading\":\"...\"}. " +
      "If no price trend data was supplied, set \"moved\" to an empty string.";

    const userMsg = `${dataBlock(body, cur)}\n\nWrite the reading now and return the JSON.`;

    const resp = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": Deno.env.get("ANTHROPIC_API_KEY")!,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
        model: "claude-haiku-5-5",
        max_tokens: 4000, // two parts, plus room for thinking
        output_config: { effort: "low" },  // 2026-10-29: 5.5 models think by default; effort set explicitly, cap sized for thinking + reply
        system,
        messages: [{ role: "user", content: userMsg }],
      }),
    });
    const data = await resp.json();
    if (data.error) return json({ error: data.error.message ?? "AI error" }, 502);

    const text = (data.content ?? []).map((b: { text?: string }) => b.text ?? "").join("").trim();
    let moved = "", read = "";
    try {
      const parsed = JSON.parse(text.slice(text.indexOf("{"), text.lastIndexOf("}") + 1));
      moved = String(parsed.moved ?? "");
      // `read` is the pre-2026-08-04 single-part key; still accepted so an older
      // cached/partial answer is rendered rather than thrown away.
      read = String(parsed.reading ?? parsed.read ?? "");
    } catch {
      read = text; // fall back to the raw text if the model skipped the JSON wrapper
    }
    const clean = (v: string) => v.replace(/—/g, ", ").slice(0, 600).trim(); // strip em dashes, clamp
    moved = clean(moved); read = clean(read);
    if (!moved && !read) return json({ error: "Empty reading" }, 502);
    return json({ moved, read });
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
