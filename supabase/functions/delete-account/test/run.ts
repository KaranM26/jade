import { log, state } from "./fake.ts";
const env: Record<string, string> = { SUPABASE_URL: "x", SUPABASE_ANON_KEY: "a", SUPABASE_SERVICE_ROLE_KEY: "s", MERCHANT_DICT_SALT: "salt", ENABLEBANKING_APP_ID: "app" };
// a real throwaway RSA key so ebJwt signs
const kp = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", kp.privateKey));
env.ENABLEBANKING_PRIVATE_KEY = "-----BEGIN PRIVATE KEY-----\n" + btoa(String.fromCharCode(...der)) + "\n-----END PRIVATE KEY-----";
let handler: (r: Request) => Promise<Response> = async () => new Response();
(globalThis as any).Deno = { env: { get: (k: string) => env[k] }, serve: (h: any) => { handler = h; } };
let ebStatus = 200;
// a throwaway EC key for the Apple client secret, and a fake Apple
const ec = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
const ecDer = new Uint8Array(await crypto.subtle.exportKey("pkcs8", ec.privateKey));
const appleEnv: Record<string, string> = { APPLE_TEAM_ID: "TEAM123456", APPLE_KEY_ID: "KEY1234567", APPLE_CLIENT_ID: "app.example.ios",
  APPLE_PRIVATE_KEY: "-----BEGIN PRIVATE KEY-----\n" + btoa(String.fromCharCode(...ecDer)) + "\n-----END PRIVATE KEY-----" };
Object.assign(env, appleEnv);
const apple = { token: 200, revoke: 200, down: false, sent: [] as { path: string; form: URLSearchParams }[] };
globalThis.fetch = (async (url: string, init: RequestInit) => {
  if (url.startsWith("https://appleid.apple.com")) {
    const path = new URL(url).pathname;
    log.push(`Apple ${path}`);
    apple.sent.push({ path, form: init.body as URLSearchParams });
    if (apple.down) throw new Error("network SECRET-CODE");
    if (path === "/auth/token") return new Response(JSON.stringify({ refresh_token: "SECRET-REFRESH" }), { status: apple.token });
    return new Response(null, { status: apple.revoke });
  }
  log.push(`EB ${init.method} ${url}`); return new Response(null, { status: ebStatus });
}) as any;
await import("./da_under_test.ts");
const post = (b: string) => handler(new Request("http://x", { method: "POST", body: b, headers: { Authorization: "Bearer t" } }));
const check = (name: string, ok: boolean) => console.log((ok ? "PASS " : "FAIL ") + name);
const errs: string[] = []; console.error = (...a: any[]) => errs.push(a.join(" "));

let r = await post('{"confirm":"delete"}'); check("wrong confirm → 400, nothing done", r.status === 400 && log.length === 0);
r = await post('{"confirm":"DELETE","x":1}'); check("extra key → 400", r.status === 400 && log.length === 0);
r = await post('not json'); check("bad json → 400", r.status === 400 && log.length === 0);
r = await handler(new Request("http://x", { method: "GET" })); check("GET → 405", r.status === 405);
state.user = null; r = await post('{"confirm":"DELETE"}'); check("signed out → 401", r.status === 401 && log.length === 0); state.user = { id: "u1" };

r = await post('{"confirm":"DELETE"}'); let j = await r.json();
console.log(log.join("\n"));
check("ok + bank_revoked true", r.status === 200 && j.ok === true && j.bank_revoked === true);
const order = ["select bank_sessions", "EB DELETE", "EB DELETE", "delete merchant_votes", "delete bank_sessions", "delete usage_counters", "delete entitlements", "deleteUser"];
check("order: revoke → votes → 3 tables → deleteUser last", order.every((p, i) => log[i].startsWith(p)) && log.length === 8);
check("votes deleted by 64-char hash", log.some((l) => l === "delete merchant_votes device_hash=hash64"));
log.length = 0; ebStatus = 500;
r = await post('{"confirm":"DELETE"}'); j = await r.json(); check("revoke fails → still deletes, bank_revoked false", j.ok && j.bank_revoked === false && log.at(-1) === "deleteUser u1");
log.length = 0; ebStatus = 404;
r = await post('{"confirm":"DELETE"}'); j = await r.json(); check("404 at EB counts as revoked", j.bank_revoked === true);
log.length = 0; state.failTable = "usage_counters";
r = await post('{"confirm":"DELETE"}'); check("table failure → 500, user NOT deleted", r.status === 500 && !log.some((l) => l.startsWith("deleteUser")));
check("no user id in error log", errs.length > 0 && errs.every((e) => !e.includes("u1")));

