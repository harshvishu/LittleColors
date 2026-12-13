# Play session

## Purpose

Let parents configure and manage a toddler's offline play session, with settings kept on the device.
## Requirements
### Requirement: Optional Android screen pinning

The app SHALL request Android screen pinning when starting play and offer unpinned play after a pinning attempt leaves the app unpinned.

#### Scenario: Select how to start play

- **WHEN** Android confirms pinning or the parent selects Play without pinning
- **THEN** the app opens the selected picture or lesson

### Requirement: Hold controls

The play screen SHALL require a two-second hold on Home to return to the Parent menu. Android SHALL require a five-second hold on × to close the app and release screen pinning when active. iOS SHALL use a five-second End play hold to stop play/audio and return to the Parent menu, explaining system Guided Access exit when needed; it SHALL NOT force-quit the application.

#### Scenario: Briefly touch a hold control

- **WHEN** the user releases Home or the end/close control before its hold completes
- **THEN** play stays open

### Requirement: Local settings and offline play

The app SHALL keep existing preferences and selections locally, preserving legacy mode fallback and independent last lessons. Live editable drawings SHALL remain in memory; flattened keepsakes SHALL persist privately on device. Play SHALL work offline without accounts, ads, analytics, tracking or Internet permission.

#### Scenario: Relaunch offline

- **WHEN** the app relaunches offline
- **THEN** settings, selections and saved keepsakes remain available from the Parent menu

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

### Requirement: Manual iOS Guided Access and protected export

The iOS application SHALL provide offline Guided Access instructions and observe actual system protection status. It SHALL NOT claim automatic activation/deactivation. External export SHALL be blocked while Guided Access is active and SHALL require a fresh explicit continuation after a parent exits through system controls.

#### Scenario: Request export while protected

- **WHEN** export is requested while Guided Access is active
- **THEN** input/audio pause, the app explains manual exit, and no external exporter opens

#### Scenario: Return after manual system exit

- **WHEN** Guided Access becomes inactive
- **THEN** the app requires an explicit Continue action and rechecks status before opening system export

#### Scenario: Cancel or return from export

- **WHEN** export is cancelled or the parent returns
- **THEN** the saved original and live drawing remain intact and resume offers Guided Access guidance or explicit unrestricted play
