## Design direction

Use the approved “Little Colors Color Foundry” direction: a colorful, premium-feeling creative tool with a quiet, highly legible frame around original child artwork. A bold studio blue and deep ink anchor a restrained palette; marigold and coral are accents, and picture-specific colors remain faithful to the artwork. Treat the proposal colors as tokens to validate against the complete catalog and light/dark mode before finalizing.

Light palette: Chalk `#F6F5EF`, Canvas `#FFFEFA`, Deep ink `#18243A`, Studio blue `#3457E8`, Marigold `#FFC857`, Coral `#F27464`. The dark palette uses Night ink `#121B2B`, Panel `#1D2A3D`, Board `#263348`, and light Studio blue `#8DA2FF` with Night ink text on primary controls. White on light Studio blue measures 5.72:1; Night ink on dark Studio blue measures 7.18:1. Do not darken, tint, or recolor artwork or its reference palette.

## Shared design language

- 4-unit spacing scale: 4, 8, 12, 16, 24, 32; compact insets 16, wider insets 24; use 8–12 for related controls and 16–24 for section separation.
- Corner roles: 16 for standard controls, 24 for surfaces and canvas. Keep paint-selection shapes distinct from action controls.
- Button roles: primary, secondary, selected/toggle, icon-only, destructive. Within a role/context maintain consistent size and geometry; aim for 48 CSS px/dp/pt targets where practical and honor platform minimums. Use semantics, labels, and outlines in addition to color to expose state.
- Preserve rounded system-native typography on native platforms and the existing rounded web voice if legibility and font availability check out. Define equivalent hierarchy rather than forcing identical fonts.
- Keep the drawing canvas the visual and spatial hero; use chrome only to clarify current picture/lesson, available action, and how to continue/exit.
- Motion is brief, immediate, interruptible, and tied to user action. No motion blocks drawing; reduced-motion settings remove nonessential movement while preserving state feedback. Avoid looping decoration, overshoot, frequent haptics, sound, or new dependencies.

## Responsive compositions

- Compact parent studio: one scrollable column with selection, picture/lesson grid, and mode/settings; keep Start play docked above the safe area while content scrolls.
- Wide parent studio: catalog plus stable selected-picture inspector/controls; adapt column count from available content width, not device names alone.
- Play: retain the largest available region for the drawing canvas; maintain readable toolbar and mode-specific footer in portrait, landscape, tablet, and safe areas.
- Gallery, picker, and system-protection states keep native web-modal/Android-dialog/iOS-sheet patterns while sharing typography, color, surfaces, roles, and feedback.

## Platform implementation

- Web: semantic CSS custom properties and reusable control-state classes in `src/index.css`; adapt existing React view components.
- Android: semantic values and shared button/layout helpers in `StudioTheme.kt` and `PlayActivity.kt`; keep custom Views and Canvas.
- iOS: semantic `StudioTheme`, `StudioMetrics`, and shared `StudioButtonStyle`; update existing SwiftUI screens, preserving UIKit hold surfaces and system presentation.
- No shared webview or cross-platform UI framework. Cross-platform consistency means matching hierarchy, semantic roles, relative metrics, and interaction intent, with native metrics and conventions retained.

## Verification

Review screenshots at web phone/tablet/desktop sizes and native phone/tablet portrait/landscape, in light/dark modes. Verify contrast, hit bounds, focus/selection semantics, readable long text/increased text size, reduced motion, and that drawing input remains unobstructed. Run existing web lint/tests/build, Android unit/build/lint and selected device checks, and iOS simulator feature/UI checks. Do not alter drawing-engine behavior, asset provenance, saved settings, Gallery storage/export, or protection flows.
