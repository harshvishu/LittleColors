# Coloring

## Purpose

Give toddlers an offline picture catalog with touch-and-hold coloring, guided tracing, and free drawing.
## Requirements
### Requirement: Picture catalog and palettes

The app SHALL provide 100 ordered coloring pictures with six named swatches per picture.

#### Scenario: Select a picture

- **WHEN** a parent chooses a picture in the Coloring section and starts play
- **THEN** the app opens that picture in the selected drawing mode and uses its palette for color selection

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

### Requirement: Freehand coloring

The app SHALL show the outline, six swatches, an ink-only eraser, clear action and a 1.5-second hold-to-finish control.

#### Scenario: Draw and erase

- **WHEN** the child erases drawn ink
- **THEN** the picture outline and original artwork remain intact

#### Scenario: Finish Freehand

- **WHEN** the Finish hold completes
- **THEN** drawing locks and Again, Share and Next become available

### Requirement: Spoken color names on swatch selection

The app SHALL bundle an offline English recording for every swatch name used in the coloring catalog and play it when the child selects a swatch with sound enabled.

#### Scenario: Pick a color in Assisted or Follow Along

- **WHEN** the child taps a swatch in the color picker with sound enabled
- **THEN** the app applies the color and speaks that swatch's name offline

#### Scenario: Pick a color in Freehand

- **WHEN** the child taps a swatch in the Freehand footer with sound enabled
- **THEN** the app selects that swatch and speaks its name offline

#### Scenario: Pick a color with sound off

- **WHEN** the child taps a swatch in any coloring mode with sound disabled
- **THEN** the app applies or selects the color without playing spoken audio

### Requirement: Spoken picture completion

The app SHALL bundle an English recording of every coloring picture's name. Completion in Assisted, Follow Along or Freehand SHALL play the corresponding recording once when sound is enabled. Tapping finished artwork SHALL bounce it and replay its name without resetting the picture.

#### Scenario: Hear the finished picture offline

- **WHEN** the child finishes the final region or completes the Freehand Finish hold with sound enabled and no Internet connection
- **THEN** the app says the picture's name after the completion cue

#### Scenario: Finish with sound off

- **WHEN** the child finishes a picture with sound disabled
- **THEN** the app shows the completed picture without playing a spoken label

#### Scenario: Leave the completed picture

- **WHEN** the child advances, returns to the Parent menu or leaves the app before the recording ends
- **THEN** the app cancels pending and active speech for that picture

#### Scenario: Replay a completed picture

- **WHEN** the child taps completed artwork with sound enabled
- **THEN** the artwork bounces and its bundled name recording replays without restarting drawing

### Requirement: Theme-safe drawing

The app SHALL support light and warm-twilight dark rendering without changing artwork colors or resetting progress.

#### Scenario: Change theme during painting

- **WHEN** the theme changes during an active drawing
- **THEN** the board redraws its paper and guide ink while preserving strokes, chosen colors and progress

### Requirement: Cross-platform completion celebration

Web, Android and iOS SHALL show the same non-interactive, full-screen birthday confetti celebration on completion, using the same eight colors, five particle shapes, deterministic popper positions and shower distribution, motion and fade. A repeated celebration SHALL restart the effect.

#### Scenario: Finish coloring

- **WHEN** a picture is completed on any platform
- **THEN** five staggered poppers and a full-width shower animate above play for approximately 3.3 seconds without preventing input

#### Scenario: Short burst

- **WHEN** a small celebration is requested
- **THEN** two poppers and a lighter shower animate for approximately 1.3 seconds
