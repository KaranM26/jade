// Does deleting an Enable Banking session twice return 404? SANDBOX APP ONLY: it ends the session.
// EB_APP_ID=<sandbox app id> EB_KEY=<path to sandbox .pem> node scratchpad/eb_repeat_delete.mjs <sandbox session id>
import { createSign } from "node:crypto";
import { readFileSync } from "node:fs";

const { EB_APP_ID, EB_KEY } = process.env, id = process.argv[2];
if (!EB_APP_ID || !EB_KEY || !id) { console.error("need EB_APP_ID, EB_KEY and a session id"); process.exit(1); }
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
const now = Math.floor(Date.now() / 1000);
const head = `${b64({ typ: "JWT", alg: "RS256", kid: EB_APP_ID })}.${b64({ iss: "enablebanking.com", aud: "api.enablebanking.com", iat: now, exp: now + 300 })}`;
const jwt = `${head}.${createSign("RSA-SHA256").update(head).sign(readFileSync(EB_KEY), "base64url")}`;
const call = (method, path) => fetch("https://api.enablebanking.com" + path, { method, headers: { Authorization: `Bearer ${jwt}` } });

// refuse to run against a production application
const app = await (await call("GET", "/application")).json();
if (app.environment !== "SANDBOX") { console.error(`not a sandbox app (environment: ${app.environment}); nothing deleted`); process.exit(1); }
for (const n of ["first", "second", "third"]) console.log(n, (await call("DELETE", `/sessions/${encodeURIComponent(id)}`)).status);
