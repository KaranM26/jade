// ════════════════════════════════════════════════════════════
// JADE - "categorize" Edge Function (AI transaction categorisation + reconciliation)
// Takes a list of DISTINCT merchants and returns, for each, a spending category and a
// TYPE. Money out: expense | transfer | card_payment | fixed. Money in (2026-10-22 — not
// every credit is income): income | refund | reimbursement | transfer | debt. The app
// excludes transfers, card payments and debts from totals, and nets refunds and
// reimbursements against the category they pay back. The web client only acts on the
// types it knew, so the new ones are safe to return to it.
//
// Uses Haiku (cheap + fast) - this is classification, not reasoning.
// Deploy:  supabase functions deploy categorize
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";
import { logUsage } from "../_shared/usage.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError || !user) {
      return new Response(JSON.stringify({ error: "Not signed in" }), {
        status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // account_holder (the user's own name) is deliberately NOT read: only the frozen web app still sends it, and the name must not reach the model (D-legal-1)
    const { merchants, categories, country, fixed_expenses, examples } = await req.json();
    if (!Array.isArray(merchants) || !merchants.length) {
      return new Response(JSON.stringify({ error: "No merchants provided" }), {
        status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ── entitlement gate (one run = one metered use, regardless of batch size) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "categorize");
    if (!g.ok) {
      return new Response(JSON.stringify(gateDenial(g, "categorize")), {
        status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const cats = Array.isArray(categories) && categories.length
      ? categories
      : [{ key: "other", label: "Other" }];
    const catKeys = cats.map((c: { key: string }) => c.key);
    // cap the batch so a single call stays cheap and within token limits
    const items = merchants.slice(0, 200).map((m: { i: number; name: string; side?: string; amount?: number }) => ({
      i: m.i, name: String(m.name ?? "").slice(0, 80), side: m.side === "CRDT" ? "in" : "out", amount: m.amount ?? null,
    }));

    const catList = cats.map((c: { key: string; label: string }) => `${c.key} (${c.label})`).join(", ");
    const locale = country ? ` The user is in ${country}, so recognise local merchants and chains there.` : "";
    const fx = Array.isArray(fixed_expenses) && fixed_expenses.length
      ? fixed_expenses.map((e: { label: string; amount?: number }) => `${e.label}${e.amount ? ` (~${e.amount})` : ""}`).join(", ")
      : "";
    const fixedBlock = fx
      ? "\n\nThe user ALREADY budgets these as FIXED monthly costs, so they must NOT be counted again as spending: " +
        fx + ". If a merchant clearly corresponds to one of these - by name (e.g. the phone carrier, the gym, the landlord/rent) " +
        "or by a recurring amount close to the one shown - set its type to \"fixed\".\n"
      : "";
    const system =
      "You are an expert personal-finance bookkeeper categorising bank and credit-card transactions. " +
      "You are given a list of merchants, each with an index i, a name (often messy: card-terminal noise, " +
      "reference numbers, locations, ALL CAPS, abbreviations), a direction ('out' = money leaving, 'in' = money arriving) " +
      "and a sample amount." + locale + "\n\n" +
      "For EACH item, work out what the merchant really is and return the single best-fitting category key plus a type. " +
      "Think about what the business actually sells, not just keywords. Be decisive - only use 'other' when the name is " +
      "genuinely uninformative.\n\n" +
      "Valid category keys (choose EXACTLY one; the label in brackets explains it): " + catList + ".\n\n" +
      "type must be exactly one of:\n" +
      "- \"expense\": normal spending going out.\n" +
      "- \"income\": ('in' only) money earned or received for good: salary, wages, a client paying you, interest, " +
      "dividends, benefits. NOT a refund and NOT a friend paying the user back.\n" +
      "- \"refund\": ('in' only) a shop, merchant or service paying money BACK (goods returned, cancelled order, " +
      "Gutschrift/Erstattung/Retoure from a business). Set category to what was refunded, e.g. a clothing shop -> its shopping category.\n" +
      "- \"reimbursement\": ('in' only) a PRIVATE PERSON (a first and last name, not a business) sending a modest amount - " +
      "typically a friend paying back their share of something the user paid for. Set category to your best guess of what " +
      "it paid back (often eating out), else 'other'.\n" +
      "- \"debt\": ('in' only) a loan arriving (Darlehen, Kredit) or a larger sum from a person that repays money the user lent.\n" +
      "- \"transfer\": (either direction) money moved between the user's OWN accounts - to/from own savings, wallet top-ups (Top-Up/Aufladung), " +
      "the user's own name, " +
      "'Exchanged to <currency>' FX conversions between own wallets, 'transfer', 'Umbuchung', 'Eigenübertrag', 'Überweisung' to self. " +
      "This is NOT real income or spending.\n" +
      "- \"card_payment\": a payment from a bank account TO a credit-card issuer/processor (e.g. 'card complete', 'PayLife', " +
      "'Kreditkarte', 'credit card', 'Mastercard/Visa settlement', card bill direct debit). It must NOT count as spending " +
      "because the itemised card purchases are tracked separately - counting both would double-count.\n" +
      "- \"fixed\": a payment that matches one of the user's already-budgeted FIXED monthly costs (see list below). Do not " +
      "count it as discretionary spending.\n" +
      fixedBlock + "\n" +
      "Guidance: a large round recurring 'out' to a card processor is almost always card_payment. A round amount to/from " +
      "your own name or a savings product is a transfer. Everything else that is money leaving is an expense with a real category. " +
      "For money arriving, only call it income when it is clearly earned (employer, payroll, interest, a client); money back " +
      "from a business is a refund, a small amount from a person is a reimbursement.\n\n" +
      (Array.isArray(examples) && examples.length
        ? "\n\nTHIS USER has already categorised these merchants - be consistent with them: reuse the exact category for the same merchant, and match this user's style for similar ones:\n" +
          examples.slice(0, 80).map((e: { merchant: string; category: string }) => `- ${e.merchant} → ${e.category}`).join("\n") + "\n"
        : "") +
      "\nRespond with STRICT JSON only - no prose, no markdown, no code fences:\n" +
      '{"results":[{"i":0,"category":"groceries","type":"expense"}]}';

    const resp = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": Deno.env.get("ANTHROPIC_API_KEY")!,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
        model: g.tier === "free" ? "claude-haiku-5-5" : "claude-sonnet-5-5", // free: Haiku (structured extraction, far cheaper per token); paid: Sonnet for accuracy
        max_tokens: 8000,
        output_config: { effort: "low" },  // 2026-10-29: 5.5 models think by default; effort set explicitly, cap sized for thinking + reply
        system,
        messages: [{ role: "user", content: JSON.stringify({ merchants: items }) }],
      }),
    });
    const data = await resp.json();
    logUsage("categorize", data);
    if (data.error) {
      return new Response(JSON.stringify({ error: data.error.message ?? "AI error" }), {
        status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const text = (data.content ?? []).map((b: { text?: string }) => b.text ?? "").join("").trim();
    let parsed: { results?: { i: number; category: string; type: string }[] };
    try {
      const jsonStr = text.slice(text.indexOf("{"), text.lastIndexOf("}") + 1);
      parsed = JSON.parse(jsonStr);
    } catch {
      return new Response(JSON.stringify({ error: "Could not parse AI response" }), {
        status: 502, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    // sanitise: only allow known category keys and the known types
    const okTypes = new Set(["expense", "income", "transfer", "card_payment", "fixed", "refund", "reimbursement", "debt"]);
    const results = (parsed.results ?? []).map((r) => ({
      i: r.i,
      category: catKeys.includes(r.category) ? r.category : "other",
      type: okTypes.has(r.type) ? r.type : "expense",
    }));

    return new Response(JSON.stringify({ results }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: (err as Error).message }), {
      status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
