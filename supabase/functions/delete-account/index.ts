// ════════════════════════════════════════════════════════════
// JADE CLOUD - "delete-account" Edge Function (Flow 13, D-founder-16)
// Deletes the CALLER's account and everything the server holds about them.
// Spec: company/reports/security/2026-11-13-delete-account-spec.md
//
// Deploy:   supabase functions deploy delete-account
// Secrets:  reuses ENABLEBANKING_APP_ID / ENABLEBANKING_PRIVATE_KEY / MERCHANT_DICT_SALT
//           Sign in with Apple: APPLE_TEAM_ID / APPLE_KEY_ID / APPLE_PRIVATE_KEY / APPLE_CLIENT_ID
// Body:     {"confirm":"DELETE"}  (the API's guard; the app sends it, nobody types it)
//           + optional "apple_authorization_code" from a fresh Apple sheet (D-security-16)
// Returns:  {ok:true, bank_revoked:boolean, apple_revoked?:boolean}  (apple_revoked: Apple logins only)
//
// Order (each step idempotent, so a retry after a partial failure finishes the job):
//   1. revoke each Enable Banking session, then the Sign in with Apple token
//      (neither failing ever blocks deletion; nothing from Apple is stored)
//   2. merchant_votes by device hash (only this salt can find them)
//   3. bank_sessions, usage_counters, entitlements (no FK cascade on these three)
//   4. auth.admin.deleteUser LAST: cascades every table that references auth.users
// Never logs the user id, email, Apple code or tokens.
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const EB = "https://api.enablebanking.com";
const APPLE = "https://appleid.apple.com";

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

// ── Sign in with Apple: code → refresh token → revoke. Nothing is kept. ──
/** ES256 client secret, good for five minutes. */
async function appleSecret(teamId: string, keyId: string, pem: string, clientId: string): Promise<string> {
  const clean = pem.replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "").replace(/\\n|\s+/g, "");
  const der = Uint8Array.from(atob(clean), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: "ES256", kid: keyId }));
  const body = b64url(JSON.stringify({ iss: teamId, iat: now, exp: now + 300, aud: APPLE, sub: clientId }));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${header}.${body}`)));
  return `${header}.${body}.${b64url(sig)}`;
}

/** True only when Apple accepted the revoke. Logs the failing step, never a value. */
async function revokeApple(code: string): Promise<boolean> {
  const teamId = Deno.env.get("APPLE_TEAM_ID"), keyId = Deno.env.get("APPLE_KEY_ID");
  const pem = Deno.env.get("APPLE_PRIVATE_KEY"), clientId = Deno.env.get("APPLE_CLIENT_ID");
  let step = "secrets";
  try {
    if (!teamId || !keyId || !pem || !clientId) throw new Error();
    const client = { client_id: clientId, client_secret: await appleSecret(teamId, keyId, pem, clientId) };
    const post = (path: string, fields: Record<string, string>) =>
      fetch(APPLE + path, { method: "POST", body: new URLSearchParams({ ...client, ...fields }), signal: AbortSignal.timeout(5000) });

    step = "exchange";
    const t = await post("/auth/token", { grant_type: "authorization_code", code });
    if (!t.ok) { step = `exchange ${t.status}`; await t.body?.cancel(); throw new Error(); }
    const token = (await t.json())?.refresh_token;
    if (typeof token !== "string" || !token) throw new Error();

    step = "revoke";
    const r = await post("/auth/revoke", { token, token_type_hint: "refresh_token" });
    await r.body?.cancel();
    if (!r.ok) { step = `revoke ${r.status}`; throw new Error(); }
    return true;
  } catch {
    console.error(`delete-account: apple revoke failed at ${step}`);
    return false;
  }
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
    if (!b || typeof b !== "object" || b.confirm !== "DELETE" ||
        Object.keys(b).some((k) => k !== "confirm" && k !== "apple_authorization_code")) {
      return json({ error: "Send {\"confirm\":\"DELETE\"}" }, 400);
    }
    // A bad code is ignored, not rejected: nothing about Apple may block deletion.
    const code = typeof b.apple_authorization_code === "string" && b.apple_authorization_code.length <= 2048
      ? b.apple_authorization_code : "";
    const appleUser = "apple_authorization_code" in b ||
      ((user.app_metadata?.providers ?? []) as string[]).includes("apple");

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

    const appleRevoked = code ? await revokeApple(code) : false;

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

    return json({ ok: true, bank_revoked: bankRevoked, ...(appleUser ? { apple_revoked: appleRevoked } : {}) });
  } catch (e) {
    console.error("delete-account:", e instanceof Error ? e.message : "error");   // never the user id
    return json({ error: "Could not delete the account" }, 500);
  }
});
