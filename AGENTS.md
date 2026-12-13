# Little Colors repository instructions

## Working here

- Keep changes focused. Inspect the owning code and specs first, reuse existing behavior, and preserve persisted preferences and asset compatibility. For non-trivial work, state assumptions and outline the implementation and checks.
- Use OpenSpec for app changes. Review `openspec/specs/` and `openspec list`. Use `$openspec-explore` when the behavior is still unclear and `$openspec-propose` to draft the proposal, spec deltas, design, and tasks. Keep each change under `openspec/changes/<change-id>/`.
- Use `$openspec-apply-change` to implement and verify the tasks. Validate the change with `openspec validate <change-id> --type change --strict`. When the change is ready to close, use `$openspec-archive-change` to merge the deltas into the baseline specs and archive the change. Run `openspec validate --specs --strict` after syncing.
- Keep `openspec/config.yaml`, current specs, changes, and archives in Git. The editor integrations are generated locally. Regenerate the selected core integrations with `openspec init --tools codex,antigravity,github-copilot --profile core`.
- Build or refresh the local graph with `gitnexus analyze --skip-agents-md` and check it with `gitnexus status`. Use GitNexus to trace callers and assess impact when useful, then verify against the source. `.gitnexus/` is local. The flag preserves the project-maintained instructions in this file.

## Architecture

Little Colors has native Android, native iOS, and React/TypeScript web applications side by side. Android retains package/application ID `family.littlecolors`, Kotlin, JDK 17, minSdk 28 and compile/target SDK 36, with Views and Canvas. iOS lives in `ios/`, uses SwiftUI/UIKit/Core Graphics on iOS/iPadOS 17+, and links a local Swift package through `LittleColors.xcworkspace`. Web lives in `src/` and `public/`; use `npm run lint`, `npm test` and `npm run build` for web regression checks.

| Area | Where to work |
| --- | --- |
| App entry and session | `PlayActivity.kt` owns the Parent menu, section and mode selection, play layouts, color picker, screen pinning, hold controls, settings, and lifecycle. The manifest declares the activity and configuration changes it handles. |
| Drawing and guidance | `DrawingBoard.kt` handles touch, guide paths, tracing, region filling, freehand strokes, and erasing. Coloring and learning use separate instances of this View. `FingerGuide.kt` shows the gesture or points to a control, and `Confetti.kt` provides completion feedback. |
| Coloring catalog | `ColoringPages.kt` defines the ordered picture list. `Pictures.kt` defines the model. `VectorArtwork.kt` reads paths, reference colors, six named swatches per page, and marks from `app/src/main/resources/artwork/pages.json`. It also renders the illustrations. |
| Learning catalog | `LearningBook.kt` reads `app/src/main/assets/learning/lessons.json` and `illustrations.json`, reuses coloring illustrations by name, and provides ordered trace paths and narration filenames. `LessonIllustration.kt` draws the reveal and repeats the illustration for counting. |
| Audio | `PlaySounds.kt` handles sound effects and the pencil loop. `LessonNarration.kt` plays bundled intro and reveal WAV files. `PlayActivity.kt` controls the lullaby and lowers its volume during narration. |

Kotlin source lives in `app/src/main/java/family/littlecolors/`. Coloring JSON is loaded as a classpath resource and learning JSON and narration are loaded through Android assets. Vector data uses a 320 × 300 board coordinate space and absolute `M`, `L`, `Q`, `C`, and `Z` commands.

iOS feature code lives in `ios/LittleColorsPackage/Sources/LittleColorsFeature/`.
`App/PlaySession.swift` coordinates the separate coloring/tracing engines,
learning, lifecycle, save scheduling and parent export gate. `Drawing/`,
`Gallery/` and `Audio/` own their corresponding native services. Refresh copied
`Bundled/` resources with `npx tsx scripts/sync-ios-assets.ts`; verify with
`--check`. Keep the copied folder hierarchy and catalog order intact.

## Decisions to preserve

- **Coloring** has 100 ordered pages with picture-specific palettes. Assisted advances while held; Follow Along accepts unique spatial coverage anywhere on the active outline or visible paint region, with forgiving target-clipped input and automatic completion at 90%. Both trace first and use occlusion-aware paint geometry. Learning retains ordered guided tracing. Matching adjacent recommended colors retain the actual selected color and skip the picker. Freehand offers ink-only erasing and hold-to-finish.
- **Learning** covers uppercase A–Z and numbers 1–10. Reveal taps replay speech/bounce or count objects; explicit Trace again restarts. Each book remembers its last lesson independently.
- **Parent controls** use Android screen pinning with an option to play unpinned. A two-second Home hold returns to the Parent menu. Android's five-second × closes/unpins; iOS's five-second End play returns to the menu without quitting. iOS Guided Access is manual and must be ended in system UI before explicitly continuing external export. Holds are not authentication. Keep these actions and sound/music settings accessible on phone and tablet layouts.
- **Privacy and persistence** are local. No accounts, ads, analytics, tracking or Internet permission. `SharedPreferences("play")` retains all legacy keys plus theme and Gallery auto-save. Editable progress lives in memory; flattened keepsakes persist in private files/SQLite excluded from backup. External export requires parent-confirmed unpin when pinned. Saved selections are indexes: preserve order and the legacy `free` fallback.
- **Assets and distribution** use original artwork and attributed Twemoji adaptations (CC BY 4.0), with bundled Piper/LJSpeech narration. Update the relevant `CREDITS.txt` and `NOTICE` when provenance changes. App source and original assets use PolyForm Noncommercial 1.0.0. Keep the application ID and distribution signing continuity for F-Droid and Google Play updates. See [Play Store release and signing instructions](docs/play-store/README.md).

## Verification

- Use JDK 17 and Android SDK 36. Run `./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug` for app changes, plus `:app:connectedDebugAndroidTest` on a selected emulator/device.
- For iOS, use XcodeBuildMCP CLI simulator build/test with workspace `ios/LittleColors.xcworkspace`, scheme `LittleColors`, and an explicitly selected simulator. Run the tests on phone and tablet, check `sync-ios-assets.ts --check`, and compile unsigned device Release. See `ios/README.md`. Physical Guided Access, Silent Mode and audible routing require hardware checks; simulator success is not minimum-OS runtime coverage.
- Try the affected flow on a device or emulator. For drawing changes check the affected modes, lift and cancel behavior, and completion. For UI changes cover phone and tablet layouts and rotation where applicable. For session changes cover pinned and unpinned play, hold controls, and audio across pause and resume.
