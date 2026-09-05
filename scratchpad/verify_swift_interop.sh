#!/usr/bin/env bash
# Full both-directions store check (gate rows 1-5, 9, 10).
#   1. regenerate the golden vectors from web/app.html
#   2. Swift opens them, and seals a fresh envelope of its own
#   3. app.html's real localUnlock() opens the Swift-sealed envelope
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="$PWD"
PKG="$REPO/native/ios/JadeStore"
SEALED="$REPO/scratchpad/swift_sealed.json"

echo "==> 1/3  regenerating golden vectors from web/app.html"
node scratchpad/gen_migration_vectors.mjs web/app.html
cp scratchpad/migration_vectors.json "$PKG/Tests/JadeStoreTests/"

echo "==> 2/3  Swift: open the JS envelope, seal a new one"
rm -f "$SEALED"
( cd "$PKG" && JADE_EMIT_INTEROP=1 JADE_INTEROP_OUT="$SEALED" swift test )

echo "==> 3/3  JS: open the Swift-sealed envelope with app.html's localUnlock()"
node scratchpad/verify_swift_interop.mjs web/app.html "$SEALED"

echo "==> all green"
