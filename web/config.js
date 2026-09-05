// ════════════════════════════════════════════════════════════
// JADE - configuration
// Paste your values from: Supabase Dashboard → Settings → API
// The anon key is SAFE to ship in the browser - row-level
// security in the database is what protects the data.
// ════════════════════════════════════════════════════════════
// The app's display name — the ONE place to change it. Used by app.html + index.html.
// The app AND the assistant are called Jade (decided 2026-07-29, 01-frame.html).
window.APP_NAME = 'Jade';

// NOTE: FINLY_CONFIG stays. It is a functional identifier, not a name — renaming it
// would mean touching every consumer for zero user-visible gain. Same reasoning for
// the com.karan.finly:// scheme (live bank-consent redirects) and the finly_* keys
// (renaming them would orphan every existing user's encrypted local store).
window.FINLY_CONFIG = {
  SUPABASE_URL: 'https://agdzhjmtainufezpgamx.supabase.co',
  SUPABASE_ANON_KEY: 'sb_publishable_7Bel1_phInNB6KsQ2oSW_Q_apXG2B9_',
};
