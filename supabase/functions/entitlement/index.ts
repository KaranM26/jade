// ════════════════════════════════════════════════════════════
// FINLY - "entitlement" Edge Function
// Read-only view of the caller's tier + usage meters for the client UI
// (locks, meters, paywall copy). NEVER used for enforcement - every paid
// function enforces its own gate server-side via _shared/entitlements.ts.
//
// Deploy:  supabase functions deploy entitlement
// Run once: migration_2026-07-17_entitlements.sql
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { getEntitlement } from "../_shared/entitlements.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (payload: unknown, status = 200) =>
  new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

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

    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    return json(await getEntitlement(db, user.id));
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
