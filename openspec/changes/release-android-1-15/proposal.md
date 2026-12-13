## Why

The native Android restoration is merged on main but has no current signed
publishing workflow. Publish the requested next version without involving web
deployment or changing the established Android signing identity.

## What Changes

- Bump Android from 1.14 / 15 to 1.15 / 16.
- Add a manual Android-only workflow that verifies, signs and stages a GitHub release.
- Include matching source, checksums and version-specific notes.
- Leave Google Play, the unavailable legacy F-Droid feed and web deployment untouched.

## Capabilities

### New Capabilities

- `android-release`: gated signed Android release staging and verification.

### Modified Capabilities

None. App behavior and storage formats are unchanged.

## Impact

Android build metadata, GitHub Actions, the existing release environment and
release documentation. No new app dependencies, permissions or signing keys.
