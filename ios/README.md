# Little Colors for iPhone and iPad

Native SwiftUI/UIKit/Core Graphics replica of the web studio and native Android
app, with iOS/iPadOS 17 as the deployment minimum. No WebView or remote services.
The provisional bundle ID is `family.littlecolors`.

## Build and test

Open [LittleColors.xcworkspace](LittleColors.xcworkspace) and select the shared
`LittleColors` scheme. The workspace links the local
[LittleColorsPackage](LittleColorsPackage), containing the feature and unit tests.
There are no third-party runtime dependencies. Use Xcode with Swift 6.1 or later.

From the repository root, synchronize or verify canonical bundled resources:

```sh
npx tsx scripts/sync-ios-assets.ts
npx tsx scripts/sync-ios-assets.ts --check
python3 scripts/repair-empty-narration.py --check
swift scripts/generate-ios-icon.swift
```

The generator copies the canonical artwork, learning data, ordered catalog,
narration, music and attribution files without converting their contents.
`Bundled/` is intentionally a copied hierarchy, not a flattened processed
resource directory. All audio paths must resolve in the built package bundle.
Do not hand-edit generated files or the shared Android paint-plan fixture.

The port uncovered 62 color-name and 10 counting WAVs with zero PCM frames.
Only those unusable clips were restored locally using the existing
Piper 1.4.2/LJSpeech voice, preserving filenames and synchronizing Android/web
copies. Credits record the replacement of the earlier empty macOS-generated
clips. Existing nonempty recordings were not regenerated.
`scripts/repair-empty-narration.py --model /path/to/en_US-ljspeech-medium.onnx`
can repair empty color/count clips with that pinned model; it requires Piper
installed in the selected Python environment, verifies model/config hashes,
and refuses unrelated audio. The `--check` path needs only Python's standard
library and does not synthesize or modify files.

Use the XcodeBuildMCP CLI (verified with version 2.5.2); substitute a simulator
UDID from `xcrun simctl list devices available`:

```sh
xcodebuildmcp simulator build --workspace-path ios/LittleColors.xcworkspace \
  --scheme LittleColors --simulator-id SIMULATOR_UDID
xcodebuildmcp simulator test --workspace-path ios/LittleColors.xcworkspace \
  --scheme LittleColors --simulator-id SIMULATOR_UDID
xcodebuildmcp device build --workspace-path ios/LittleColors.xcworkspace \
  --scheme LittleColors --configuration Release \
  --extra-args CODE_SIGNING_ALLOWED=NO
```

Tests include the unchanged 323-region web geometry oracle, drawing/cancellation,
audio policy and bundled WAV decoding, Gallery durability/PNG rendering, local
preferences, holds/counting and phone/tablet UI flows. Use the `LittleColors`
test plan for the package and UI tests together.

The [iOS GitHub Actions workflow](../.github/workflows/ios.yml) runs on pushes
and pull requests to `main`, or manually from the Actions tab. It checks copied
resources and narration, runs the shared test plan on dedicated iPhone and iPad
simulators, builds unsigned device Release, and uploads test result bundles even
when tests fail. It uses macOS 15, Xcode 26.1.1 and XcodeBuildMCP 2.5.2 without
signing credentials or publishing. The root README badges track each platform's
`main` workflow and the latest published GitHub release.

## Verified implementation

With Xcode 26.1.1 and iOS/iPadOS 26.1 simulators:

- All 59 tests passed on iPhone 17 Pro and iPad mini (A17 Pro): 55 package
  tests and four actual-app UI flows on each device.
- All 323 paint regions match the unchanged web geometry reference within
  0.5 board units. All 254 bundled WAVs decode to positive frames with finite,
  nonzero PCM energy.
- Assisted trace/picker/paint completion, Freehand/theme/hold controls,
  learning/count/replay, Gallery and play/reveal rotation passed UI checks.
- Actual Save to Files succeeded on both devices; exported PNGs were inspected
  at 1080 x 960. Share presentation/cancellation preserved the original keepsake.
- Simulator Debug and unsigned iOS device Release builds succeeded through
  XcodeBuildMCP. Web lint, 16 tests and production build, plus Android unit tests,
  Debug assembly and lint passed after the shared narration repair.

No iOS 17 runtime or physical device was available. Before distribution, verify
minimum-OS behavior, real Guided Access, Silent Mode, audible mixing and
headphone/interruption handling on hardware. Synthetic audio-session tests and
simulator UI checks do not replace those checks.

## Ownership

Under `LittleColorsPackage/Sources/LittleColorsFeature/`:

- `App/`: session/lifecycle, preferences, save scheduling and parent export gate.
- `Models/`: typed catalogs, colors, board events and immutable raster payloads.
- `Drawing/`: vector parsing, pocket planning, drawing state and UIKit canvas.
- `Gallery/`: private SQLite/PNG storage, thumbnails, filters and system export.
- `Audio/`: ambient audio session, five tracks, speech, cues and pencil loop.
- `Views/`: studio/play, themes, cancelable holds and learning reveal/counting.
- `ContentView.swift`: root composition, sheets and startup/error presentation.

The app shell, icon and privacy manifest live in `LittleColors/`. Build settings
are in `Config/`. Keep the app single-scene: there is one active play session.

## iOS-specific parent controls

- Hold Home for 2 seconds; hold End play for 5 seconds. End play stops playback
  and returns to the Parent menu; it does not force-quit the application.
- Hold the play theme control for 1.2 seconds; Freehand Finish for 1.5 seconds.
  Releasing, dragging out, resizing or backgrounding cancels a hold.
- Guided Access is **manual**. A parent enables/ends it with system controls and
  authenticates there. The app observes actual status and provides offline help;
  it does not request supervised-device privileges. In-app holds are not
  authentication and do not lock the system Home gesture.
- Protected export pauses play and requires manual Guided Access exit followed
  by an explicit Continue. Sharing/Files cancel safely. Returning to a drawing
  requires explicit Resume; the app never claims Guided Access was restored.

## Privacy, sound and distribution

Preferences use app-local UserDefaults. Editable drawing progress is in memory.
Gallery keeps flattened PNGs and SQLite metadata in private Application Support,
excluded from backup, with temporary immutable copies only for requested export.
No accounts, analytics, tracking, networking, Photos import, camera/microphone
permission or background-audio mode is included.

The `.ambient` audio session respects Silent Mode and mixes other apps' audio.
Interruption/headphone-removal suspends play; check audible behavior on hardware.

See the [shared privacy policy](../docs/privacy/index.md), [NOTICE](../NOTICE)
and bundled credits. Before distribution, choose the final App ID, configure
your own team/signing, and review privacy/App Store metadata. No provisioning,
signed archive, TestFlight upload or App Store submission is part of this work.
Simulator checks do not prove physical Guided Access, Silent Switch, actual
headphone routing or minimum-OS runtime behavior.
