#!/bin/zsh
# Build Jade and run it on the Android emulator, no Android Studio window needed.
set -euo pipefail
cd "${0:A:h}"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
ADB="$ANDROID_HOME/platform-tools/adb"
AVD="${JADE_AVD:-Medium_Phone_API_37.0}"

if ! "$ADB" devices | grep -q 'emulator-.*device$'; then
  echo "→ Starting the $AVD emulator…"
  nohup "$ANDROID_HOME/emulator/emulator" -avd "$AVD" -memory 3072 -cores 4 -gpu host -no-audio -no-boot-anim -no-snapshot-save >/dev/null 2>&1 &
  "$ADB" wait-for-device
  until [[ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; do sleep 2; done
fi
echo "→ Building and installing…"
./gradlew :app:installDebug --console=plain
"$ADB" shell am start -n app.finly.mobile/.MainActivity
