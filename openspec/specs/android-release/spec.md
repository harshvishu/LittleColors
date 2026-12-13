# android-release Specification

## Purpose

Define Android-only release verification, signing continuity and explicit GitHub
publication without changing other distribution channels.

## Requirements

### Requirement: Verified Android release build

The Android release workflow SHALL accept only the canonical default branch and
SHALL pass native unit tests, debug/release assembly and lint before signing.

#### Scenario: Eligible release

- **WHEN** a maintainer dispatches the Android release workflow on the default branch
- **THEN** native verification completes before the release environment is used

#### Scenario: Ineligible source

- **WHEN** the workflow is dispatched on another branch or repository
- **THEN** it fails without accessing signing secrets or creating a release

### Requirement: Signing continuity and matching artifacts

The workflow SHALL sign with the existing Android distribution key, verify its
certificate and package metadata, and provide a matching source archive and
SHA-256 checksums. It SHALL NOT expose an unsigned APK as an installable release.

#### Scenario: Valid signed build

- **WHEN** signing and certificate verification succeed
- **THEN** the signed APK, matching source archive and checksums are staged together

#### Scenario: Wrong signing identity

- **WHEN** the signed APK certificate differs from the established identity
- **THEN** the workflow fails before creating the GitHub release

### Requirement: Explicit Android publication

The workflow SHALL create a version-tagged draft GitHub release linked to the
verified commit with version-specific notes. Publication SHALL follow asset and
upgrade verification, without modifying web deployment, F-Droid or Google Play.
Existing releases SHALL NOT be overwritten.

#### Scenario: New Android version

- **WHEN** a new version is staged successfully
- **THEN** a draft provides the signed APK, source and checksums for verification

#### Scenario: Duplicate version

- **WHEN** a release already exists for the version tag
- **THEN** staging fails explicitly instead of replacing the published files
