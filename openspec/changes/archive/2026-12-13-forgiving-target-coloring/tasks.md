## 1. Target coverage

- [x] 1.1 Add equivalent sampled, weighted spatial coverage on web, Android, and iOS with focused tests.
- [x] 1.2 Integrate target-local input, partial rendering, guide placement, and hints while preserving other modes and lessons.

## 2. Verification

- [x] 2.1 Verify arbitrary entry, reversal, stationary/outside input, duplicate coverage, disconnected pockets, transitions, cancel/reset, and snapshots.
- [x] 2.2 Run web and native regression checks and exercise child-style input on devices/simulators.
- [x] 2.3 Validate, sync, and archive the completed change.

## Verification results

- Web: typecheck, 18 tests, production build, and browser checks for far-entry reverse tracing, local pixel changes, and broad-scribble completion passed.
- Android: unit tests, Debug build, lint, and four targeted emulator tests passed, including reverse entry and pixel-level paint clipping.
- iOS: 62 feature tests and all six iPhone UI tests passed; all six iPad UI scenarios passed across the full run and focused rerun. Broad-scribble completion passed on phone and tablet. Unsigned device Release and the 265-resource sync check passed.
- The first iPad run exposed persisted shelf assumptions in the drawing UI tests; their setup now navigates to the first shelf. An existing learning-count UI test failed once, then passed unchanged in isolation and the final full iPhone UI run.
- GitNexus and OpenSpec skill integrations were unavailable. Verification used direct source inspection, platform runners, and the installed OpenSpec CLI; no graph verification is claimed.
