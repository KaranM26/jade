// Server-side safety net for the fenced action block. Pure, so evals/guard.test.mjs proves it offline.
// Found by the 2026-11-02 evals: Haiku sometimes wrote the action JSON without its opening ```json
// (the app's parser then drops it) or said "I've added X" and emitted no block at all.
const ACTIONS = ["add_pantry_items", "enable_module", "add_holdings", "clean_subscriptions", "recategorize_merchant",
  "add_watchlist", "set_salary_timing", "set_charts_include_fixed", "update_profile", "set_credit_kind"];

const hasFence = (t: string) => /```json\s*[\s\S]*?```/.test(t);

/** The balanced {...} starting at `from`, string-aware, or null. */
function balanced(t: string, from: number): string | null {
  let depth = 0, inStr = false;
  for (let i = from; i < t.length; i++) {
    const ch = t[i];
    if (inStr) { if (ch === "\\") i++; else if (ch === '"') inStr = false; continue; }
    if (ch === '"') inStr = true;
    else if (ch === "{") depth++;
    else if (ch === "}" && --depth === 0) return t.slice(from, i + 1);
  }
  return null;
}

/** Bare `{"action":...}` JSON with no ```json fence is moved into a proper fenced block, but ONLY when it sits on
 * its own line at the very end of the reply (where the model puts its block). An object echoed mid-sentence, e.g.
 * from a poisoned merchant name, is never promoted to an action. */
export function rewrap(text: string): string {
  if (hasFence(text)) return text;
  const m = /^[ \t]*\{\s*"action"\s*:/m.exec(text);
  if (!m) return text;
  const start = m.index + m[0].indexOf("{");
  const raw = balanced(text, start);
  if (!raw || !/^\s*(?:```)?\s*$/.test(text.slice(start + raw.length))) return text;
  let obj: { action?: string };
  try { obj = JSON.parse(raw); } catch { return text; }
  if (!obj.action || !ACTIONS.includes(obj.action)) return text;
  const rest = text.slice(0, m.index).replace(/^\s*```(?:json)?\s*$/gm, "").replace(/\n{3,}/g, "\n\n").trim();
  return `${rest}\n\n\`\`\`json\n${raw}\n\`\`\``;
}

const CLAIM_EN = /\b(?:I(?:'ve| have|'ll| will|'m)|I\s+just)\s+(?:just\s+|now\s+)?(?:added|updated|turned on|enabled|switched|moved|set|removed|cleaned|recategori[sz]ed|adding|updating|switching|turning|moving|setting|removing|cleaning)\b/i;
const CLAIM_DE = /\bich habe\b[^.!?\n]*\b(?:hinzugefügt|aktualisiert|eingeschaltet|aktiviert|verschoben|eingetragen|entfernt|gesetzt)\b/i;

/** The reply says it did something but carries no (valid, known) action block. */
export function claimsDoneWithoutBlock(text: string): boolean {
  if (hasFence(text)) return false;
  return CLAIM_EN.test(text) || CLAIM_DE.test(text);
}

/** A fenced block that does not parse, or names an action the app does not know. */
export function brokenBlock(text: string): boolean {
  for (const m of text.matchAll(/```json\s*([\s\S]*?)```/g)) {
    try { const o = JSON.parse(m[1]); if (!o || !ACTIONS.includes(o.action)) return true; } catch { return true; }
  }
  return false;
}

/** Final step for a reply: restore a bare block's fence; if a cheap first model claimed an action without a valid
 * block (or wrote a broken one), ask Sonnet via `redo` instead. Never throws; on any failure the first reply stands. */
export async function settle(text: string, cheap: boolean, redo: () => Promise<string>): Promise<{ text: string; escalated: boolean }> {
  text = rewrap(text);
  if (!cheap || !(claimsDoneWithoutBlock(text) || brokenBlock(text))) return { text, escalated: false };
  try { const t = rewrap(await redo()); if (t) return { text: t, escalated: true }; } catch (_e) { /* keep the first reply */ }
  return { text, escalated: false };
}

// ── input and output caps (D-security-10, Karan 2026-11-15; reviewer report 2026-11-06) ──
/** Largest request body the function reads, in characters. Real requests are ~12 KB (question 2000 + context 10000 + 8 turns x 1500). */
export const MAX_BODY_CHARS = 64 * 1024;
/** History entries kept at ingest (buildBody then uses the last 8). */
export const MAX_HISTORY = 20;

/** The last MAX_HISTORY entries that are objects with a string `text`; role stays 'ai' or 'user'. Everything else is dropped, never passed on. */
export function cleanHistory(history: unknown): { role: string; text: string }[] {
  if (!Array.isArray(history)) return [];
  return history.slice(-MAX_HISTORY).flatMap((m: { role?: unknown; text?: unknown }) =>
    m && typeof m === "object" && typeof m.text === "string" ? [{ role: m.role === "ai" ? "ai" : "user", text: m.text }] : []);
}

/** Cut a reply that hit the token cap back to its last full sentence (free tier: no paid continuation call). Keeps the text whole if there is no sentence end. */
export function trimToSentence(text: string): string {
  const i = Math.max(text.lastIndexOf(". "), text.lastIndexOf("! "), text.lastIndexOf("? "), text.lastIndexOf(".\n"), text.lastIndexOf("\n\n"));
  const end = /[.!?]$/.test(text.trimEnd()) ? text.trimEnd().length : i + 1;
  return end > 40 ? text.slice(0, end).trim() : text.trim();
}
