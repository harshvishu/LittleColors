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

The play screen SHALL require a two-second hold on Home to return to the Parent menu and a five-second hold on × to close the app. Closing the app SHALL release screen pinning when active.

#### Scenario: Briefly touch a hold control

- **WHEN** the user releases Home or × before its hold completes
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
