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
- Neither workflow signs or publishes Android to Google Play, GitHub Releases
  or the existing F-Droid feed. Signed publishing requires a separately reviewed
  release procedure.

## Android version and signing continuity

The restored app uses version name **1.14**, code **15**, above the restored
native baseline's 1.13 / 14. Before distribution, check every distribution channel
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

## Before publishing

1. Verify phone/tablet play, rotation, offline use, screen pinning and audible
   playback on release hardware.
2. Verify Gallery persistence, parent-confirmed share/export and return to play.
3. Review [the privacy policy](privacy/index.md), asset notices and
   [December 12 changelog](changelog-2026-12-12.md); refresh store screenshots.
4. Sign and verify the exact release artifacts with the established identities.
   Publish matching source and checksums, and verify updates from an installed
   prior release before making them public.

Historical release-environment secrets (`APP_KEYSTORE_BASE64`,
`APP_KEYSTORE_PASSWORD`, `FDROID_KEYSTORE_BASE64`, `FDROID_KEYSTORE_PASSWORD`,
`PAGES_PUBLISH_TOKEN`) are not used by the current Android workflow. Do not copy
them into new workflows or change the Pages publishing source without reviewing
the existing privacy-policy and F-Droid deployment.
