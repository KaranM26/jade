import { state } from "./fake.ts";
const env: Record<string, string> = { SUPABASE_URL: "x", SUPABASE_ANON_KEY: "a", SUPABASE_SERVICE_ROLE_KEY: "s", ENABLEBANKING_APP_ID: "app" };
const kp = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", kp.privateKey));
env.ENABLEBANKING_PRIVATE_KEY = "-----BEGIN PRIVATE KEY-----\n" + btoa(String.fromCharCode(...der)) + "\n-----END PRIVATE KEY-----";
let handler: (r: Request) => Promise<Response> = async () => new Response();
(globalThis as any).Deno = { env: { get: (k: string) => env[k] }, serve: (h: any) => { handler = h; } };
const calls: string[] = [];
let revokeStatus = 200;
globalThis.fetch = (async (url: string, init: RequestInit = {}) => {
  const method = init.method ?? "GET", path = new URL(url).pathname;
  calls.push(`${method} ${path}`);
  if (method === "DELETE") return new Response(null, { status: revokeStatus });
  if (path === "/sessions") return Response.json({ session_id: "s-new", accounts: [{ uid: "a-new" }], aspsp: { name: "Bank", country: "AT" } });
  if (path.endsWith("/balances")) return Response.json({ balances: [{ balance_type: "CLBD", balance_amount: { amount: "5", currency: "EUR" } }] });
  return Response.json({ transactions: [] });
}) as any;
console.error = () => {};
await import("./bank_under_test.ts");
const call = async (body: unknown) => { calls.length = 0; const r = await handler(new Request("http://x", { method: "POST", body: JSON.stringify(body) })); return { status: r.status, j: await r.json() }; };
const check = (name: string, ok: boolean) => console.log((ok ? "PASS " : "FAIL ") + name);
const reset = () => { state.gateOk = true; state.failUpsert = 0; revokeStatus = 200; state.rows = [
  { user_id: "u1", session_id: "s1", account_uids: ["a1"], created_at: new Date().toISOString() },
  { user_id: "u2", session_id: "s2", account_uids: ["a2"], created_at: new Date().toISOString() }]; };

reset(); let r = await call({ op: "fetch_tx", account_uid: "a1" });
check("own account: transactions", r.status === 200 && calls[0] === "GET /accounts/a1/transactions");
r = await call({ op: "fetch_tx", account_uid: "a2" });
check("another user's account: 403, bank never called", r.status === 403 && calls.length === 0);
for (const bad of ["../application", "../sessions/s2?", "%2e%2e/application#", "a1/../a2"]) {
  r = await call({ op: "fetch_tx", account_uid: bad });
  check(`crafted id ${bad}: 403, bank never called`, r.status === 403 && calls.length === 0);
}
r = await call({ op: "balances", account_uids: ["a1", "a2", "../application"] });
check("balances: only the own account is read", r.j.balances[0].amount === 5 && r.j.balances[1].amount === null && r.j.balances[2].amount === null && calls.join() === "GET /accounts/a1/balances");

r = await call({ op: "forget_session", session_id: "s2" });
check("disconnect another user's session: nothing happens", calls.length === 0 && state.rows.length === 2);
r = await call({ op: "forget_session", session_id: "s1" });
check("disconnect: revoked at EB, row gone", r.j.revoked === true && calls.join() === "DELETE /sessions/s1" && state.rows.length === 1);
reset(); revokeStatus = 404; r = await call({ op: "forget_session", session_id: "s1" });
check("disconnect: 404 counts as revoked", r.j.revoked === true && state.rows.length === 1);
reset(); revokeStatus = 500; r = await call({ op: "forget_session", session_id: "s1" });
check("revoke fails: row kept for later, accounts no longer served", r.j.revoked === false && state.rows.length === 2 && state.rows[0].account_uids.length === 0);
reset(); state.gateOk = false; r = await call({ op: "forget_session", session_id: "s1" });
check("lapsed plan can still disconnect", r.j.revoked === true);
r = await call({ op: "fetch_tx", account_uid: "a2" });
check("lapsed plan cannot fetch", r.j.denied === true);
reset(); r = await call({ op: "forget_session", session_id: "s1", release_only: true });
check("release_only: no revoke, row kept, slot freed", calls.length === 0 && state.rows.length === 2 && state.rows[0].created_at.startsWith("1970"));
r = await call({ op: "forget_session", session_id: "s1" });
check("… then revoked after the new consent", r.j.revoked === true && state.rows.length === 1);

reset(); r = await call({ op: "finalize", code: "c" });
check("finalize records the account", r.status === 200 && state.rows.some((x) => x.account_uids.includes("a-new")));
reset(); state.failUpsert = 1; r = await call({ op: "finalize", code: "c" });
check("one failed ledger write is retried", r.status === 200 && state.rows.length === 3);
reset(); state.failUpsert = 2; r = await call({ op: "finalize", code: "c" });
check("ledger write fails twice: consent ended, error", r.status === 500 && calls.includes("DELETE /sessions/s-new"));
