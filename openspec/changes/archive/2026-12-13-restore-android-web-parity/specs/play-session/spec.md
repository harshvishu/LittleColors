## MODIFIED Requirements

### Requirement: Local settings and offline play

The app SHALL keep existing preferences and selections locally, preserving legacy mode fallback and independent last lessons. Live editable drawings SHALL remain in memory; flattened keepsakes SHALL persist privately on device. Play SHALL work offline without accounts, ads, analytics, tracking or Internet permission.

#### Scenario: Relaunch offline

- **WHEN** the app relaunches offline
- **THEN** settings, selections and saved keepsakes remain available from the Parent menu

## ADDED Requirements

### Requirement: Studio theme and hold feedback

The app SHALL provide the redesigned studio menu, picker and play controls in light and dark themes. Holds SHALL show progress and an explanatory overlay. Home SHALL require 2 seconds, close/unpin 5 seconds and in-play theme switching 1.2 seconds.

#### Scenario: Cancel a hold

- **WHEN** the finger releases early, moves outside, is cancelled or the app loses focus
- **THEN** no hold action occurs and its feedback is cleared

### Requirement: Independent audio

Sound and Music SHALL be independent. Five bundled music tracks SHALL switch without immediate repeats and use fades; narration SHALL duck music and learning reveals SHALL suspend it until a new trace/drawing.

#### Scenario: Disable sound only

- **WHEN** Sound is off and Music is on during play
- **THEN** music continues without cues, pencil or narration

### Requirement: Parent-confirmed export unpin

External export while pinned SHALL require explicit parent confirmation and successful unpin. Export SHALL NOT silently disable session protection.

#### Scenario: Confirm sharing while pinned

- **WHEN** a parent confirms unpin for a saved keepsake
- **THEN** the app stops input/audio, verifies unpin, opens export and offers the normal pin/resume flow on return

#### Scenario: Decline or fail unpin

- **WHEN** confirmation is declined or unpin fails
- **THEN** external export does not open and the locally saved keepsake remains available
