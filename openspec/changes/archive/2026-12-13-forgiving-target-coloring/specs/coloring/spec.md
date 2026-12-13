## MODIFIED Requirements

### Requirement: Assisted and Follow Along coloring

The app SHALL trace the outline before offering colors. Painting SHALL remain clipped inside the current region and avoid upper-layer occluders and concave gaps. Assisted SHALL advance under a held touch using connected-pocket paint plans. Follow Along Coloring SHALL accept movement anywhere on the current outline or visible paint region in either direction without requiring proximity to the animated guide or route order. Learning tracing SHALL retain its existing behavior.

#### Scenario: Freely work within the current target

- **WHEN** a child enters the active outline or region away from the guide, reverses direction, or moves to another visible pocket of that region
- **THEN** touched target segments appear immediately, unrelated targets remain unchanged, and progress reflects unique spatial coverage rather than distance repeatedly rubbed

#### Scenario: Forgiving completion

- **WHEN** unique covered target length reaches 90 percent using the same four-unit sampling and brush tolerance on each platform
- **THEN** the app finishes the remaining target gaps and advances without requiring precise cleanup

#### Scenario: Pause or touch outside the target

- **WHEN** a child holds still, moves beyond the target brush tolerance, lifts, or receives input cancellation
- **THEN** no unearned coverage is added, existing coverage remains, and cancellation stops active feedback

#### Scenario: Choose a region color

- **WHEN** an outline or region completes and the next region has a different recommended color
- **THEN** the app opens the six-swatch picker and indicates the suggested color

#### Scenario: Continue matching recommended colors

- **WHEN** adjacent regions share a recommended color
- **THEN** the app retains the actual chosen color and skips the picker, continuing a held Assisted touch but requiring a fresh Follow Along gesture

#### Scenario: Finish a picture

- **WHEN** the last region completes
- **THEN** the app celebrates once and offers Again, Share and Next, wrapping after the last picture
