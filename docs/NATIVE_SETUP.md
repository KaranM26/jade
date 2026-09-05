# Finly — Native app (Capacitor) setup

Wrap the existing web app as a real iOS/Android app, with **Face ID / fingerprint unlock** replacing the passphrase. The web code already contains the biometric hooks (they're inert on the web and switch on automatically inside the native shell), so this is mostly tooling you run on your Mac.

> You can't do this step in the browser — it needs Xcode (iOS) and/or Android Studio on your machine.

## What you need
- A Mac with **Xcode** (for iOS) and/or **Android Studio** (for Android)
- **Node.js**, and **CocoaPods** (`sudo gem install cocoapods`) for iOS
- An **Apple Developer account** (~€99/yr) to ship to the App Store (not needed to run on your own device via Xcode)

## 1. Install
From the `finly-cloud` folder:
```bash
npm install
```
This pulls Capacitor + the biometric plugin from `package.json`. (If a version is incompatible with the current Capacitor release, install the latest explicitly: `npm i @capacitor/core@latest @capacitor/cli@latest @capacitor/ios@latest @capacitor/android@latest @capacitor/app@latest capacitor-native-biometric@latest`.)

## 2. Put the web files where Capacitor expects them
`capacitor.config.json` points `webDir` at `www/`. Copy the static site into it:
```bash
mkdir -p www
cp index.html app.html privacy.html terms.html config.js manifest.webmanifest sw.js www/
cp -R icons www/
```
(Re-run this copy whenever you change the web files, then `npx cap sync`.)

## 3. Add the platforms
```bash
npx cap add ios
npx cap add android
npx cap sync
```

## 4. iOS: allow Face ID
In Xcode, open `ios/App/App/Info.plist` and add:
```xml
<key>NSFaceIDUsageDescription</key>
<string>Unlock Finly with Face ID.</string>
```

## 5. Run it
```bash
npx cap open ios       # then Run on a device/simulator in Xcode
# or
npx cap open android   # then Run in Android Studio
```
On device: open Finly → unlock once with your passphrase → **Settings → Account & data → "Unlock with Face ID / fingerprint"** appears (it's hidden on the web). Turn it on. Next cold launch asks for biometrics instead of the passphrase. The passphrase stays as the recovery fallback.

## 6. Bank sync deep link (do before shipping)
The bank consent flow redirects out to the bank and back. In the browser that's a normal URL; in the native shell it must return via a **deep link**. Two parts:
1. Register a redirect URL Enable Banking will accept (a custom scheme like `finly://bank-callback`, or a Universal/App Link on your domain) and use it as `redirect_url` in the `bank` → `connect` call for native builds.
2. Handle the return with the `@capacitor/app` plugin — listen for `appUrlOpen`, pull the `code` query param, and call `finalizeBankConnect(code)`. Sketch:
```js
import { App } from '@capacitor/app';
App.addListener('appUrlOpen', ({ url }) => {
  const code = new URL(url).searchParams.get('code');
  if (code) finalizeBankConnect(code);
});
```
This also removes the redirect reload, so biometrics never re-prompt mid-setup.

## Notes
- The biometric plugin used is `capacitor-native-biometric` (exposes `window.Capacitor.Plugins.NativeBiometric`). If you switch plugins, update the calls in `app.html`'s biometric helpers (`nativeBio()` and around it).
- Everything stays **local-first**: the passphrase is held in the iOS Keychain / Android Keystore, released only by a biometric check. Your financial data never leaves the device except the transient AI/bank calls, exactly as on the web.
- Keep shipping the web build to Netlify as usual; the native app is a separate distribution channel using the same files.
