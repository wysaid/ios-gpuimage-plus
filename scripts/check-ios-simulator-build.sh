#!/usr/bin/env bash
# Source-built ARM64 simulator baseline; not a runtime/deployment support test.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_ROOT="${BUILD_ROOT:-$(mktemp -d "${TMPDIR:-/tmp}/gpuimage-ios-build.XXXXXX")}"
mkdir -p "$BUILD_ROOT"
BUILD_ROOT="$(cd "$BUILD_ROOT" && pwd)"
echo "Build artifacts: $BUILD_ROOT"
xcodebuild -version
xcrun --sdk iphonesimulator --show-sdk-version
cd "$ROOT"

common=(-configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator'
  IPHONEOS_DEPLOYMENT_TARGET=15.0 ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO)
xcodebuild -project library/cgeFramework.xcodeproj -scheme cge \
  -derivedDataPath "$BUILD_ROOT/framework" "${common[@]}" build
xcodebuild -project demo/cgeDemoStatic.xcodeproj -scheme libCGE \
  -derivedDataPath "$BUILD_ROOT/demo" "${common[@]}" build

framework="$BUILD_ROOT/framework/Build/Products/Debug-iphonesimulator/cge.framework/cge"
app="$BUILD_ROOT/demo/Build/Products/Debug-iphonesimulator/libCGE.app/libCGE"
test "$(xcrun lipo -archs "$framework")" = arm64
test "$(xcrun lipo -archs "$app")" = arm64
xcrun vtool -show-build "$app"
xcrun vtool -show-build "$app" | grep -Eq 'platform[[:space:]]+IOSSIMULATOR'
echo 'Source framework and linked static demo: ARM64 iOS Simulator build passed.'
