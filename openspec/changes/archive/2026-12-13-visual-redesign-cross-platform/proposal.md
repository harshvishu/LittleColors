## Why

The web, Android, and iOS apps share the same child-facing drawing product but express their controls, spacing, color, and motion with separate ad hoc metrics. A whole-app visual redesign should make the experience feel intentionally crafted on every platform without altering the coloring, learning, saved work, or parent-protection behavior families rely on.

## What Changes

- Establish a semantic visual system for color, typography, spacing, corner shapes, elevations, and control roles.
- Apply it to parent selection/settings, play and drawing chrome, color selection, learning/reveal, completion, Gallery, and transient feedback on all three platforms.
- Improve responsive layouts, child-friendly hit targets, state clarity, reduced-motion behavior, and immediate interaction feedback.
- Preserve native Android Views/Canvas and iOS SwiftUI/UIKit/Core Graphics; retain original artwork and all existing product behavior and persistence.

## Capabilities

### New Capabilities

- `visual-system`: Cross-platform visual foundations, responsive layouts, and accessible interaction feedback.

## Impact

Web UI and theme CSS under `src/`; Android theme and view layouts under `app/src/main/java/family/littlecolors/`; iOS SwiftUI theme and screens under `ios/LittleColorsPackage/Sources/LittleColorsFeature/`; affected visual specifications and platform UI tests. No catalog, drawing-engine, persistence-schema, audio, or asset-format changes.
