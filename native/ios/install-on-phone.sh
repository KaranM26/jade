#!/bin/zsh
# Build "Jade Native" and install it on your iPhone — no Xcode window needed.
#
#   ./native/ios/install-on-phone.sh
#
# Needs: the iPhone plugged in (or on the same Wi-Fi after one wired run), unlocked,
# Developer Mode on (Settings → Privacy & Security → Developer Mode).
# It installs BESIDE the Capacitor build (bundle id app.finly.mobile.preview).
set -euo pipefail

TEAM="${JADE_TEAM:-6Q27455MMV}"            # the team in ios/App's project; override with JADE_TEAM=…
BUNDLE="app.finly.mobile.preview"
HERE="${0:A:h}"
# Outside ~/Documents on purpose: files there carry Finder metadata that codesign rejects.
DD="${TMPDIR:-/tmp}/jade-device-build"

echo "→ Looking for your iPhone…"
find_phone() {
  local json="$(mktemp)"
  xcrun devicectl list devices --json-output "$json" >/dev/null 2>&1 || true
  python3 - "$json" <<'PY'
import json, sys
try: devs = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception: devs = []
phones = [d for d in devs
          if d.get("hardwareProperties", {}).get("deviceType") == "iPhone"
          and d.get("hardwareProperties", {}).get("reality") != "simulated"]
live = [d for d in phones if d.get("connectionProperties", {}).get("tunnelState") != "disconnected"]
if live: print(live[0]["hardwareProperties"]["udid"])
elif phones: print("DISCONNECTED " + phones[0]["hardwareProperties"]["udid"])
PY
  rm -f "$json"
}
UDID="$(find_phone)"
# A paired, plugged-in phone still lists as "disconnected" until something asks it for
# anything: the connection opens on demand. Ask once, then look again.
if [[ "$UDID" == DISCONNECTED* ]]; then
  xcrun devicectl device info details --device "${UDID#DISCONNECTED }" >/dev/null 2>&1 || true
  UDID="$(find_phone)"
fi
if [[ "$UDID" == DISCONNECTED* ]]; then
  echo "✗ Your iPhone is known but not connected. Plug it in, unlock it, and run this again."
  exit 1
elif [[ -z "$UDID" ]]; then
  echo "✗ No iPhone found. Plug it in with a cable, unlock it, tap 'Trust' if asked, and run this again."
  exit 1
fi
echo "  found $UDID"

echo "→ Building (first run takes a minute or two)…"
xcodebuild -project "$HERE/JadeDevice/Jade.xcodeproj" -scheme Jade -configuration Debug \
  -destination "id=$UDID" -derivedDataPath "$DD" -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM" build -quiet

echo "→ Installing…"
xcrun devicectl device install app --device "$UDID" "$DD/Build/Products/Debug-iphoneos/Jade.app" >/dev/null

echo "→ Opening Jade Native…"
if ! xcrun devicectl device process launch --device "$UDID" "$BUNDLE" >/dev/null 2>&1; then
  echo "  Installed, but iOS would not open it yet. On the phone:"
  echo "  Settings → General → VPN & Device Management → your Apple ID → Trust. Then tap the app."
  exit 0
fi
echo "✓ Done. It's on your phone as 'Jade Native'."
