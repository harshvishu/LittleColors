# Little Colors changelog - December 12, 2026

## Scope and evidence

This is a source-derived changelog, not a reconstruction from commit titles alone.
Dates use the commits' recorded timezone, UTC+05:30. Both author and committer dates
place the following two commits on December 12. The worktree was clean at analysis start.

| Commit | Time | Subject |
| --- | --- | --- |
| `60d0be2c7d763236551c4a3b3688e22a08b199a4` | 17:42:06 | feat: initialize React web application for Little Colors |
| `ac1b44448b60dace2671119a53afc462e3935252` | 17:44:35 | chore: update build configuration and dependencies |

Comparison: native baseline `3fc6bf9a157a3e30a11cf81aa6792a35fb4853a6`
to end-of-day web target `ac1b44448b60dace2671119a53afc462e3935252`.
These are the two matching commits reachable from the locally available refs.
This analysis did not fetch additional remote branches or execute either app.

## 60d0be2 - Web application and product redesign

### Platform and distribution

- Replaced the native Android tree with a React 19, TypeScript, Vite 6 and
  Tailwind 4 web application; added Canvas rendering, package scripts and tests.
- Deleted the Android app module, Kotlin sources, manifest, Gradle settings and
  wrapper. At that target revision, Android was absent rather than merely behind.
- Replaced Android CI/release automation with web checks, web bundle artifacts
  and optional GitHub Pages deployment.
- Relocated bundled audio and attribution files into web public assets.
- Replaced Android screen pinning with browser session behavior. Android-specific
  session protection must be recovered rather than copied from the web.

### Automatic coloring and guidance

- Replaced the original coarse, outermost-span zigzag and rectangular progressive
  fill with inside-path, distance-based crayon stroke plans.
- Computes even-odd scanline intervals, subtracts regions rendered above the
  current region, and groups connected spans into independently traversed pockets.
- Checks row connections before drawing turns, avoiding visible strokes across
  concave gaps or upper-layer artwork. Paint remains clipped to the active path.
- Uses the same paint plan for drawing, crayon location, Follow Along and the
  animated finger guide. Follow Along lookahead stops at pocket boundaries.
- Assisted outline speed is now 0.16 board units/ms; fill speed is 0.26, compared
  with the native baseline's shared 0.15 units/ms.
- Automatically skips the picker between adjacent regions whose recommended
  colors match, retaining the child's actual selected color. Assisted can continue
  under the same held touch; Follow Along releases the active touch at this boundary.
- Retains outline-first progression, Assisted, Follow Along, free drawing,
  picture-specific swatches, and ink-only erasing.

### Artwork and catalog

- Retains the same 100 named pictures and six swatches per picture.
- Changes region paths/colors and/or marks in **39 pictures**. The target has
  **323 coloring regions**. No page names were added or removed; palettes were
  unchanged in the JSON comparison.
- Changed pictures: Pear, Carrot, Peas, Cherries, Pineapple, Strawberry, Orange
  Slice, Radish, Mushroom, Ice Cream, Cupcake, Pizza Slice, Lemonade, Teapot,
  Fish, Whale, Jellyfish, Turtle, Snail, Butterfly, Ladybird, Bee, Caterpillar,
  Cat, Owl, Duck, Frog, Elephant, Tulip, Daisy, Cactus, Leaf, Mountain, Island,
  Thunderstorm, Volcano, Planet, Submarine, Guitar.
- Learning lesson and illustration JSON are byte-identical to the native
  baseline. The 250 existing WAV assets are also byte-identical after relocation.
  Learning pictures that reuse catalog artwork inherit its revised appearance.

### UI and interaction redesign

- Introduces a rounded storybook studio with tactile pressed states, bordered
  paper cards, selected previews, stable catalog/control-deck layout and
  responsive phone/tablet arrangements.
- Adds a persistent warm-twilight dark theme throughout menu, drawing, picker,
  lesson reveal and gallery. Theme changes do not reset drawing progress.
- Adds a full-screen six-card picker with color names, suggested-color star,
  "Try me!" treatment and touch guidance.
- Adds picture title/progress toolbar, camera action and in-play theme hold.
- Adds visible hold progress/countdown and an explanatory overlay. Home uses a
  two-second hold; in-play theme switching uses 1.2 seconds.
- Adds explicit Again/restart actions and completed-artwork tap-to-speak/bounce.
- Adds a moving Freehand crayon/eraser cursor, clear action and 1.5-second
  hold-to-finish. Finished Freehand artwork stops accepting drawing and exposes
  Again, Share and Next.

### Learning

- Retains ABC A-Z, numbers 1-10, Assisted/Follow Along, symbol introduction,
  dotted tracing, closed-loop entry handling, flip reveals and tap-to-count.
- Changes reveal taps: an ABC illustration or caption now replays speech and
  bounces instead of restarting tracing. Number objects still count; background
  and caption taps now replay reveal narration instead of restarting.
- Moves restart onto an explicit Trace again action; adds reveal sharing.
- Preserves independent last-lesson selections and returns to the Parent menu
  after finishing the last lesson.
- Tap-to-count and spoken swatch names already existed before December 12;
  they were ported and adjusted, not newly invented by this migration.

