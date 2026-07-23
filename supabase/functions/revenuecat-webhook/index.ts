// ════════════════════════════════════════════════════════════
// FINLY - "revenuecat-webhook" Edge Function (monetisation Phase 2)
// RevenueCat calls this on every purchase lifecycle event and we upsert the
// user's row in `entitlements` (source='iap'). This is the ONLY thing that
// grants paid access - the app never writes entitlements itself, it just
// starts the StoreKit purchase and lets this webhook + the `entitlement`
// read-function reflect the result.
//
// app_user_id MUST be the Supabase auth user id (the client sets it via
// Purchases.logIn(user.id) at startup) so events map to the right row.
//
// Deploy:  supabase functions deploy revenuecat-webhook --no-verify-jwt
//   (--no-verify-jwt: RevenueCat sends no Supabase JWT. Auth is a shared
//    secret in the Authorization header, set in the RevenueCat dashboard.)
// Secret:  supabase secrets set REVENUECAT_WEBHOOK_SECRET="<long random>"
// Run once: migration_2026-07-17_entitlements.sql (tables already exist)
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";

const json = (payload: unknown, status = 200) =>
  new Response(JSON.stringify(payload), { status, headers: { "Content-Type": "application/json" } });

// RevenueCat event → what it means for access.
// GRANT/KEEP: user is entitled through expires_at (renewal pushes it forward;
// a cancellation just stops auto-renew, access continues until it lapses).
// REVOKE: access has ended now.
const GRANT = new Set(["INITIAL_PURCHASE", "RENEWAL", "UNCANCELLATION", "PRODUCT_CHANGE", "NON_RENEWING_PURCHASE", "SUBSCRIPTION_EXTENDED"]);
const KEEP = new Set(["CANCELLATION", "BILLING_ISSUE"]); // still entitled until expires_at
const REVOKE = new Set(["EXPIRATION", "SUBSCRIPTION_PAUSED"]);

// uuid check: app_user_id must be our Supabase user id, never an RC anon id ($RCAnonymousID:…)
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// entitlement identifiers / product ids → our tier. Order matters: max wins over plus.
function tierFrom(ev: Record<string, unknown>): "plus" | "max" | null {
  const ents = (Array.isArray(ev.entitlement_ids) ? ev.entitlement_ids : []).map((x) => String(x).toLowerCase());
  const pid = String(ev.product_id ?? "").toLowerCase();
  if (ents.includes("max") || pid.includes("max")) return "max";
  if (ents.includes("plus") || pid.includes("plus")) return "plus";
  return null;
}
function expiryIso(ms: unknown): string | null {
  const n = Number(ms);
  return Number.isFinite(n) && n > 0 ? new Date(n).toISOString() : null; // null = non-expiring (lifetime)
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "POST only" }, 405);

  // shared-secret auth (RevenueCat dashboard → webhook → Authorization header)
  const secret = Deno.env.get("REVENUECAT_WEBHOOK_SECRET") ?? "";
  if (!secret || req.headers.get("Authorization") !== secret) return json({ error: "unauthorized" }, 401);

  try {
    const body = await req.json().catch(() => ({}));
    const ev = (body?.event ?? {}) as Record<string, unknown>;
    const type = String(ev.type ?? "");
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    // ── TRANSFER: RevenueCat moved the purchase between app_user_ids ──
    // revoke from every source id, grant to the destination(s).
    if (type === "TRANSFER") {
      const from = (Array.isArray(ev.transferred_from) ? ev.transferred_from : []).map(String).filter((id) => UUID.test(id));
      const to = (Array.isArray(ev.transferred_to) ? ev.transferred_to : []).map(String).filter((id) => UUID.test(id));
      for (const id of from) {
        await db.from("entitlements").upsert(
          { user_id: id, tier: "free", source: "iap", expires_at: null, updated_at: new Date().toISOString() },
          { onConflict: "user_id" },
        );
      }
      const tier = tierFrom(ev) ?? "plus";
      for (const id of to) {
        await db.from("entitlements").upsert(
          { user_id: id, tier, source: "iap", expires_at: expiryIso(ev.expiration_at_ms), updated_at: new Date().toISOString() },
          { onConflict: "user_id" },
        );
      }
      return json({ ok: true, handled: "transfer", from: from.length, to: to.length });
    }

    const uid = String(ev.app_user_id ?? "");
    if (!UUID.test(uid)) return json({ ok: true, ignored: "non-uuid app_user_id" }); // anon / not-yet-logged-in; 200 so RC won't retry

    if (GRANT.has(type) || KEEP.has(type)) {
      const tier = tierFrom(ev);
      if (!tier) return json({ ok: true, ignored: "unknown product/entitlement" });
      const { error } = await db.from("entitlements").upsert(
        { user_id: uid, tier, source: "iap", expires_at: expiryIso(ev.expiration_at_ms), updated_at: new Date().toISOString() },
        { onConflict: "user_id" },
      );
      if (error) return json({ error: error.message }, 500);
      return json({ ok: true, handled: type, tier });
    }

    if (REVOKE.has(type)) {
      // access ended → drop to free immediately (a later RENEWAL re-grants). Keep the row
      // with source='iap' so history/renewals stay coherent; tier='free' means no access now.
      const { error } = await db.from("entitlements").upsert(
        { user_id: uid, tier: "free", source: "iap", expires_at: expiryIso(ev.expiration_at_ms), updated_at: new Date().toISOString() },
        { onConflict: "user_id" },
      );
      if (error) return json({ error: error.message }, 500);
      return json({ ok: true, handled: type, tier: "free" });
    }

    // TEST events and anything unmapped: acknowledge so RevenueCat stops retrying.
    return json({ ok: true, ignored: type || "no type" });
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