// ── Sign in with Apple ──
state.failTable = ""; ebStatus = 200; errs.length = 0;
const withCode = '{"confirm":"DELETE","apple_authorization_code":"SECRET-CODE"}';
const run = async (body: string) => { log.length = 0; apple.sent.length = 0; const res = await post(body); return { status: res.status, j: await res.json() }; };
const deleted = () => log.at(-1) === "deleteUser u1";

let a = await run('{"confirm":"DELETE"}');
check("old app, not an Apple login: works, no apple_revoked, no Apple call", a.status === 200 && a.j.ok && !("apple_revoked" in a.j) && apple.sent.length === 0 && deleted());
state.user = { id: "u1", app_metadata: { providers: ["apple"] } };
a = await run('{"confirm":"DELETE"}');
check("old app, Apple login: deletes, apple_revoked false, no Apple call", a.j.ok && a.j.apple_revoked === false && apple.sent.length === 0 && deleted());

a = await run(withCode);
check("code → apple_revoked true", a.j.ok && a.j.apple_revoked === true && a.j.bank_revoked === true);
const at = (p: string) => log.findIndex((l) => l.startsWith(p));
check("order: exchange → revoke → any delete → deleteUser last", at("Apple /auth/token") >= 0 && at("Apple /auth/token") < at("Apple /auth/revoke") && at("Apple /auth/revoke") < at("delete merchant_votes") && deleted());
const [tok, rev] = apple.sent.map((x) => x.form);
check("exchange sends the code", tok.get("grant_type") === "authorization_code" && tok.get("code") === "SECRET-CODE" && tok.get("client_id") === "app.example.ios");
check("revoke sends the refresh token", rev.get("token") === "SECRET-REFRESH" && rev.get("token_type_hint") === "refresh_token");
const [h, p, sig] = tok.get("client_secret")!.split(".");
const bytes = (x: string) => Uint8Array.from(atob(x.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
const claims = JSON.parse(new TextDecoder().decode(bytes(p))), head = JSON.parse(new TextDecoder().decode(bytes(h)));
check("client secret: ES256, claims, signature", head.alg === "ES256" && head.kid === "KEY1234567" && claims.iss === "TEAM123456" && claims.sub === "app.example.ios" && claims.aud === "https://appleid.apple.com" && claims.exp - claims.iat === 300 &&
  await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, ec.publicKey, bytes(sig), new TextEncoder().encode(`${h}.${p}`)));

apple.token = 400; a = await run(withCode); apple.token = 200;
check("exchange fails → still deletes, false, no revoke", a.j.ok && a.j.apple_revoked === false && apple.sent.length === 1 && deleted());
apple.revoke = 500; a = await run(withCode); apple.revoke = 200;
check("revoke fails → still deletes, false", a.j.ok && a.j.apple_revoked === false && deleted());
apple.down = true; a = await run(withCode); apple.down = false;
check("Apple unreachable → still deletes, false", a.j.ok && a.j.apple_revoked === false && deleted());
for (const k of Object.keys(appleEnv)) {
  delete env[k]; a = await run(withCode); env[k] = appleEnv[k];
  check(`missing ${k} → still deletes, false, no Apple call`, a.j.ok && a.j.apple_revoked === false && apple.sent.length === 0 && deleted());
}
env.APPLE_PRIVATE_KEY = "not a key"; a = await run(withCode); env.APPLE_PRIVATE_KEY = appleEnv.APPLE_PRIVATE_KEY;
check("unreadable key → still deletes, false", a.j.ok && a.j.apple_revoked === false && deleted());
for (const [name, v] of [["not a string", 7], ["too long", "x".repeat(2049)], ["empty", ""]] as const) {
  a = await run(JSON.stringify({ confirm: "DELETE", apple_authorization_code: v }));
  check(`code ${name} → ignored, still deletes`, a.j.ok && a.j.apple_revoked === false && apple.sent.length === 0 && deleted());
}
a = await run('{"confirm":"DELETE","apple_authorization_code":"c","x":1}');
check("code plus an unknown key → 400, nothing done", a.status === 400 && log.length === 0);
check("no code, token or user id in error log", errs.length > 0 && errs.every((e) => !/SECRET|u1|eyJ/.test(e)));
