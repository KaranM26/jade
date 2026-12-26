// ════════════════════════════════════════════════════════════
// JADE CLOUD - "bank" Edge Function (Enable Banking)
// Talks to api.enablebanking.com with an RS256 JWT signed by the
// application private key. The key never reaches the browser.
//
// Deploy:   supabase functions deploy bank
// Secrets:  supabase secrets set ENABLEBANKING_APP_ID=...
//           supabase secrets set ENABLEBANKING_PRIVATE_KEY="$(cat private.pem)"
// Ops (POST body {op, ...}): list_banks | connect | finalize | fetch_tx | balances | forget_session
// ════════════════════════════════════════════════════════════
import { createClient } from "jsr:@supabase/supabase-js@2";
import { activeBankSessions, gate, gateDenial } from "../_shared/entitlements.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const EB = "https://api.enablebanking.com";

// ── RS256 JWT for Enable Banking ──
function b64url(data: Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let bin = "";
  bytes.forEach((b) => bin += String.fromCharCode(b));
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
async function importPrivateKey(pem: string): Promise<CryptoKey> {
  const clean = pem.replace(/-----BEGIN PRIVATE KEY-----/, "").replace(/-----END PRIVATE KEY-----/, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(clean), (c) => c.charCodeAt(0));
  return crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
}
async function ebJwt(): Promise<string> {
  const appId = Deno.env.get("ENABLEBANKING_APP_ID")!;
  const key = await importPrivateKey(Deno.env.get("ENABLEBANKING_PRIVATE_KEY")!);
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ typ: "JWT", alg: "RS256", kid: appId }));
  const body = b64url(JSON.stringify({ iss: "enablebanking.com", aud: "api.enablebanking.com", iat: now, exp: now + 3600 }));
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${body}`)));
  return `${header}.${body}.${b64url(sig)}`;
}
async function eb(path: string, init: RequestInit = {}): Promise<unknown> {
  const jwt = await ebJwt();
  const resp = await fetch(`${EB}${path}`, {
    ...init,
    headers: { "Authorization": `Bearer ${jwt}`, "Content-Type": "application/json", ...(init.headers ?? {}) },
  });
  const data = await resp.json();
  if (!resp.ok) throw new Error((data as { message?: string }).message ?? `Enable Banking error ${resp.status}`);
  return data;
}

/** Ends the consent at Enable Banking. Already gone (404) counts as revoked. */
async function revokeSession(sessionId: string): Promise<boolean> {
  try {
    const r = await fetch(`${EB}/sessions/${encodeURIComponent(sessionId)}`, {
      method: "DELETE", headers: { "Authorization": `Bearer ${await ebJwt()}` }, signal: AbortSignal.timeout(5000),
    });
    await r.body?.cancel();
    return r.ok || r.status === 404;
  } catch { return false; }
}

/** The account ids this user connected (written at finalize). Our app key can read ANY
 *  linked account at Enable Banking, so nothing is fetched for an id that is not here. */
// deno-lint-ignore no-explicit-any
async function ownAccounts(db: any, userId: string): Promise<Set<string>> {
  const { data, error } = await db.from("bank_sessions").select("account_uids").eq("user_id", userId);
  if (error) throw new Error("Could not check the bank connection");
  return new Set((data ?? []).flatMap((r: { account_uids?: string[] }) => r.account_uids ?? []));
}

function json(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  try {
    // verify the Jade user
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
    );
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return json({ error: "Not signed in" }, 401);

    const body = await req.json();

    // ── entitlement gate: bank sync is Plus/Max. Browsing the bank list stays free
    //    (the pane needs it to render the connect UI that opens the paywall). ──
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    // forget_session is not gated: someone whose plan lapsed must still be able to disconnect.
    if (body.op !== "list_banks" && body.op !== "forget_session") {
      const g = await gate(db, user.id, "bank");
      if (!g.ok) return json(gateDenial(g, "bank"));
      if (body.op === "connect" && g.source !== "comp" && g.source !== "trial") {
        // Connection cap (3 Plus / 5 Max) counted from the server-side bank_sessions
        // ledger written at finalize - the local bank_connections table is invisible
        // to the server, so THIS is the countable truth. Consents expire ≤ 90 days.
        const cap = g.tier === "max" ? 5 : 3;
        const n = await activeBankSessions(db, user.id);
        if (n >= cap) {
          // on Plus, Max lifts the cap (upgrade); on Max it's a hard product limit
          return json(gateDenial({ ok: false, reason: g.tier === "plus" ? "upgrade" : "limit", tier: g.tier, remaining: 0 }, "bank_cap"));
        }
      }
    }

    // client calls this after the LAST local account of a session is disconnected: ends the
    // consent at Enable Banking and frees the cap slot. Only the caller's own sessions.
    // {release_only:true} (renewal at the cap): free the slot but leave the consent alive
    // until the new one is in place; the row stays so it can still be revoked later.
    if (body.op === "forget_session") {
      const sid = String(body.session_id ?? "");
      const mine = () => db.from("bank_sessions");
      const { data: rows, error } = await mine().select("session_id").eq("user_id", user.id).eq("session_id", sid);
      if (error) throw new Error("Could not disconnect");
      if (!rows?.length) return json({ ok: true });
      if (body.release_only === true) {
        await mine().update({ created_at: new Date(0).toISOString() }).eq("user_id", user.id).eq("session_id", sid);
        return json({ ok: true, revoked: false });
      }
      if (await revokeSession(sid)) {
        await mine().delete().eq("user_id", user.id).eq("session_id", sid);
        return json({ ok: true, revoked: true });
      }
      // Keep the row (delete-account can try again) but stop serving its accounts.
      await mine().update({ account_uids: [] }).eq("user_id", user.id).eq("session_id", sid);
      console.error("bank: consent revoke failed");
      return json({ ok: true, revoked: false });
    }

    if (body.op === "list_banks") {
      const country = String(body.country ?? "AT").toUpperCase().slice(0, 2);
      const data = await eb(`/aspsps?country=${country}`) as { aspsps: { name: string; country: string; logo?: string }[] };
      return json({ banks: (data.aspsps ?? []).map((a) => ({ name: a.name, country: a.country, logo: a.logo ?? null })) });
    }

    if (body.op === "connect") {
      const validUntil = new Date(Date.now() + 89 * 86400000).toISOString();
      const data = await eb("/auth", {
        method: "POST",
        body: JSON.stringify({
          access: { valid_until: validUntil },
          aspsp: { name: String(body.bank_name), country: String(body.country ?? "AT").toUpperCase() },
          state: crypto.randomUUID(),
          redirect_url: String(body.redirect_url),
          psu_type: "personal",
        }),
      }) as { url: string };
      return json({ url: data.url });
    }

    if (body.op === "finalize") {
      const data = await eb("/sessions", { method: "POST", body: JSON.stringify({ code: String(body.code) }) }) as {
        session_id: string;
        accounts: { uid: string; name?: string; currency?: string; account_id?: { iban?: string } }[];
        aspsp: { name: string; country: string };
        access?: { valid_until?: string };
      };
      const accounts = (data.accounts ?? []).map((a) => ({
        session_id: data.session_id,
        account_uid: a.uid,
        bank_name: data.aspsp?.name ?? "Bank",
        bank_country: data.aspsp?.country ?? "AT",
        account_name: a.name ?? "",
        iban_masked: a.account_id?.iban ? "····" + a.account_id.iban.slice(-4) : "",
        currency: a.currency ?? "EUR",
        account_type: (a as { cash_account_type?: string }).cash_account_type ?? null, // CACC = current, CARD = credit/debit card, etc.
        account_usage: (a as { usage?: string }).usage ?? null,                          // PRIV = personal, ORGA = business
        valid_until: data.access?.valid_until ?? null,
      }));
      // record the consent in the server-side ledger (the cap, and who may read these accounts).
      // Without the row the accounts cannot be read, so a failed write ends the consent and says so.
      const record = () =>
        db.from("bank_sessions").upsert(
          { user_id: user.id, session_id: data.session_id, account_uids: accounts.map((a) => a.account_uid), created_at: new Date().toISOString() },
          { onConflict: "user_id,session_id" },
        );
      let saved = await record();
      if (saved.error) saved = await record();
      if (saved.error) {
        await revokeSession(data.session_id);
        return json({ error: "Could not save the bank connection. Please connect again." }, 500);
      }
      return json({ accounts });
    }

    if (body.op === "fetch_tx") {
      const uid = String(body.account_uid);
      if (!(await ownAccounts(db, user.id)).has(uid)) {
        return json({ error: "This bank connection is no longer linked. Please reconnect it." }, 403);
      }
      const daysAgo = (n: number) => new Date(Date.now() - n * 86400000).toISOString().slice(0, 10);
      const requested = String(body.date_from ?? daysAgo(90));

      type OutTx = { external_id: string | null; date: string; merchant: string; amount: number; currency: string; side: "DBIT" | "CRDT"; mcc: string | null; tx_date: string | null; booking_date: string | null; value_date: string | null };

      // Paginate all booked transactions from a given start date.
      // Banks expose the deepest history only for ~1h after consent; after that
      // most cap at 90 days. We page generously, with a hard ceiling.
      async function fetchFrom(dateFrom: string): Promise<OutTx[]> {
        let continuation: string | null = null;
        const out: OutTx[] = [];
        for (let page = 0; page < 40; page++) {
          const qs = new URLSearchParams({ date_from: dateFrom });
          if (continuation) qs.set("continuation_key", continuation);
          const data = await eb(`/accounts/${encodeURIComponent(uid)}/transactions?${qs}`) as {
            transactions: {
              entry_reference?: string;
              transaction_amount: { amount: string; currency: string };
              creditor?: { name?: string };
              debtor?: { name?: string };
              credit_debit_indicator: "DBIT" | "CRDT";
              status: string;
              booking_date?: string;
              value_date?: string;
              transaction_date?: string;
              remittance_information?: string[];
              merchant_category_code?: string;
              bank_transaction_code?: { description?: string };
            }[];
            continuation_key?: string;
          };
          for (const t of data.transactions ?? []) {
            if (t.status && t.status !== "BOOK") continue; // only booked transactions
            const amount = Math.abs(parseFloat(t.transaction_amount?.amount ?? "0"));
            if (!amount) continue;
            const side = t.credit_debit_indicator === "CRDT" ? "CRDT" : "DBIT";
            const counterparty = side === "DBIT" ? t.creditor?.name : t.debtor?.name;
            // Card payments often leave creditor/debtor empty and put the merchant in the
            // remittance text; fall back through what's available so categorisation has something.
            const remit = (t.remittance_information ?? []).filter(Boolean).join(" ").trim();
            const merchant = (counterparty || remit || t.bank_transaction_code?.description || "Bank transaction").slice(0, 80);
            out.push({
              external_id: t.entry_reference ?? null,
              date: t.booking_date ?? t.value_date ?? new Date().toISOString().slice(0, 10),
              merchant,
              amount,
              currency: t.transaction_amount?.currency ?? "EUR",
              side,
              mcc: t.merchant_category_code ?? null,
              // Flow 12 reconciliation: when the shop happened vs when the bank booked it (null when the bank omits them)
              tx_date: t.transaction_date ?? null,
              booking_date: t.booking_date ?? null,
              value_date: t.value_date ?? null,
            });
          }
          continuation = data.continuation_key ?? null;
          if (!continuation) break;
        }
        return out;
      }

      // Some banks reject a date_from earlier than the account-opening date, or
      // earlier than they'll serve. Walk the request back through shorter windows
      // until one succeeds, so the user always gets the deepest range available.
      // ISO date strings sort chronologically: an EARLIER date is a SMALLER string (more history).
      // Fallbacks must request the same or LESS history than asked (date >= requested), never more.
      const ladder = [requested, daysAgo(730), daysAgo(365), daysAgo(180), daysAgo(90), daysAgo(30)]
        .filter((d, i, a) => a.indexOf(d) === i && d >= requested);
      let lastErr: unknown = null;
      for (const from of ladder) {
        try {
          const transactions = await fetchFrom(from);
          return json({ transactions, from });
        } catch (e) {
          lastErr = e;
        }
      }
      throw lastErr ?? new Error("Could not fetch transactions");
    }

    if (body.op === "balances") {
      const uids: string[] = Array.isArray(body.account_uids) ? body.account_uids.slice(0, 20).map(String) : [];
      // Prefer the BOOKING balance - it's what users reconcile against in their banking
      // app. Banks name it differently: CLBD (closing booked), ITBD (interim booked,
      // i.e. today's booking balance), OPBD/PRCD (opening / previously closed booked).
      // XPCD (booked + pending) comes next. The "available" types (ITAV/CLAV) are a
      // last resort only: banks (confirmed: Bank Austria) report the drawing limit
      // there, i.e. balance PLUS overdraft facility, which inflates the number.
      type Bal = { balance_amount: { amount: string; currency: string }; balance_type: string; credit_limit_included?: boolean; name?: string };
      const PREF = ["CLBD", "ITBD", "OPBD", "PRCD", "XPCD", "ITAV", "CLAV"];
      const out: { account_uid: string; amount: number | null; currency: string | null; type: string | null; all?: { type: string; amount: number; cl: boolean; name?: string }[] }[] = [];
      const num = (b: Bal) => parseFloat(b.balance_amount.amount);
      const mine = await ownAccounts(db, user.id);
      for (const uid of uids) {
        try {
          if (!mine.has(uid)) throw new Error("not linked");
          const data = await eb(`/accounts/${encodeURIComponent(uid)}/balances`) as { balances: Bal[] };
          const list = data.balances ?? [];
          // Bank Austria reports the SAME type twice: once with the overdraft / drawing
          // frame folded in (higher, "credit limit included"), once without (the real
          // balance). Two safeguards: (1) drop any balance the bank flags as including the
          // credit limit; (2) if a chosen type still has duplicates, take the LOWER amount -
          // the higher one has the frame baked in (adding a credit line only ever inflates).
          const pool = list.filter((b) => b.credit_limit_included !== true);
          const src = pool.length ? pool : list;
          const best = PREF.map((t) => {
            const same = src.filter((b) => b.balance_type === t);
            return same.length ? same.reduce((lo, b) => (num(b) < num(lo) ? b : lo), same[0]) : null;
          }).find(Boolean) ?? src[0];
          out.push({
            account_uid: uid,
            amount: best ? num(best) : null,
            currency: best?.balance_amount.currency ?? null,
            type: best?.balance_type ?? null,
            // every balance the bank reported (incl. the credit-limit flag + name) so the
            // client can show which was used and why the alternatives were skipped
            all: list.map((b) => ({ type: b.balance_type, amount: num(b), cl: b.credit_limit_included === true, name: b.name })),
          });
        } catch (_e) {
          out.push({ account_uid: uid, amount: null, currency: null, type: null });
        }
      }
      return json({ balances: out });
    }

    return json({ error: "Unknown op" }, 400);
  } catch (err) {
    return json({ error: (err as Error).message }, 500);
  }
});
