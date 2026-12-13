# Google Play release

## Main store listing

| Field | Value |
| --- | --- |
| App name | Little Colors |
| App or game | Game |
| Category | Educational |
| Short description | Offline coloring, letter tracing, and counting games for toddlers. |
| Privacy policy | https://harshvishu.github.io/LittleColors/privacy/ |
| Support email | harshvishu.apps@gmail.com |

**Full description**

Little Colors is an offline coloring and early learning game for toddlers and preschoolers.

Choose from 100 pictures and use a palette made for each one. In Assisted mode, touch and hold to trace or fill a picture. In Follow Along, draw on the current outline or scribble inside the highlighted area without chasing a guide. In Freehand, draw and erase at your own pace.

Trace uppercase A–Z and numbers 1–10. Finish a letter to reveal a picture, or finish a number to reveal a group of objects to count. The app reads the words aloud.

Choose a light or twilight studio, finish Freehand artwork, and save themed snapshots to a private on-device Gallery. Parents can share a PNG or save it through Android's document picker.

Parents can turn music and sounds on or off independently and optionally use Android screen pinning. Export from pinned play requires parent-confirmed unpinning. Little Colors works offline and has no ads or accounts.

Upload the [listing icon](icon.png) and the [feature graphic](feature-graphic.png). Refresh [phone](phone/) and [tablet](tablet/) screenshots for the redesigned studio before publishing; the older captures do not represent the restored version's full UI.

## App content

| Play Console section | Answers for this build |
| --- | --- |
| Target audience | Ages 5 & Under |
| Data safety | No automatic collection, tracking, accounts or uploads. Preferences and Gallery PNGs stay on device unless a parent explicitly exports one using another app. Review Play's user-initiated-sharing guidance when completing the declaration. |
| Ads | No ads |
| App access | All features are available without credentials. Select **Start play** and then **Play without pinning** if Android screen pinning is unavailable or declined. |
| Content rating | Complete the IARC questionnaire for the Educational game. The app contains coloring, tracing, counting and parent-controlled PNG export. It has no purchases or in-app online interactions. |

## Next internal test

In the existing Little Colors Play Console app, go to **Testing → Internal testing → Create new release** and upload `app/build/outputs/bundle/release/LittleColors-1.15-play.aab`. Check version 1.15 / code 16 and confirm that the code exceeds every previous upload before saving the draft. Publishing the GitHub APK does not upload a Play bundle.

**English (United States) release notes**

> Redesigned light and twilight studios, smoother inside-path coloring, Freehand Finish, a private Keepsake Gallery with PNG export, replayable learning reveals and five music tracks. All activities still work offline.

## Build and sign an upload bundle

Build with JDK 17 and Android SDK 36. To support updates across Google Play and the Little Colors F-Droid repository, supply the existing app signing key from `~/.android/littlecolors-distribution/app.p12` when setting up Play App Signing. The bundle upload uses the separate upload key below. Keep both keys and their passwords outside the repository.

```sh
./gradlew :app:bundleRelease :app:lintRelease
release_dir=app/build/outputs/bundle/release
signing_dir="$HOME/.android/littlecolors-play"
jarsigner -keystore "$signing_dir/upload.p12" \
  -storepass:file "$signing_dir/upload-password" \
  -signedjar "$release_dir/LittleColors-1.15-play.aab" \
  "$release_dir/app-release.aab" littlecolors-upload
jarsigner -verify "$release_dir/LittleColors-1.15-play.aab"
```
