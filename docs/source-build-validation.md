# Source-build validation

Run from the repository root on macOS with an Xcode installation that supports
iOS Simulator arm64:

```sh
bash scripts/check-ios-simulator-build.sh
```

The script builds the source framework and the source-based static demo into a
new temporary directory, rather than relying on the checked-in historical
framework. It checks architecture and the linked demo's simulator platform.
Set BUILD_ROOT to an empty dedicated absolute directory to retain products
in a known location. CI runs the same command on macos-latest.

Local reproduction: Apple Silicon Mac mini, Xcode 27.1 (27A9275).
The unchanged project has historical deployment targets (framework 6.0,
demo 8.0). Xcode 27.1 rejects those defaults, so this *test* overrides the
deployment target to 15.0. This is not a change to production deployment targets
or CocoaPods metadata, and is not proof that iOS 15 runs. No simulator UI,
device camera, photo-library authorization, runtime pixel accuracy, SwiftPM,
or XCFramework/distribution compatibility is claimed by this build.
