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
