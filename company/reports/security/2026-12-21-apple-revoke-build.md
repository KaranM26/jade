# D-security-16 Apple step: server half built, not deployed (2026-12-21)
Branch claude/co-security-d64bd1 @ d306eeca. Rollback: git revert d306eeca (previous head 6270bd0d). sh supabase/functions/delete-account/test/run.sh: 32 PASS, 0 FAIL. deno check: ok. Fake Apple only; never run against Apple.
Request: {"confirm":"DELETE","apple_authorization_code":"..."} (code optional). Response adds apple_revoked for Apple logins. Shape sent to Engineering, queued, not yet confirmed.
Limit: the function does not check that the code belongs to the same Apple ID as the account.

## Karan's steps (nothing done)
1. developer.apple.com > Certificates, Identifiers & Profiles > Keys > +. Name it, tick Sign in with Apple, Configure > primary App ID app.jade.mobile > Save, Register. Download the .p8 (only once). Note the Key ID; Team ID is on the Membership details page.
2. Supabase dashboard > Authentication > Sign In / Providers > Apple > "Client IDs". It should list app.jade.mobile. APPLE_CLIENT_ID = that iOS id (not a web Services ID).
3. Secrets (run yourself; keep the .p8 out of the repo):
   supabase secrets set APPLE_TEAM_ID=<team> APPLE_KEY_ID=<key> APPLE_CLIENT_ID=app.jade.mobile APPLE_PRIVATE_KEY="$(cat <path-to>/AuthKey_<key>.p8)"
4. Release order: (a) secrets, (b) supabase functions deploy delete-account, (c) only then ship the app that sends the code (today's function rejects the extra field with 400). No migration needed for this step.
5. After deploy, test with a throwaway Apple login: delete, expect apple_revoked true, and Jade gone from Settings > Apple Account > Sign in with Apple.
CORRECTION 2026-12-21: delete-account IS live (v1, read-only check of the project); earlier 'not deployed' notes were wrong. The Apple step needs a REDEPLOY. Live v1 answers 400 to the extra code key; Engineering's app retries with confirm alone.
