# Release Little Colors

The Android and web apps have separate workflows. The December 12 web migration
replaced the old signed Android publishing workflow; do not use the web release
workflow to publish Android.

## Current automation

- [Android](https://github.com/harshvishu/LittleColors/actions/workflows/android.yml)
  runs native unit tests, debug assembly and lint with JDK 17 / SDK 36.
  A manual run also builds an **unsigned** release APK and AAB.
- [Web release](https://github.com/harshvishu/LittleColors/actions/workflows/release.yml)
  builds the web bundle and optionally deploys GitHub Pages.
- [Android Release](https://github.com/harshvishu/LittleColors/actions/workflows/android-release.yml)
  is manually dispatched on main. It runs native tests, debug/release builds and
  lint, then uses the `release` environment's existing `APP_KEYSTORE_BASE64` and
  `APP_KEYSTORE_PASSWORD` to sign and verify the APK. It creates a **draft**
  GitHub release with the APK, matching source archive and SHA-256 checksums.
- No workflow publishes Android to Google Play or updates F-Droid. The legacy
  F-Droid Pages branch/feed is currently unavailable; this procedure does not
  recreate it or modify web deployment.

## Android version and signing continuity

The current release uses version name **1.15**, code **16**, above the restored
native app's 1.14 / 15. Before distribution, check every distribution channel
for a newer code and increment both values in [app/build.gradle](../app/build.gradle)
if necessary. Keep application ID `family.littlecolors`.

Build locally with JDK 17 and Android SDK 36:

```sh
./gradlew :app:testDebugUnitTest :app:assembleRelease :app:bundleRelease :app:lintRelease
```

Outputs are under `app/build/outputs/apk/release/` and
`app/build/outputs/bundle/release/`. They are not signed for distribution.
Use the existing app signing key, never a new debug or distribution identity, for
an update to the F-Droid/GitHub APK. Retain the existing F-Droid repository key
when updating that feed. Keys and passwords must remain outside source control.

Google Play uses the existing app-signing identity and separate upload key:
see [Play upload instructions](play-store/README.md#build-and-sign-an-upload-bundle).
No signing key, credential or production release is created by restoring Android.

## Stage and publish a GitHub Android release

1. Merge the version bump and `docs/releases/v<version>.md` notes into main.
2. Run `gh workflow run android-release.yml --ref main`, then check both jobs succeed.
3. Download the draft's APK, source and `SHA256SUMS`. Run `sha256sum -c SHA256SUMS`
   (or `shasum -a 256 -c SHA256SUMS` on macOS), `apksigner verify --print-certs`
   and `aapt2 dump badging`. Confirm the version, application ID and certificate
   match the release commit and previous APK. The established certificate SHA-256 is
   `ef00318a21655b29dbf05677493274fbcf803d8d089ca4ef0fd77587f353a5ef`.
4. Verify an upgrade from the previous signed APK, then publish with
   `gh release edit v<version> --draft=false --latest`.

The workflow rejects non-main sources and fails rather than overwriting an existing
release. If a draft already exists, inspect and finish it instead of rerunning signing.
The unsigned AAB remains an Actions artifact; Play uploads require the separate upload key.

[Android v1.15](https://github.com/harshvishu/LittleColors/releases/tag/v1.15)
is published from `99d272b58c025f09b3508c36acae9ea25ec6e1f3`.
The [release run](https://github.com/harshvishu/LittleColors/actions/runs/49099565806)
passed; downloaded checksums, signing identity, package metadata and matching
source were verified. An API 36 emulator upgraded the signed v1.11 APK to v1.15
without uninstalling and successfully launched the new version.

## Before publishing

1. Verify phone/tablet play, rotation, offline use, screen pinning and audible
   playback on release hardware.
2. Verify Gallery persistence, parent-confirmed share/export and return to play.
3. Review [the privacy policy](privacy/index.md), asset notices and
   [December 12 changelog](changelog-2026-12-12.md); refresh store screenshots.
4. Sign and verify the exact release artifacts with the established identities.
   Publish matching source and checksums, and verify updates from an installed
   prior release before making them public.

Only the existing app-signing secrets are used by Android Release.
`FDROID_KEYSTORE_BASE64`, `FDROID_KEYSTORE_PASSWORD` and `PAGES_PUBLISH_TOKEN`
remain unused. Do not change the Pages publishing source as part of an Android release.
