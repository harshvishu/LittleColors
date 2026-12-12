# Little Colors (Web)

Little Colors is an offline-first coloring and early learning web app for young children, ported from the native Android Little Colors application to React, TypeScript, HTML5 Canvas, and Vite.

## Features

- **100 Coloring Pages**: Organized into 10 paginated shelves (`Levels 1–10` through `Levels 91–100`) with picture-specific color palettes and vector illustrations rendered on Canvas 2D.
  - **Assisted**: Touch and hold to trace outlines, choose colors on the full-screen color picker, and hold to fill regions one by one.
  - **Follow Along**: Drag near the animated crayon and finger guide to trace and paint.
  - **Freehand**: Draw and erase freely with 6 picture-specific swatches and an ink-only eraser.
- **Learning (`ABC` & `123`)**: Guided uppercase `A–Z` and `1–10` tracing with spoken intros, 3D card-flip illustration reveals, and interactive tap-to-count objects.
- **Parent Controls & Local Preferences**: Two-second Home hold and five-second Exit hold prevent accidental exits during play. Sound, music, section, mode, and last selected page/lessons persist in `localStorage` with no accounts, ads, or tracking.

## Scripts

- `npm run dev` — Starts the Vite dev server on `0.0.0.0:3000`
- `npm run build` — Produces the production bundle in `dist/`
- `npm run lint` — Runs TypeScript type-checking (`tsc --noEmit`)
- `npm test` — Runs unit tests for vector geometry and preference/counting logic

## Credits & License

- App source and original assets: see `LICENSE.md` and `NOTICE`.
- Vector illustrations adapted from Twemoji (CC BY 4.0) and bundled Piper/LJSpeech audio narration: see `public/credits/`.
