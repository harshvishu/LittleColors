## ADDED Requirements

### Requirement: Cross-platform completion celebration

Web, Android and iOS SHALL show the same non-interactive, full-screen birthday confetti celebration on completion, using the same eight colors, five particle shapes, deterministic popper positions and shower distribution, motion and fade. A repeated celebration SHALL restart the effect.

#### Scenario: Finish coloring

- **WHEN** a picture is completed on any platform
- **THEN** five staggered poppers and a full-width shower animate above play for approximately 3.3 seconds without preventing input

#### Scenario: Short burst

- **WHEN** a small celebration is requested
- **THEN** two poppers and a lighter shower animate for approximately 1.3 seconds
