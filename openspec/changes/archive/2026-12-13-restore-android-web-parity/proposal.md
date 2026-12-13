## Why

The December 12 web migration removed the native Android project. Restore it alongside the web app and give Android the same coloring mechanics, redesigned studio, learning interactions, keepsakes and audio as web commit ac1b444, without sacrificing native offline play or parent controls.

## What Changes

- Restore the Kotlin Views/Canvas application and independent Android verification.
- Port occlusion-aware pocketed painting, adjacent-color continuation and the revised artwork.
- Port the studio UI, dark theme, hold feedback, Freehand completion and explicit learning replay/restart.
- Add local persistent PNG keepsakes, Gallery management and user-initiated scoped export.
- Port independent sound/music controls and five-track fading music.
- Preserve legacy preferences, catalog order, application ID and pinning. External sharing while pinned requires explicit parent-confirmed unpin.

## Capabilities

### New Capabilities

- `keepsake-gallery`: Local snapshots, auto-save, browse/filter/delete and scoped PNG export.

### Modified Capabilities

- `coloring`: Inside-path painting, continuation, theme and Freehand finish.
- `learning`: Replay on reveal taps and explicit Trace again.
- `play-session`: Redesigned studio, theme, audio independence, hold feedback and confirmed unpin for export.

## Impact

Restores app/Gradle paths without replacing the web implementation. Adds native local image/database storage, native tests and Android CI. Updates privacy and distribution documentation. No network permission, account, analytics, publishing or signing-key changes.
