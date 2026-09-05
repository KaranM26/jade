# Native store: the encrypted-storage spec (was: migration gate)

**Rewritten 2026-08-12 after two facts landed.** Karan has **no users but himself**, and his own
data is recreatable. The webview app has never shipped, so **there are no existing installs for a
native release to migrate from — now or ever.** The dangerous version of this task (one-shot
re-key of every user's device store, no fallback) does not exist.

What survives is more useful than what was cut: **Swift has to implement this crypto anyway,
because it is Jade's storage layer, not a migration step.** The fixture below is its spec.

---

## Why migration is now nearly free

`.finlybackup` is **the localStorage envelope written to disk verbatim** — `exportBackup()`
(`web/app.html:2786`) writes `localStorage["finly_store_<uid>"]` straight out, and
`restoreBackupFlow()` (`:2779`) validates `{salt,iv,ct}` and writes it straight back. No
transformation either way.

So the whole migration is: **export from the webview build (iOS share sheet → Files), open that
file in the native app.** It reuses the storage layer Swift needs regardless, needs no access to
`Library/WebKit/WebsiteData/`, and is a user-facing feature that already exists rather than
bespoke container archaeology.

**Row 7 is therefore withdrawn.** Reading the live WKWebView container was the one genuinely
unknown, undocumented-format, no-fallback piece of the plan, and the reason to attempt it — a
population of users who could not be asked to tap Export — turns out not to exist.

---

## The contract, as measured (not as documented)

Regenerate any time `web/app.html`'s crypto changes:

```
node scratchpad/gen_migration_vectors.mjs web/app.html   # → scratchpad/migration_vectors.json
```

The script **extracts the real functions out of `web/app.html`** (`deriveKey`,
`localEncryptSave`, `localUnlock`, `ab2b64`/`b642u8`, `genSecret`, `emptyDB`) and drives them —
deliberately not a reimplementation, because a reimplementation that agrees with itself proves
nothing.

| Property | Value | Established by |
|---|---|---|
| Store location | `localStorage["finly_store_<uid>"]` | `localStoreKey()` |
| Envelope | `{v:1, salt:b64, iv:b64, ct:b64}` | measured |
| Backup file | the same envelope, verbatim | `exportBackup()` / `restoreBackupFlow()` |
| KDF | PBKDF2-SHA256, **150,000** iterations, 16-byte salt → AES-GCM-256 | `deriveKey()` |
| Cipher | AES-GCM, **12-byte IV**, 16-byte tag **appended to ciphertext** | `ct.length == utf8(plaintext) + 16` |
| Plaintext | `utf8(JSON.stringify(LOCAL.db))`, 13 tables | measured |
| Secret | base64 of 32 random bytes | `genSecret()` |
| Secret at rest (biometric) | Keychain via `@capgo/capacitor-native-biometric`, `server:"finly.local"`, `username:<uid>`, `password:<secret>` | `storeSecret()` |
| Secret at rest (no biometric) | `localStorage["finly_k_<uid>"]` | `storeSecret()` fallback |
| Which is in use | `localStorage["finly_bio_<uid>"] === "1"` | `bioEnabled()` |

### ⚠️ The encoding trap
`ab2b64`/`b642u8` are **latin1 byte↔base64**, but the plaintext is **UTF-8 encoded before
encryption**. Swift that base64-decodes and then reads the result as anything other than raw
bytes → UTF-8 will corrupt every non-ASCII merchant name. The fixture deliberately contains
`Café Größenwahn`, `☕️ Kaffee → to go` (surrogate pair), an embedded backslash, quote and
newline, so this fails loudly instead of silently.

---

## Gate — now the native storage layer, not a migration

Run the whole thing, both directions, in one command:

```
bash scratchpad/verify_swift_interop.sh
```

| # | Must be true | Proof | Status |
|---|---|---|---|
| 1 | JS round-trip is byte-identical | `gen_migration_vectors.mjs` | ✅ 12/12 |
| 2 | Wrong secret fails closed (no partial decrypt) | same, + Swift | ✅ |
| 3 | Non-ASCII, emoji, quotes, newlines survive | same, both directions | ✅ |
| 4 | **Swift decrypts the fixture** to `plaintext_sha256` | `swift test` vs `migration_vectors.json` | ✅ 10/10 |
| 5 | **Swift seals a store `localUnlock()` can open** | `verify_swift_interop.mjs` | ✅ 6/6 |
| 6 | A flipped ciphertext bit is rejected by the GCM tag | Swift test | ✅ |
| 7 | ~~Read `localStorage` from the live WKWebView container~~ | **withdrawn** — use `.finlybackup` | ➖ |
| 8 | ~~Swift imports a real `.finlybackup` exported from the device build~~ | **withdrawn 2026-08-15** — Karan is re-onboarding from scratch and accepts losing the current store, so there is nothing to import. Structure already parsed ✅ and a wrong secret already fails closed ✅ | ➖ |
| 9 | All 13 `emptyDB()` tables survive the round-trip | both scripts assert the set | ✅ |
| 10 | Malformed/foreign files rejected with a typed error, not a crash | Swift test | ✅ |
| 11 | Swift reads the Keychain item the plugin wrote (`finly.local` / uid) | device test, biometrics on | ⬜ |

Row 5 matters more than it looks: it proves the native app can write a store the **webview build
can still open**, which keeps both builds usable side by side through Phase 2 instead of forcing
a cutover. Proving Swift can read its own output would have been circular, so the check runs the
envelope back through `app.html`'s real `localUnlock()`.

**Row 9 caught a real error in this document.** It was written claiming 14 tables; `emptyDB()`
has **13**. The assertion failed, the count was wrong everywhere it appeared, and it is now
corrected — which is the entire point of asserting counts rather than describing them.

### What exists now
| Path | What it is |
|---|---|
| `native/ios/JadeStore/` | Swift package: the envelope, PBKDF2, AES-GCM open/seal, key names |
| `scratchpad/gen_migration_vectors.mjs` | generates the fixture from `web/app.html` |
| `scratchpad/migration_vectors.json` | the fixture (also copied into the test bundle) |
| `scratchpad/verify_swift_interop.mjs` | opens a Swift-sealed store with app.html's `localUnlock()` |
| `scratchpad/verify_swift_interop.sh` | runs all three steps end to end |

The package is deliberately **standalone, not in an app target** — the SwiftUI-vs-UIKit and
minimum-iOS decisions are still open and neither affects this layer. It also means the tests run
on the Mac with no simulator, no device, and no Apple Developer account.

---

## Resolved 2026-08-12 — the legacy-store worry does not apply

A real backup was produced from the device: `jade-backup-2026-08-12.finlybackup`, 206,881 bytes,
a valid `v:1` envelope with a 16-byte salt, 12-byte IV and 155,105-byte ciphertext (≈155 KB of
JSON). Byte entropy 7.999 bits/byte — indistinguishable from random, so nothing is leaking
through the encryption.

**The filename is the evidence that matters.** `exportBackup()` (`:2790`) writes
`jade-backup-<date>`; the stuck-screen escape hatch (`:2756`) writes `jade-locked-<date>`. This
file is the former, so it came from Settings → Backup & export — which is only reachable after
`localGate()` unlocked the store. Therefore, on Karan's device:

- the Keychain device secret **survived** (de-risks row 11),
- the store is **not** a pre-2026-07 passphrase build (it would have hit `lockScreen('stuck')`),
- and the `migrateToSecret()` removal noted earlier is **not a problem in practice**.

Swift's half: the envelope parses, and a wrong secret fails closed on the real file
(`verify_real_backup.sh`, 2/2). The remaining decrypt is **Karan's to run**, because the device
secret is the key to his financial data and does not belong in a repo, a transcript, or a file:

```
read -rs JADE_BACKUP_SECRET && export JADE_BACKUP_SECRET
bash scratchpad/verify_real_backup.sh ~/Downloads/jade-backup-2026-08-12.finlybackup
unset JADE_BACKUP_SECRET
```

It prints table and row counts only — never a merchant, an amount or a name.

## Still open

Nothing blocking. Row 11 (Swift reading the Keychain item directly) still needs a device build,
but it is now known that the item exists and is intact.
