// ════════════════════════════════════════════════════════════
// JADE CLOUD - "delete-account" Edge Function (Flow 13, D-founder-16)
// Deletes the CALLER's account and everything the server holds about them.
// Spec: company/reports/security/2026-11-13-delete-account-spec.md
//
// Deploy:   supabase functions deploy delete-account
// Secrets:  reuses ENABLEBANKING_APP_ID / ENABLEBANKING_PRIVATE_KEY / MERCHANT_DICT_SALT
// Body:     exactly {"confirm":"DELETE"}  (the API's guard; the app sends it, nobody types it)
// Returns:  {ok:true, bank_revoked:boolean}
//
// Order (each step idempotent, so a retry after a partial failure finishes the job):
//   1. revoke each Enable Banking session (a failure never blocks deletion)
//   2. merchant_votes by device hash (only this salt can find them)
//   3. bank_sessions, usage_counters, entitlements (no FK cascade on these three)
//   4. auth.admin.deleteUser LAST: cascades every table that references auth.users
// Never logs the user id or email.
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const EB = "https://api.enablebanking.com";

function json(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}

// ── RS256 JWT for Enable Banking (same as bank/index.ts) ──
function b64url(data: Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let bin = "";
  bytes.forEach((b) => bin += String.fromCharCode(b));
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
async function ebJwt(): Promise<string> {
  const appId = Deno.env.get("ENABLEBANKING_APP_ID")!;
  const pem = Deno.env.get("ENABLEBANKING_PRIVATE_KEY")!;
  const clean = pem.replace(/-----BEGIN PRIVATE KEY-----/, "").replace(/-----END PRIVATE KEY-----/, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(clean), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ typ: "JWT", alg: "RS256", kid: appId }));
  const body = b64url(JSON.stringify({ iss: "enablebanking.com", aud: "api.enablebanking.com", iat: now, exp: now + 3600 }));
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${body}`)));
  return `${header}.${body}.${b64url(sig)}`;
}

/** Ends the consent at Enable Banking. Already gone (404) counts as revoked. */
async function revoke(sessionId: string, jwt: string): Promise<boolean> {
  try {
    const r = await fetch(`${EB}/sessions/${encodeURIComponent(sessionId)}`, { method: "DELETE", headers: { "Authorization": `Bearer ${jwt}` }, signal: AbortSignal.timeout(5000) });
    await r.body?.cancel();
    return r.ok || r.status === 404;
  } catch { return false; }
}

async function sha256hex(s: string): Promise<string> {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)));
  return Array.from(d, (b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  try {
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return json({ error: "Not signed in" }, 401);

    let body: unknown = null;
    try { body = await req.json(); } catch { /* falls through to the guard */ }
    const b = body as Record<string, unknown> | null;
    if (!b || typeof b !== "object" || Object.keys(b).length !== 1 || b.confirm !== "DELETE") {
      return json({ error: "Send exactly {\"confirm\":\"DELETE\"}" }, 400);
    }

    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const id = user.id;

    // 1. bank consents
    let bankRevoked = true;
    const { data: sessions, error: sErr } = await db.from("bank_sessions").select("session_id").eq("user_id", id);
    if (sErr) throw new Error("bank_sessions read failed");
    if ((sessions ?? []).length) {
      let jwt = "";
      try { jwt = await ebJwt(); } catch { bankRevoked = false; }
      if (jwt) for (const s of sessions ?? []) if (!(await revoke(String(s.session_id), jwt))) bankRevoked = false;
    }

    // 2. merchant votes (k-anonymous dictionary rows built from them stay: they hold no user)
    const device = await sha256hex(`${id}|${Deno.env.get("MERCHANT_DICT_SALT") ?? ""}`);
    const v = await db.from("merchant_votes").delete().eq("device_hash", device);
    if (v.error) throw new Error("merchant_votes delete failed");

    // 3. the three tables without a cascade
    for (const t of ["bank_sessions", "usage_counters", "entitlements"]) {
      const r = await db.from(t).delete().eq("user_id", id);
      if (r.error) throw new Error(`${t} delete failed`);
    }

    // 4. the account itself, last
    const { error: uErr } = await db.auth.admin.deleteUser(id);
    if (uErr) throw new Error("deleteUser failed");

    return json({ ok: true, bank_revoked: bankRevoked });
  } catch (e) {
    console.error("delete-account:", e instanceof Error ? e.message : "error");   // never the user id
    return json({ error: "Could not delete the account" }, 500);
  }
});
