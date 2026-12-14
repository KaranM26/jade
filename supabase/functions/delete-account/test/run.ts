import { log, state } from "./fake.ts";
const env: Record<string, string> = { SUPABASE_URL: "x", SUPABASE_ANON_KEY: "a", SUPABASE_SERVICE_ROLE_KEY: "s", MERCHANT_DICT_SALT: "salt", ENABLEBANKING_APP_ID: "app" };
// a real throwaway RSA key so ebJwt signs
const kp = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", kp.privateKey));
env.ENABLEBANKING_PRIVATE_KEY = "-----BEGIN PRIVATE KEY-----\n" + btoa(String.fromCharCode(...der)) + "\n-----END PRIVATE KEY-----";
let handler: (r: Request) => Promise<Response> = async () => new Response();
(globalThis as any).Deno = { env: { get: (k: string) => env[k] }, serve: (h: any) => { handler = h; } };
let ebStatus = 200;
globalThis.fetch = (async (url: string, init: RequestInit) => { log.push(`EB ${init.method} ${url}`); return new Response(null, { status: ebStatus }); }) as any;
await import("./da_under_test.ts");
const post = (b: string) => handler(new Request("http://x", { method: "POST", body: b, headers: { Authorization: "Bearer t" } }));
const check = (name: string, ok: boolean) => console.log((ok ? "PASS " : "FAIL ") + name);
const errs: string[] = []; const ce = console.error; console.error = (...a: any[]) => errs.push(a.join(" "));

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
