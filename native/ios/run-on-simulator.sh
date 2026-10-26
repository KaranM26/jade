#!/bin/zsh
# Build "Jade Native" and run it on the iPhone simulator — no Xcode window needed.
#
#   ./native/ios/run-on-simulator.sh          # keeps whatever data the simulator has
#   ./native/ios/run-on-simulator.sh --fresh  # wipes it and starts from the demo budget
#
# A simulator with no data gets a small demo budget (DEBUG builds only), so the
# Overview, the Ask bar and the Log have something to show.
set -euo pipefail

HERE="${0:A:h}"
BUNDLE="app.finly.mobile.preview"
SIM_NAME="${JADE_SIM:-iPhone 17 Pro}"
DD="${TMPDIR:-/tmp}/jade-sim-build"   # outside ~/Documents: codesign rejects Finder metadata there

UDID="$(xcrun simctl list devices available -j | python3 -c "
import json, sys
name = sys.argv[1]
for runtime, devs in json.load(sys.stdin)['devices'].items():
    for d in devs:
        if d['name'] == name: print(d['udid']); sys.exit()
" "$SIM_NAME")"
[[ -z "$UDID" ]] && { echo "✗ No simulator called '$SIM_NAME'. Set JADE_SIM to one from: xcrun simctl list devices"; exit 1; }

echo "→ Starting the $SIM_NAME simulator…"
xcrun simctl boot "$UDID" 2>/dev/null || true
open "$(xcode-select -p)/Applications/Simulator.app" 2>/dev/null || true

echo "→ Building…"
# Signed (ad hoc) on purpose: an unsigned simulator build cannot use the
# Keychain, and the store's key lives there — the app would open on "import".
xcodebuild -project "$HERE/JadeDevice/Jade.xcodeproj" -scheme Jade -configuration Debug \
  -destination "id=$UDID" -derivedDataPath "$DD" build -quiet

if [[ "${1:-}" == "--fresh" ]]; then
  echo "→ Wiping the simulator's Jade data…"
  xcrun simctl uninstall "$UDID" "$BUNDLE" 2>/dev/null || true
fi
xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
xcrun simctl install "$UDID" "$DD/Build/Products/Debug-iphonesimulator/Jade.app"
xcrun simctl launch "$UDID" "$BUNDLE" -JadeSeedDemo -JadeNoLogin YES >/dev/null   # DEBUG: past the login gate
echo "✓ Running on $SIM_NAME."
