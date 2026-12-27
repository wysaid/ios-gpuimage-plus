#!/usr/bin/env bash
# Compile the standalone synthetic-image fixture against a source-built
# simulator cge.framework, no camera/Photos permissions. Set SMOKE_SIM_UDID
# only to a disposable, already booted simulator to run the fixture.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FRAMEWORK="$(cd "${1:?usage: build-smoke.sh /path/to/cge.framework [output-dir]}" && pwd)"
OUT="${2:-$(mktemp -d "${TMPDIR:-/tmp}/cge-multi-input.XXXXXX")}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
APP="$OUT/MultiInputSmoke.app"
mkdir -p "$APP"
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator clang++ -target arm64-apple-ios15.0-simulator -isysroot "$SDK" -std=c++11 -fobjc-arc \
    -F "$(dirname "$FRAMEWORK")" "$HERE/MultiInputSmoke.mm" -framework cge -framework UIKit \
    -framework Foundation -framework CoreGraphics -framework GLKit -framework OpenGLES \
    -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework QuartzCore \
    -framework CoreAudio -framework AudioToolbox -framework MobileCoreServices -o "$APP/MultiInputSmoke"
cat > "$APP/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MultiInputSmoke</string>
<key>CFBundleIdentifier</key><string>org.wysaid.cge.multi-input-smoke</string>
<key>CFBundleName</key><string>MultiInputSmoke</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSRequiresIPhoneOS</key><true/>
<key>MinimumOSVersion</key><string>15.0</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
xcrun vtool -show-build "$APP/MultiInputSmoke"
echo "Simulator smoke executable built: $APP"
if [[ -z "${SMOKE_SIM_UDID:-}" ]]; then
    echo "Runtime not run (set SMOKE_SIM_UDID to a disposable booted simulator)."
    exit 0
fi
ID="$SMOKE_SIM_UDID"
BUNDLE=org.wysaid.cge.multi-input-smoke
xcrun simctl install "$ID" "$APP"
trap 'xcrun simctl terminate "$ID" "$BUNDLE" >/dev/null 2>&1 || true; xcrun simctl uninstall "$ID" "$BUNDLE" >/dev/null 2>&1 || true' EXIT
xcrun simctl launch "$ID" "$BUNDLE"
DATA="$(xcrun simctl get_app_container "$ID" "$BUNDLE" data)"
for i in {1..20}; do
    [[ -f "$DATA/Documents/multi-input-smoke.json" ]] && break
    sleep 1
done
cp "$DATA/Documents/multi-input-smoke.json" "$OUT/result.json"
python3 - "$OUT/result.json" <<'PY'
import json,sys
r=json.load(open(sys.argv[1]))
for key in ('context','created','initial','updated','invalid','preserved','feedback',
            'passthrough','transfer','borrowed','invalidated',
            'orientation','orientationSwap','orientationBorrowed'):
    assert r.get(key) is True,(key,r)
assert isinstance(r.get('glVersion'),str) and r['glVersion'].startswith('OpenGL ES 2.'),r
print("Multi-input pixel and ownership smoke passed on the default shared GLES2 context:", r)
PY
