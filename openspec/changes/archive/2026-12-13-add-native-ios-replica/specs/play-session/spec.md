## MODIFIED Requirements

### Requirement: Hold controls

The play screen SHALL require a two-second hold on Home to return to the Parent menu. Android SHALL require a five-second hold on × to close the app and release screen pinning when active. iOS SHALL use a five-second End play hold to stop play/audio and return to the Parent menu, explaining system Guided Access exit when needed; it SHALL NOT force-quit the application.

#### Scenario: Briefly touch a hold control

- **WHEN** the user releases Home or the end/close control before its hold completes
- **THEN** play stays open

## ADDED Requirements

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
