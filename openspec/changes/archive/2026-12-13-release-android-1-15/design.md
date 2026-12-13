## Context

Main contains the restored Android app at version 1.14 / 15. The existing Android
workflow verifies builds but does not sign or publish. The release environment
retains the established APK key. The former F-Droid Pages branch/feed is absent.

## Decisions

- Use 1.15 / 16, above the restored baseline and published GitHub v1.11 / 12.
  Play Console version history is not available and this change does not upload to Play.
- Keep Android publishing separate from web release and existing Android CI.
- Require the canonical repository/default branch and use the release environment
  only in the signing job after native unit tests, debug/release builds and lint.
- Reuse the v1.11 action pins, key alias and certificate fingerprint. Decode secrets
  only into private temporary files, then delete them.
- Attach only the signed APK, matching Git source archive and checksums. Keep the
  unsigned AAB in Actions build artifacts.
- Create a draft; publish only after checking downloaded artifacts, version metadata,
  signing continuity and an upgrade from the previous APK. Existing release tags
  are never overwritten.

## Scope and risks

No Kotlin, touch, UI, preferences, asset formats or permissions change. Prior native
parity device evidence covers those unchanged flows. Release verification adds
an emulator install/upgrade smoke check where feasible. Physical audio quality
and Play store review remain separate channel checks. No legacy feed or Pages
configuration is recreated as a side effect.

## Verification results

- Preparation PR #10 passed Android, web and secret-scanning checks and merged
  as `99d272b58c025f09b3508c36acae9ea25ec6e1f3`.
- Android Release run `49099565806` passed native verification and hosted signing.
- Downloaded APK/source checksums passed; the decompressed source archive matched
  `git archive` of the release commit byte-for-byte.
- APK metadata is `family.littlecolors`, 1.15 / 16, minSdk 28 and targetSdk 36.
  Alignment and signature verification passed with the same certificate as v1.11.
- On an isolated read-only API 36 emulator, installed and launched signed v1.11,
  then upgraded to v1.15 without uninstalling and successfully cold-launched it.
  First-install time was retained and the package version advanced from 12 to 16.
- Published GitHub v1.15 with exactly the signed APK, source archive and checksums.
  Removed the unnecessary `.idsig` asset; future signing disables the incremental
  installation sidecar while retaining the verified APK signing scheme.
