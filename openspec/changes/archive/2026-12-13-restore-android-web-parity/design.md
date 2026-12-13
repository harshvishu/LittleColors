## Context

Native baseline 3fc6bf9 uses Kotlin, Views, Canvas and SharedPreferences("play"). Target ac1b444 is the end-of-day December 12 web implementation. The target has 100 pictures, 323 regions and 39 revised pictures. Learning JSON and 250 existing WAVs are unchanged.

## Decisions

- Restore the original native paths beside web, retaining JDK 17/API 28-36 and application ID family.littlecolors.
- Reuse native rendering/session code. Use a distance-based pocket paint planner shared by the crayon, fill and guide.
- Keep existing preference keys and legacy free fallback; add light-default dark mode and on-default auto-save.
- Preserve live board state through theme changes and rotation. Persist flattened keepsakes, not editable strokes.
- Store PNGs privately with SQLite metadata and serialized background I/O. Report failures and never show success before persistence.
- Export through scoped content URIs or ACTION_CREATE_DOCUMENT, without broad storage permissions.
- While pinned, save first and obtain explicit parent confirmation before stopping lock task. Verify unpin before launching export. On return use the normal pin/resume flow.
- Run three disjoint fleet workers for engine, Gallery and audio; lead owns Activity/UI, assets, manifest, build and integration.
- Keep web CI and deployment; add Android verification separately.
- Sync and archive the already-complete tap-to-count/color-audio and picture-completion-audio prerequisite changes before this change, then supersede their older reveal-restart and guided-only speech requirements here. Leave unrelated release/security changes untouched.

## Risks

Curve sampling and concave/occluded regions require all-catalog tests. Delayed callbacks must not save a new page under old metadata. Gallery storage must not consume unbounded RAM. Independent sound/music and learning suspension require lifecycle checks. The maintainer confirmed the four extra tracks were created using AI agents; native/web notices record that provenance.

## Validation

Focused geometry/state/storage tests, native assemble/lint, web typecheck/tests/build, and phone/tablet/offline/pinning/audio checks. Compare geometry against the pinned web reference and review native visuals for both themes. Do not mark unavailable device checks as passed.
