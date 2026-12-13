# Learning

## Purpose

Help toddlers practice tracing letters and numbers and connect the symbols to words and quantities.
## Requirements
### Requirement: Lesson books and trace modes

The app SHALL offer an ABC book for uppercase A–Z and a 123 book for numbers 1–10. Each SHALL support Assisted and Follow Along tracing using the lesson's stroke paths.

#### Scenario: Start a lesson

- **WHEN** a selected lesson opens
- **THEN** the app introduces the symbol, then shows its dotted trace and accepts input in the selected mode

#### Scenario: Return to a book

- **WHEN** a parent returns to a book after using the other book or relaunching the app
- **THEN** the app restores that book's most recently selected lesson

### Requirement: Lesson reveal and replay

The app SHALL flip a completed trace to an illustration and caption or matching quantity of objects. Illustration, background and caption taps SHALL replay reveal narration and bounce feedback rather than restart tracing. Number objects SHALL retain sequential tap-to-count, repeated-number replay and reset after all objects are counted.

#### Scenario: Practice again or advance

- **WHEN** the child chooses Trace again or Next
- **THEN** Trace again restarts the current trace and Next opens the next lesson or returns to the Parent menu after the last lesson

#### Scenario: Hear the lesson offline

- **WHEN** sound is enabled and a lesson opens, reveals or replay is requested
- **THEN** the app plays bundled narration for the visible side

#### Scenario: Replay without restarting

- **WHEN** a reveal caption or ABC illustration is tapped
- **THEN** the reveal stays visible and replays its narration with bounce feedback

### Requirement: Interactive tap-to-count on number reveals

When a 123 number lesson reveals its objects, tapping an object SHALL count it aloud offline when sound is enabled and animate a visual bounce. Counts SHALL follow tap order, repeat a previously counted object's number until all objects are counted, and start a new counting cycle on the next object tap after completion. Background and caption taps SHALL replay the reveal without restarting tracing or clearing count assignments.

#### Scenario: Count objects by tapping

- **WHEN** the child taps uncounted objects on a 123 reveal with sound enabled
- **THEN** the app counts each tapped object aloud in sequence from 1 up to the lesson's number and animates that object

#### Scenario: Tap-to-count with sound off

- **WHEN** the child taps objects on a 123 reveal with sound disabled
- **THEN** the app animates the tapped object without playing counting speech

#### Scenario: Replay a number reveal

- **WHEN** the child taps the caption or background outside the objects
- **THEN** the reveal stays visible, replays its narration and retains its count assignments