### Keepsakes and persistence

- Adds a private, persistent Keepsake Gallery with manual toolbar snapshots,
  completion/reveal auto-save and optional Freehand stroke auto-save.
- Auto-save defaults to on. Freehand stroke saves debounce for 900 ms and update
  one item per drawing session; navigation flushes pending Freehand work.
- Produces themed, framed **1080 x 960 PNGs** with title, mode, branding and timestamp.
- Adds newest-first browsing, All/Coloring/Freehand/Learning filters, detail view,
  delete confirmation, sharing and PNG download.
- Stores gallery images/metadata in IndexedDB and new settings in localStorage.
  Live editable strokes/trace state remain session-local.

### Audio

- Adds four lullabies to the existing one: Starlight, Cradle, Kalimba and Meadow.
- Randomly chooses a different track for a new drawing/trace, with fades.
- Makes Sound and Music independent. The native baseline incorrectly tied music
  playback to the sound toggle.
- Suspends music for learning reveals/counting and resumes a fresh track on the
  next trace/drawing.
- Sets music to 0.5, ducked music to 0.34, cues/narration to 0.25 and pencil to 0.18.
- Keeps bundled picture, color and counting speech and stops effects/input when
  the page becomes hidden.

### Verification introduced

- Adds Node tests for vector parsing, fill geometry, all 100 pages, same-color
  continuation, preference compatibility, counting, music rules and gallery helpers.
- Adds web typechecking and production builds to automation.

## ac1b444 - Build/dependency follow-up

- Changes web CI/release dependency installation to use `npm ci` when a lockfile
  exists and `npm install --no-audit --no-fund` otherwise.
- Removes the `setup-node` npm-cache option in those workflows.
- Adds 1,250 lines to the package lockfile and ignores Node/web build outputs.
- Does not change app source or add further user-visible functionality.

## Important parity qualifications

- The README still mentions a five-second web Exit hold, but the inspected web
  toolbar implements Home/theme holds and the menu has Exit play. Native Android
  must retain its actual five-second close/unpin control.
- Existing baseline OpenSpec requirements still describe tap-to-restart reveals
  and memory-only drawings. They require explicit deltas for replay behavior and
  persisted snapshot images.
- Some web storage/audio failures are silently swallowed. Android will match the
  product features, not copy silent persistence failures or success-shaped UI.
- Existing credits name Twemoji and the legacy audio sources. Those commits did
  not establish provenance for the four new lullabies. During the Android parity
  work, the maintainer confirmed they were created using AI agents; corresponding
  native and web notices now record that confirmation.

## Native parity follow-up

The Android project is restored beside the web app, not in place of it. The
native port includes the revised artwork/planner, studio and dark theme, Freehand
Finish, learning replay, private Gallery/PNG export and five-track audio.
Android retains its application ID, legacy preferences, two-second Home hold,
five-second close/unpin hold, and explicit parent confirmation before exporting
from pinned play. Source and signing identities remain unchanged.

Native geometry tests compare all 323 target regions to generated reference
samples from the pinned web planner. Native and web checks remain separate.
See [release instructions](releases.md) for the unsigned build workflow and
the remaining hardware/store checks required before distribution.

### Port verification

- 22 native JVM tests and 17 Android instrumentation tests passed on an API 36 emulator.
  The interactive system pin confirmations were approved during the export/hold tests.
- All 323 native region plans matched pinned web reference travel, pockets and sampled
  positions within 0.5 board units; containment and occlusion tests also passed.
- Debug APK, unsigned release APK/AAB and debug/release lint passed using JDK 17 / SDK 36.
- Web typechecking, all 16 web tests and production build passed. The incomplete npm
  lockfile was repaired without changing previously resolved package versions.
- Manually checked phone/tablet layouts, rotation, both themes, Assisted completion,
  Freehand finish, learning replay/counting/restart, hold cancellation and close/unpin.
- Verified offline relaunch with Gallery persistence and a real document-picker export;
  the exported PNG was 1080 x 960. Sharing tests opened/cancelled the system chooser
  without sending an image to another service.
- All five bundled music tracks decoded and advanced on the emulator, and narration
  completed. Audible quality on physical hardware remains a pre-distribution check,
  not a claimed result of the headless emulator tests.

## Principal source references

- `src/components/DrawingBoardCanvas.tsx`, `src/utils/pathMath.ts`
- `src/App.tsx`, `src/components/ParentMenu.tsx`, `src/index.css`
- `src/components/ColorPickerOverlay.tsx`, `src/components/HoldButton.tsx`
- `src/components/LessonRevealCard.tsx`, `src/audio/soundEngine.ts`
- `src/canvas/captureKeepsake.ts`, `src/components/GalleryModal.tsx`
- `src/utils/galleryLogic.ts`, `src/utils/galleryStore.ts`, `src/utils/preferences.ts`
- `src/data/pages.json`, `src/data/lessons.json`, `src/data/illustrations.json`
- `.github/workflows/ci.yml`, `.github/workflows/release.yml`, `package.json`
- Corresponding native files retrieved read-only from `3fc6bf9`.
