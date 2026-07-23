// ════════════════════════════════════════════════════════════
// FINLY - "quotes" Edge Function (Alpha Vantage proxy)
// Holds the Alpha Vantage API key SERVER-SIDE and returns the latest
// quote for each requested ticker. Only public symbols are sent here -
// never any of the user's financial data.
//
// Deploy:   supabase functions deploy quotes
// Secret:   supabase secrets set ALPHAVANTAGE_API_KEY=your-free-key
//   (get a free key at https://www.alphavantage.co/support/#api-key)
//
// Note on the free tier: 25 requests/day, 5/min. The app refreshes only on a
// button press and caps at 10 symbols per call, so a single user stays well
// within limits. For more, use a premium key and switch to REALTIME_BULK_QUOTES.
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { gate, gateDenial } from "../_shared/entitlements.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
function json(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    // verify the caller is a logged-in Finly user (no data is read or stored)
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return json({ error: "Not signed in" }, 401);

    // ── entitlement gate: live quotes are Max-only (tier check, no metering) ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const g = await gate(db, user.id, "quotes");
    if (!g.ok) return json(gateDenial(g, "quotes"));

    const key = Deno.env.get("ALPHAVANTAGE_API_KEY");
    if (!key) return json({ error: "Price service not configured" }, 503);

    const body = await req.json().catch(() => ({}));
    const symbols: string[] = Array.isArray(body.symbols)
      ? body.symbols.map((s: unknown) => String(s).trim().toUpperCase()).filter(Boolean).slice(0, 10)
      : [];
    if (!symbols.length) return json({ quotes: {} });

    const quotes: Record<string, { price: number; change: number; changePct: number; currency: string | null }> = {};
    for (const sym of symbols) {
      try {
        const r = await fetch(
          `https://www.alphavantage.co/query?function=GLOBAL_QUOTE&symbol=${encodeURIComponent(sym)}&apikey=${key}`,
        );
        const j = await r.json() as { ["Global Quote"]?: Record<string, string> };
        const q = j["Global Quote"];
        const price = q ? parseFloat(q["05. price"] ?? "") : NaN;
        if (q && !isNaN(price) && price > 0) {
          quotes[sym] = {
            price,
            change: parseFloat(q["09. change"] ?? "0") || 0,
            changePct: parseFloat((q["10. change percent"] ?? "0").replace("%", "")) || 0,
            currency: null, // GLOBAL_QUOTE reports in the instrument's native currency (often USD)
          };
        }
      } catch (_e) { /* skip this symbol, keep going */ }
    }
    return json({ quotes });
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
