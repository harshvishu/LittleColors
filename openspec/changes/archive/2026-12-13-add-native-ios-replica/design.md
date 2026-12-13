## Context

The approved session plan targets current web behavior and native Android parity.
The source anchor is b42e988a9bc2bf4c14fdd3fb86858aed84ace44d.
XcodeBuildMCP scaffolding supplies a minimal app shell, workspace, local Swift
package and UI test target. Keep that generated separation instead of rewriting
the project format. All feature code belongs in LittleColorsFeature.

## Goals / Non-Goals

**Goals:** Native iPhone/iPad iOS 17+, complete offline functionality, matching
sampled geometry, persistent private keepsakes and explicit failures.

**Non-Goals:** WebView, shared-engine rewrite, iCloud, editable stroke persistence,
Photos import, MDM, programmatic quit, signing, TestFlight or App Store submission.

## Decisions

- SwiftUI owns discrete UI state. A UIKit/Core Graphics surface owns touch and
  display-link rendering; sessions survive theme and layout reconstruction.
- Sample geometry explicitly, matching the web's even-odd occlusion/pocket plan.
  Reuse the unchanged 323-region golden reference with 0.5-unit tolerance.
- Generate committed iOS resource copies from existing data/audio/credits.
  Preserve nested audio paths and verify copies without rewriting shared inputs.
- Capture immutable RGBA raster data before navigation. Render/encode framed PNGs
  off the main actor. Serialize immutable PNG generations and SQLite metadata;
  failed replacement preserves the previous committed image.
- Use an ambient audio session: respect Silent Mode and mix other audio. Sound
  and Music remain independent; all players/timers cancel on interruption.
- Ordinary apps cannot control Guided Access automatically. Observe actual
  status, provide offline instructions, block external export while protected
  and require a fresh Continue action after manual system exit.
- Three agents own Drawing, Gallery and Audio independently. The integrator owns
  shared models, resources, project files, UI/lifecycle and final verification.

## Risks / Trade-offs

- Numeric differences → differential tests for all regions and input transitions.
- Capture/navigation races → immutable snapshots and per-drawing save identities.
- Interrupted storage → immutable generations, SQL transactions and failure tests.
- Hardware-only policies → disclose real-device Guided Access/audio/mute gaps.
- Minimum OS → deployment 17 is not a claim of tested iOS 17 runtime coverage.

## Migration Plan

Add a separate iOS application with its own local preferences and Gallery.
Do not migrate or change Android/browser stores. Existing native IDs and signing
are unchanged. Distribution of iOS requires separate authorization and signing.

## Verification-driven adjustments

- The original 62 color-name and 10 counting WAVs contained zero audio frames.
  Restored only those empty canonical Android/web clips locally with the existing
  pinned Piper/LJSpeech voice and updated attribution; all filenames, catalog
  order, existing nonempty recordings and platform logic remain unchanged.
  A standard-library check rejects empty bundled recordings.
- SwiftUI ImageRenderer does not rasterize the UIKit-backed vector views.
  Learning keepsakes use the native artwork painter, with per-object pixel
  assertions, instead of relying on a successful but incomplete view capture.
- Learning auto-save commits when the reveal becomes visible, before a second
  flip-half delay can be canceled by inactivity. A failing-before/fixed-after
  coordinator regression covers this interruption boundary.
- Synthetic audio notifications use a private notification center so concurrent
  media tests cannot interrupt unrelated play coordinators. Integration tests
  await the owned intro task instead of assuming a shared main-actor executor
  will finish all queued work within an arbitrary wall-clock polling timeout.
