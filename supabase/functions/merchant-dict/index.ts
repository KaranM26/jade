// ════════════════════════════════════════════════════════════
// JADE CLOUD - "merchant-dict" Edge Function
// Privacy-preserving crowd dictionary: PUBLIC merchant names → most-common
// category. Clients check this before spending an AI call; contributions are
// heavily filtered and only promoted with k-anonymity.
//
// PRIVACY RULES (enforced HERE, never trusted to the client):
//  - only merchant name keys + a whitelisted base category are ever stored
//  - no amounts, no dates of purchase, no user ids: the voter column is a
//    salted SHA-256 of the user id (one-way; the salt never leaves secrets)
//  - names must look like businesses: letters-only keys (digits were already
//    stripped by the client normaliser), length 3-40, and none of the
//    transfer/personal trigger words below
//  - a mapping appears in the public dictionary only once >= K independent
//    devices agree AND that category is the absolute majority for the name
//
// Deploy:   supabase functions deploy merchant-dict
// Secrets:  supabase secrets set MERCHANT_DICT_SALT=<long random string>
//           (optional) MERCHANT_DICT_K=5
// Run once: migration_2026-07-02_merchant_dict.sql
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (payload: unknown, status = 200) =>
  new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

// base categories only - custom categories are personal and never shared.
// D-security-15 (2026-12-14): + utilities, phone_internet, insurance, fun, transport (business payees);
// gambling and gaming are no longer accepted. Housing, debt_repayments, credit_card, health, household,
// cash and "bills" stay out: those payees are often people, or the category itself is sensitive.
const CATEGORIES = new Set([
  "eating_out", "groceries", "subscriptions", "shopping", "travel",
  "fitness", "gifting", "utilities", "phone_internet", "insurance", "fun", "transport",
]);

// words that suggest a transfer, salary, or personal payment rather than a business.
// Checked by word-splitting, NOT \b - JS \b is ASCII-only and misses "überweisung".
const BLOCKED_WORDS = new Set([
  "iban", "bic", "sepa", "dauerauftrag", "ueberweisung", "überweisung", "umbuchung",
  "gutschrift", "lohn", "gehalt", "salary", "wage", "miete", "rent", "kredit",
  "darlehen", "ratenzahlung", "privat", "familie", "family", "mama", "papa",
  "bruder", "schwester", "sister", "brother",
]);

function normKey(raw: unknown): string | null {
  const k = String(raw ?? "").toLowerCase()
    .replace(/[0-9]+/g, " ").replace(/[^a-zà-ſ& .'-]+/g, " ").replace(/\s+/g, " ").trim().slice(0, 40);
  if (k.length < 3) return null;
  if ((k.match(/[a-zà-ſ]/g) ?? []).length < 3) return null;
  if (k.split(/[^a-zà-ſ]+/).some((w) => BLOCKED_WORDS.has(w))) return null;
  return k;
}
async function sha256hex(s: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    // caller must be a signed-in Jade user
    const authed = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user } } = await authed.auth.getUser();
    if (!user) return json({ error: "Not signed in" }, 401);

    // all table access via service role (tables have RLS with no policies)
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const body = await req.json();

    if (body.op === "lookup") {
      const keys = (Array.isArray(body.keys) ? body.keys : [])
        .map(normKey).filter(Boolean).slice(0, 300) as string[];
      if (!keys.length) return json({ mappings: {} });
      const { data, error } = await db.from("merchant_dictionary")
        .select("merchant_key,category").in("merchant_key", keys);
      if (error) return json({ error: error.message }, 500);
      const mappings: Record<string, string> = {};
      (data ?? []).forEach((r: { merchant_key: string; category: string }) => { mappings[r.merchant_key] = r.category; });
      return json({ mappings });
    }

    if (body.op === "contribute") {
      const K = Math.max(2, parseInt(Deno.env.get("MERCHANT_DICT_K") ?? "5") || 5);
      const salt = Deno.env.get("MERCHANT_DICT_SALT") ?? "";
      if (!salt) return json({ error: "Dictionary not configured" }, 500);
      const device = await sha256hex(`${user.id}|${salt}`);

      // sanitise the batch: valid business-looking key + whitelisted category
      const seen = new Set<string>();
      const items: { merchant_key: string; category: string }[] = [];
      for (const it of (Array.isArray(body.items) ? body.items : []).slice(0, 100)) {
        const key = normKey(it?.key);
        const cat = String(it?.category ?? "");
        if (!key || !CATEGORIES.has(cat) || seen.has(key)) continue;
        seen.add(key);
        items.push({ merchant_key: key, category: cat });
      }
      if (!items.length) return json({ accepted: 0 });

      // one vote per (merchant, device); re-voting updates the category
      const { error: upErr } = await db.from("merchant_votes").upsert(
        items.map((i) => ({ ...i, device_hash: device, updated_at: new Date().toISOString() })),
        { onConflict: "merchant_key,device_hash" },
      );
      if (upErr) return json({ error: upErr.message }, 500);

      // recompute promotion for the touched keys
      for (const { merchant_key } of items) {
        const { data: votes } = await db.from("merchant_votes")
          .select("category").eq("merchant_key", merchant_key).limit(5000);
        const counts: Record<string, number> = {};
        (votes ?? []).forEach((v: { category: string }) => { counts[v.category] = (counts[v.category] ?? 0) + 1; });
        const total = (votes ?? []).length;
        const [topCat, topN] = Object.entries(counts).sort((a, b) => b[1] - a[1])[0] ?? ["", 0];
        if (topN >= K && topN * 2 > total) {
          await db.from("merchant_dictionary").upsert(
            { merchant_key, category: topCat, votes: topN, updated_at: new Date().toISOString() },
            { onConflict: "merchant_key" },
          );
        } else {
          // fell below the threshold/majority (or never reached it): not public
          await db.from("merchant_dictionary").delete().eq("merchant_key", merchant_key);
        }
      }
      return json({ accepted: items.length });
    }

    return json({ error: "Unknown op" }, 400);
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
