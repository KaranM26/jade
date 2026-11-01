#!/bin/zsh
# Android store interop, both directions, each with the other build's REAL code:
#   iOS (Swift BackupTests) seals -> Android opens
#   Android seals an edited store -> the web's own openEnvelope opens; Swift's Backup/DeviceStore opens
# Run from the repo root. Exits non-zero on any failure.
set -euo pipefail
ROOT="${0:A:h:h}"; cd "$ROOT"
OUT="$HOME/Library/Caches/jade-android/interop"; mkdir -p "$OUT"
SCRATCH="$HOME/Library/Caches/jade-android/swift-build"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"

echo "→ Swift seals"
TMP="${TMPDIR:-/tmp}"; rm -f "$TMP/jade_portable_interop.finlybackup"
(cd native/ios/JadeApp && swift test --scratch-path "$SCRATCH" --filter 'BackupTests/roundTrip' 2>&1 | tail -2)
cp "$TMP/jade_portable_interop.finlybackup" "$OUT/ios.finlybackup"

echo "→ Kotlin opens the Swift file and seals its own"
rm -f "$OUT/android.finlybackup"
(cd native/android && JADE_INTEROP_IN="$OUT/ios.finlybackup" JADE_INTEROP_OUT="$OUT/android.finlybackup" ./gradlew :core:test --tests 'jade.core.BackupTest' --console=plain | grep -E 'BUILD|FAILED')
[[ -s "$OUT/android.finlybackup" ]] || { echo "✘ Kotlin wrote no file"; exit 1; }

echo "→ the web opens the Kotlin file"
cp "$OUT/android.finlybackup" "$TMP/jade_portable_interop.finlybackup"
node scratchpad/verify_portable_export.mjs

echo "→ Swift opens the Kotlin file"
(cd native/ios/JadeApp && JADE_ANDROID_BACKUP="$OUT/android.finlybackup" swift test --scratch-path "$SCRATCH" --filter 'AndroidInteropTests' 2>&1 | tail -2)
echo "✔ interop passed"
