## Why

Little Colors has matching web and native Android experiences but no iOS app.
Families need the same offline studio, coloring and learning on iPhone and iPad.

## What Changes

- Add a native SwiftUI/UIKit/Core Graphics iOS 17+ application.
- Reuse all 100 pictures, 323 paint regions, lessons, speech and five music tracks.
- Port the studio, themes, three drawing modes, learning replay/counting and Gallery.
- Adapt protection to manual Guided Access, with guarded system export and End play.
- Preserve Android/web behavior, resource formats, persisted data and distribution.

## Capabilities

### New Capabilities

- `ios-platform`: Native offline iPhone/iPad parity, lifecycle, resources and privacy.

### Modified Capabilities

- `play-session`: Platform-specific hold and protection behavior, preserving Android.

## Impact

New `ios/` workspace and local feature package, deterministic resource-copy script,
native tests and macOS CI. Update platform documentation and OpenSpec architecture
rules. No new runtime third-party SDKs, networking, signing or publishing.
