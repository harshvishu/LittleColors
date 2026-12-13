# Little Colors

[![Android build](https://github.com/harshvishu/LittleColors/actions/workflows/android.yml/badge.svg?branch=main)](https://github.com/harshvishu/LittleColors/actions/workflows/android.yml)
[![iOS build](https://github.com/harshvishu/LittleColors/actions/workflows/ios.yml/badge.svg?branch=main)](https://github.com/harshvishu/LittleColors/actions/workflows/ios.yml)
[![Web build](https://github.com/harshvishu/LittleColors/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/harshvishu/LittleColors/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/harshvishu/LittleColors?label=release)](https://github.com/harshvishu/LittleColors/releases/latest)

Little Colors is an offline coloring and early learning app for young children.
The native Android app (Kotlin Views/Canvas), native iPhone/iPad app
(SwiftUI/UIKit/Core Graphics), and React/TypeScript web app live side by side.
Both native apps target the December 12, 2026 web redesign with local storage.

## Features

- **100 Coloring Pages**: Organized into 10 paginated shelves (`Levels 1–10` through `Levels 91–100`) with picture-specific color palettes and vector illustrations rendered on Canvas.
  - **Assisted**: Touch and hold to trace outlines, choose colors on the full-screen color picker, and hold to fill regions one by one.
  - **Follow Along**: Draw anywhere on the current dotted outline or scribble inside the highlighted color region, in either direction. Paint stays within that target; small missed gaps finish automatically. Letter and number lessons retain guided tracing.
  - **Freehand**: Draw and erase freely with 6 picture-specific swatches and an ink-only eraser.
- **Learning (`ABC` & `123`)**: Guided uppercase `A–Z` and `1–10` tracing with spoken intros, 3D card-flip illustration reveals, and interactive tap-to-count objects.
- **Parent Controls & Local Preferences**: Two-second Home holds protect play; Android retains its five-second close/unpin hold, while iOS uses five-second End play and manual Guided Access. Settings and last selections persist in Android `SharedPreferences`, iOS UserDefaults, or web `localStorage`, with no accounts, ads, or tracking.
- **Studio and keepsakes**: Light/dark themes, explicit Freehand Finish, inside-path
  coloring with same-color continuation, five music tracks with independent Sound/Music settings,
  and a private persistent Gallery with snapshots, auto-save, PNG export and sharing.
  Android uses local preferences rather than browser storage, retains the five-second
  close/unpin hold, and requires parent-confirmed unpin before opening export apps.

## Native Android

Use JDK 17 and Android SDK 36. Set `ANDROID_HOME` to your installed SDK:

```sh
./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug
./gradlew :app:connectedDebugAndroidTest
```

The second command requires a running Android device/emulator. Confirm Android's
screen-pinning prompt when the interactive hold/export tests request it; some
Android versions do not expose that system prompt to accessibility automation.
The debug APK is
under `app/build/outputs/apk/debug/`. Native code remains in
`app/src/main/java/family/littlecolors/`; the app has no Internet permission.
Editable progress is in memory; Gallery PNGs and metadata are private local files.
The geometry test checks all 323 regions against the pinned web reference.
Only when deliberately updating that reference, set its pinned web commit in
the generator and run
`npx tsx scripts/update-android-paint-reference.ts` and review the generated changes.
See [the December 12 changelog](docs/changelog-2026-12-12.md) and
[release/signing instructions](docs/play-store/README.md).

## Native iOS

The iPhone/iPad app targets iOS/iPadOS 17+. Open
[`ios/LittleColors.xcworkspace`](ios/LittleColors.xcworkspace) and select the
`LittleColors` scheme. See the [native iOS guide](ios/README.md) for resource
synchronization, simulator/unit/UI checks and unsigned device builds.
Guided Access is managed manually by a parent; five-second End play returns to
the menu without quitting. Audio respects Silent Mode and mixes other apps.
Signing and App Store distribution require separate setup.

## Scripts

- `npm run dev` — Starts the Vite dev server on `0.0.0.0:3000`
- `npm run build` — Produces the production bundle in `dist/`
- `npm run lint` — Runs TypeScript type-checking (`tsc --noEmit`)
- `npm test` — Runs unit tests for vector geometry and preference/counting logic

## Credits & License

- App source and original assets: see `LICENSE.md` and `NOTICE`.
- Vector illustrations adapted from Twemoji (CC BY 4.0) and bundled Piper/LJSpeech audio narration: see `public/credits/`.
- The four additional lullabies were created by the maintainer using AI agents;
  see the native music credits and `NOTICE`.
