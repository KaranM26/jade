// ════════════════════════════════════════════════════════════
// FINLY - "bank-callback" bridge
// Enable Banking (PSD2) only accepts HTTPS redirect URLs, not custom app
// schemes. So the bank returns here (an https URL), and we immediately
// 302-redirect into the native app via com.karan.finly://bank-callback,
// carrying the auth code. The app's deep-link listener then finalizes.
//
// Why a 302 (not an HTML page): the Edge runtime was serving our HTML page as
// text/plain, so Safari downloaded it instead of running its redirect script.
// A server-side redirect is content-type independent and is the standard way a
// web auth flow hands control back to a native app.
//
// Deploy (must be public - the bank redirect carries no Finly JWT):
//   supabase functions deploy bank-callback --no-verify-jwt
//
// Register this URL in Enable Banking as an allowed redirect:
//   https://<your-project>.supabase.co/functions/v1/bank-callback
// ════════════════════════════════════════════════════════════
const APP_URL = "com.karan.finly://bank-callback";

Deno.serve((req) => {
  const inUrl = new URL(req.url);
  // Forward only the params we expect, so nothing arbitrary is reflected.
  const params = new URLSearchParams();
  for (const k of ["code", "state", "error", "error_description"]) {
    const v = inUrl.searchParams.get(k);
    if (v) params.set(k, v);
  }
  const target = APP_URL + (params.toString() ? "?" + params.toString() : "");

  // 302 straight into the app. If a browser ever refuses to auto-follow a custom
  // scheme, the tiny HTML body gives the user a tappable link as a fallback.
  return new Response(
    `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">` +
    `<p style="font-family:-apple-system,sans-serif;text-align:center;margin-top:40px">Returning to Finly…<br><br>` +
    `<a href="${target}" style="background:#4F46E5;color:#fff;text-decoration:none;padding:13px 22px;border-radius:12px;display:inline-block;font-weight:600">Return to Finly</a></p>`,
    {
      status: 302,
      headers: {
        "Location": target,
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "no-store",
      },
    },
  );
});
