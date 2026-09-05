# Finly — native setup: Face ID, Google login, Bank sync

The code for all three is now in `app.html` / `index.html`. What's left is config you do in **Xcode** and two **dashboards**. Do the common step first, then each feature.

> After pulling these changes, run this once so the new plugin is installed and the latest web code is bundled:
> ```bash
> npm install        # pulls @capacitor/browser
> npm run device     # copy web files + cap sync + open Xcode
> ```

---

## 0. Common — register the app's URL scheme (needed for Google + Bank)

Both the Google and bank flows return to the app through a custom link, `com.karan.finly://…`. Register the scheme once:

1. In Xcode, click the blue **App** project (top of the left sidebar) → select the **App** target → **Info** tab.
2. Scroll to **URL Types** at the bottom → click **+**.
3. Set **Identifier** = `com.karan.finly` and **URL Schemes** = `com.karan.finly`.

That single scheme handles both `com.karan.finly://login-callback` and `com.karan.finly://bank-callback`.

---

## 1. Face ID

The old `capacitor-native-biometric` plugin doesn't support Capacitor 8 (Swift Package Manager), so `cap sync` was silently skipping it — that's why the Face ID toggle never appeared. Switched to the maintained, SPM-ready fork `@capgo/capacitor-native-biometric` (same API, no app code changes).

1. Reinstall so the new plugin is pulled and the old one is removed:
   ```bash
   npm uninstall capacitor-native-biometric
   npm install
   npx cap sync ios
   ```
   After `cap sync`, the output should now list **CapacitorNativeBiometric** (alongside CapacitorApp and CapacitorBrowser). If it does, the plugin is in the build.
2. The `NSFaceIDUsageDescription` key is already in your Info.plist, so nothing to add there.
3. Run the app. Unlock once with your passphrase, then go to **Settings → Unlock with Face ID** — the toggle will now appear. Turn it on.
4. Force-quit and reopen — it should ask for Face ID instead of the passphrase. The passphrase stays as a fallback.

---

## 2. Google login (no more Netlify bounce)

1. **Supabase dashboard** → your project → **Authentication → URL Configuration → Redirect URLs** → **Add URL** → `com.karan.finly://login-callback` → save.
2. (Google provider is already enabled — nothing else to change there.)
3. Run the app → **Sign in with Google**. It opens an in-app Safari sheet, you authenticate, and it drops straight back into the app — no Netlify.

If you'd rather skip this entirely for now: **email + password sign-in already works in the app** with zero setup.

---

## 3. Bank sync

Enable Banking only accepts **https** redirect URLs (not custom app schemes — that's the "unsupported scheme" error). So the bank returns to a tiny https **bridge** hosted as a Supabase function, which bounces into the app. No Netlify needed.

1. **Deploy the bridge function** (must be public — the bank redirect carries no Finly login token):
   ```bash
   supabase functions deploy bank-callback --no-verify-jwt
   ```
2. **Enable Banking dashboard** → your application → **Redirect URLs** → add your bridge URL → save:
   ```
   https://agdzhjmtainufezpgamx.supabase.co/functions/v1/bank-callback
   ```
   (That's your `SUPABASE_URL` + `/functions/v1/bank-callback`.)
3. Run the app → connect a bank. The consent page opens in an in-app sheet; afterward you'll briefly see a "Returning to Finly…" page that drops you back into the app to finish.
4. Needs Google/email login working first (the bank service checks your signed-in session).

> The custom scheme `com.karan.finly://bank-callback` is still used — but only *inside* the app, by the bridge bouncing back. You do **not** register it with Enable Banking; you register the https bridge URL above.

---

## Notes
- Free Apple ID: the app signature lasts ~7 days, so re-run from Xcode weekly. A paid Apple Developer account ($99/yr) removes that and is needed for the App Store.
- Re-run `npm run device` whenever you change the web files, so the bundle inside the app updates.
- Everything is guarded by a native check, so the web build on Netlify behaves exactly as before — none of this affects the browser version.
