type Row = { user_id: string; session_id: string; account_uids: string[]; created_at: string };
export const state = { user: "u1" as string | null, gateOk: true, failUpsert: 0, rows: [] as Row[] };
export const gate = async () => ({ ok: state.gateOk, tier: "plus", source: "comp", reason: "upgrade", remaining: 0 });
export const gateDenial = () => ({ denied: true });
export const activeBankSessions = async () => 0;
function query(run: (hit: (r: Row) => boolean) => unknown) {
  const filters: [string, string][] = [];
  const q = {
    eq(k: string, v: string) { filters.push([k, v]); return q; },
    then(ok: (v: unknown) => unknown) { return ok(run((r) => filters.every(([k, v]) => (r as Record<string, unknown>)[k] === v))); },
  };
  return q;
}
export function createClient(_u: string, _k: string, _o?: unknown) {
  return {
    auth: { getUser: async () => ({ data: { user: state.user ? { id: state.user } : null } }) },
    from(_t: string) {
      return {
        select: (_c: string) => query((hit) => ({ data: state.rows.filter(hit), error: null })),
        delete: () => query((hit) => { state.rows = state.rows.filter((r) => !hit(r)); return { error: null }; }),
        update: (patch: Partial<Row>) => query((hit) => { state.rows.filter(hit).forEach((r) => Object.assign(r, patch)); return { error: null }; }),
        upsert: async (row: Row, _o: unknown) => { if (state.failUpsert > 0) { state.failUpsert--; return { error: { message: "x" } }; } state.rows.push(row); return { error: null }; },
      };
    },
  };
}
