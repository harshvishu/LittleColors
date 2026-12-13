# ios-platform Specification

## Purpose
TBD - created by archiving change add-native-ios-replica. Update Purpose after archive.
## Requirements
### Requirement: Native iOS product parity

The iOS application SHALL support iPhone and iPad on iOS/iPadOS 17 or later using SwiftUI and UIKit/Core Graphics, without a WebView. It SHALL implement the existing coloring, learning and keepsake-gallery capabilities with 100 ordered pictures, 323 paint regions and all ABC/123 lessons.

#### Scenario: Play offline on iPhone or iPad

- **WHEN** a family launches the installed application without a network
- **THEN** the complete catalog, drawing modes, learning, speech, music and Gallery are available

#### Scenario: Resize an active session

- **WHEN** the display rotates, resizes or changes theme
- **THEN** active input cancels safely while drawing, completion, reveal and count state remain intact

### Requirement: iOS lifecycle and local privacy

The iOS application SHALL keep preferences locally and flattened keepsakes in private storage excluded from backup. It SHALL NOT add tracking, accounts, automatic uploads or cloud synchronization. Inactivity SHALL cancel holds, active input and all pending/active audio without accruing drawing time.

#### Scenario: Resume after interruption

- **WHEN** the application becomes active after an interruption
- **THEN** drawing does not jump forward and stale speech or outgoing music does not resume

#### Scenario: Replace a keepsake unsuccessfully

- **WHEN** image encoding, disk writing or metadata commit fails
- **THEN** an explicit error is reported and the previous committed keepsake remains intact

### Requirement: iOS ambient audio policy

The iOS application SHALL respect Silent Mode and mix with other applications' audio while preserving independent Sound and Music settings and the five-track playback policy.

#### Scenario: Disable only sound

- **WHEN** Sound is off and Music is on during eligible active play
- **THEN** music remains enabled while cues, pencil and narration are silent, subject to system Silent Mode

### Requirement: Reproducible offline resources

The application SHALL bundle unchanged artwork, ordered catalog, learning data, audio and attribution. Audio subdirectories SHALL remain distinct and every referenced recording SHALL resolve in the built bundle.

#### Scenario: Verify resource copies

- **WHEN** the resource drift check runs
- **THEN** missing or changed generated resources fail verification without modifying canonical web or Android inputs

#### Scenario: Verify actual bundled audio

- **WHEN** bundled-media regression checks run
- **THEN** every WAV decodes to positive frames with finite nonzero PCM energy rather than merely resolving to a file
