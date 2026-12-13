## Approach

Use the existing sampled outlines and occlusion-aware paint plans. Subdivide actual segments into cells no longer than four board units, retaining disconnections. A finger movement covers cells whose midpoints fall within a round-ended brush sweep. Count each cell only once, weighted by its length; re-entering or reversing is valid but repeatedly rubbing one spot cannot finish the rest.

Each outline is a separate ordered target. All visible pockets in the active paint region are eligible together. Render covered cells rather than a route prefix, preserving original outline geometry and clipped paint with upper regions masking occlusion. Finish the target at 90% weighted coverage to avoid demanding tiny missed gaps. Outline tolerance is 20 board units; paint tolerance is the greater of 11 units and 75% of the existing paint brush width. Identical rules apply on every platform and do not depend on frame rate.

Maintain coverage through lift, cancel, rotation, and theme changes, clearing only on restart or target transition. A stationary hold does not earn progress. Region transitions require a fresh gesture even when the chosen color carries forward. Each input sample is evaluated against only one target.

Existing ordered tracing remains for ABC/123 lessons. Assisted continues time-based progress, and Freehand remains unrestricted. No new persisted state or dependencies.

## Verification

Test arbitrary entry, reversal, distant input, stationary input, repeated coverage, disconnected segments, completion threshold, target transitions, reset/cancel, partial snapshots, and unchanged Assisted/learning behavior. Run web tests/typecheck/build, native tests/builds/lint, and child-style input on simulator/emulator.
