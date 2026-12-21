export const log: string[] = [];
export const state = { user: { id: "u1" } as { id: string; app_metadata?: { providers: string[] } } | null, failTable: "" };
export function createClient(_u: string, key: string, _o?: unknown) {
  return {
    auth: {
      getUser: async () => ({ data: { user: state.user } }),
      admin: { deleteUser: async (id: string) => { log.push(`deleteUser ${id}`); return { error: null }; } },
    },
    from(t: string) {
      return {
        select(_c: string) { return { eq: async (_k: string, _v: string) => (log.push(`select ${t}`), { data: t === "bank_sessions" ? [{ session_id: "s1" }, { session_id: "s2" }] : [], error: null }) }; },
        delete() { return { eq: async (k: string, v: string) => { log.push(`delete ${t} ${k}=${v.length > 20 ? "hash" + v.length : v}`); return { error: state.failTable === t ? { message: "x" } : null }; } }; },
      };
    },
  };
}
