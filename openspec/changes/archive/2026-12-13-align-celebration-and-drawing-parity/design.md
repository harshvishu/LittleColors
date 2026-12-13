## Approach

Treat `src/components/ConfettiOverlay.tsx` as the reference. Port its seeded particle generator and 60 Hz-adjusted drag/integration to native Canvas/Core Graphics, retaining screen-space sizing and full-screen non-interactive overlays. Native view lifetimes end with the web durations (1.3 seconds for small bursts, 3.3 seconds for final bursts). Repeated bursts reset generation and time.

Keep platform drawing engines native. Compare outline/paint progression, lift/cancel, picker, freehand ink/eraser and completion contracts rather than replacing engines. Make only verified parity fixes. Test generator distribution/count and completion behavior in native tests, then run relevant platform regressions.
