# visual-system Specification

## Purpose
TBD - created by archiving change visual-redesign-cross-platform. Update Purpose after archive.
## Requirements
### Requirement: Shared visual foundations across platforms

The web, Android, and iOS applications SHALL use equivalent semantic color, typography, spacing, shape, elevation, and control-role systems for corresponding screens, while retaining each platform's native rendering architecture and conventions. The visual system SHALL preserve source artwork, catalog palette values, stored user preferences, and existing product behavior.

#### Scenario: Compare a corresponding screen

- **WHEN** a family opens the parent studio, drawing toolbar, color selection, learning, or Gallery on any supported platform
- **THEN** the same content hierarchy, action prominence, selection semantics, and visual roles are recognizable while native layout metrics remain appropriate to the device

#### Scenario: Render artwork and pigments

- **WHEN** a picture or palette swatch is displayed in either theme
- **THEN** the original artwork and reference colors remain unchanged and UI surfaces keep readable contrast

### Requirement: Responsive and accessible controls

The application SHALL adapt layout, spacing, and control placement to compact and wide windows, orientation, and system safe areas without clipping essential actions. Frequently used controls SHALL meet the target-size guidance of their platform, expose clear accessible names and state, and never rely on color alone to communicate selection or status.

#### Scenario: Use the parent studio on a compact display

- **WHEN** the parent opens the studio on a phone-sized viewport or in a narrow window
- **THEN** selection, settings, and the primary start action remain reachable without horizontal clipping or overlapping controls

#### Scenario: Browse pictures and lessons on a compact display

- **WHEN** the catalog has more items than fit comfortably in its visible area
- **THEN** the catalog scrolls rather than compressing every item into view, picture names remain centered and legible on up to two lines, and the full ten-picture shelf stays selectable in its original order

#### Scenario: Use a wide display or rotate during play

- **WHEN** the app runs on a tablet, desktop browser, or rotated device
- **THEN** catalog and controls reflow around the available size while the drawing canvas remains the primary play surface

#### Scenario: Navigate controls with accessibility

- **WHEN** a person uses keyboard focus, TalkBack, or VoiceOver, or increases text size
- **THEN** controls have visible focus, meaningful labels/state, legible text, and non-color state cues without clipping

### Requirement: Immediate and motion-accessible feedback

Interactive controls SHALL respond immediately to press and selection, clearly confirm meaningful state changes, and use concise motion only when it clarifies cause or outcome. Motion SHALL NOT block drawing or be the sole way to understand a state; reduced-motion preferences SHALL be respected on each platform.

#### Scenario: Press or select a control

- **WHEN** a child touches/clicks a button, mode, toggle, picture, or swatch
- **THEN** the pressed or selected state is immediately visible and the action retains its established behavior

#### Scenario: Complete or fail an action

- **WHEN** a drawing completes or a save/share action fails
- **THEN** completion or error feedback is clear, concise, and consistent with the action; failure is never shown as success

#### Scenario: Reduce motion

- **WHEN** system reduced-motion is enabled
- **THEN** nonessential movement is removed or reduced while preserving immediate, perceivable state feedback and uninterrupted drawing
