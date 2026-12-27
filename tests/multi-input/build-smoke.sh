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
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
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
DATA="$(xcrun simctl get_app_container "$ID" "$BUNDLE" data)"
RESULT="$DATA/Documents/multi-input-smoke.json"
# Reinstallation can preserve a previous run's data container.
rm -f -- "$RESULT"
xcrun simctl launch "$ID" "$BUNDLE"
for i in {1..20}; do
    [[ -f "$RESULT" ]] && break
    sleep 1
done
if [[ ! -f "$RESULT" ]]; then
    echo "Smoke app did not produce a fresh result" >&2
    exit 1
fi
cp "$RESULT" "$OUT/result.json"
python3 "$HERE/validate-result.py" "$OUT/result.json"
