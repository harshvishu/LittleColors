import React, { useEffect, useRef } from 'react';
import { INK_HEX, Point } from '../utils/pathMath';

interface FingerGuideOverlayProps {
  visible: boolean;
  continuous: boolean;
  held: boolean;
  stepSignal: number;
  locate: (t: number, stageRect: DOMRect) => Point | null;
}

const HAND_PATH_D =
  'M -4 14 L -4 1 C -4 -4 3 -5 4 0 L 6 12 Q 9 7 13 12 Q 17 9 20 15 Q 27 13 27 20 L 26 32 Q 24 43 13 42 Q 7 42 2 36 L -10 23 C -15 17 -10 13 -6 17 L -3 20 Z';

/**
 * Visual-only pointer-events-none overlay replicating FingerGuide.kt.
 * Uses a lightweight positioned SVG and sleeps with setTimeout when idle.
 */
export const FingerGuideOverlay: React.FC<FingerGuideOverlayProps> = ({
  visible,
  continuous,
  held,
  stepSignal,
  locate,
}) => {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const svgRef = useRef<SVGSVGElement | null>(null);
  const ringRef = useRef<SVGCircleElement | null>(null);

  const propsRef = useRef({ visible, continuous, held, locate });
  propsRef.current = { visible, continuous, held, locate };

  const timingRef = useRef({
    starts: performance.now() + 300,
    requested: true,
    prevHeld: false,
  });

  const scheduleRef = useRef<(() => void) | null>(null);

  useEffect(() => {
    timingRef.current.requested = true;
    if (!held) {
      timingRef.current.starts = performance.now() + 300;
    }
    scheduleRef.current?.();
  }, [stepSignal, visible, continuous, held]);

  useEffect(() => {
    const t = timingRef.current;
    if (held && !t.prevHeld) {
      t.requested = false;
    } else if (!held && t.prevHeld) {
      t.starts = performance.now() + (t.requested ? 300 : 18000);
    }
    t.prevHeld = held;
    scheduleRef.current?.();
  }, [held]);

  useEffect(() => {
    let rafId: number | null = null;
    let timerId: number | null = null;
    let disposed = false;

    const clearPending = () => {
      if (rafId !== null) {
        window.cancelAnimationFrame(rafId);
        rafId = null;
      }
      if (timerId !== null) {
        window.clearTimeout(timerId);
        timerId = null;
      }
    };

    const hideSvg = () => {
      const svg = svgRef.current;
      if (svg) svg.style.opacity = '0';
    };

    let lastDraw = 0;

    const tick = (nowTs: number) => {
      rafId = null;
      timerId = null;
      if (disposed) return;

      const { visible: vis, continuous: cont, held: isHeld, locate: loc } = propsRef.current;
      const container = containerRef.current;
      const svg = svgRef.current;
      const ring = ringRef.current;
      if (!container || !svg || !ring) return;

      if (!vis || (isHeld && !cont)) {
        hideSvg();
        return;
      }

      const now = performance.now();
      const elapsed = now - timingRef.current.starts;
      if (!cont && elapsed < 0) {
        hideSvg();
        timerId = window.setTimeout(() => tick(performance.now()), Math.max(16, -elapsed));
        return;
      }
      if (!cont && elapsed >= 3600) {
        timingRef.current.starts = now + 18000;
        hideSvg();
        timerId = window.setTimeout(() => tick(performance.now()), 18000);
        return;
      }

      if (nowTs - lastDraw >= 32) {
        lastDraw = nowTs;
        const t = cont
          ? 0.5 + 0.5 * Math.sin(((now % 1400) * 2 * Math.PI) / 1400)
          : (elapsed % 1200) / 1200;

        const rect = container.getBoundingClientRect();
        const pt = loc(t, rect);
        if (!pt) {
          hideSvg();
          timerId = window.setTimeout(() => tick(performance.now()), 80);
          return;
        }

        svg.style.opacity = '1';
        svg.style.transform = `translate(${pt.x.toFixed(1)}px, ${pt.y.toFixed(1)}px)`;
        const ringScale = (8 + 5 * t) / 8;
        ring.style.transform = `scale(${ringScale.toFixed(3)})`;
      }

      rafId = window.requestAnimationFrame(tick);
    };

    scheduleRef.current = () => {
      clearPending();
      if (!disposed) {
        rafId = window.requestAnimationFrame(tick);
      }
    };

    scheduleRef.current();

    return () => {
      disposed = true;
      scheduleRef.current = null;
      clearPending();
    };
  }, []);

  return (
    <div
      ref={containerRef}
      aria-hidden="true"
      className="pointer-events-none absolute inset-0 overflow-hidden z-30"
    >
      <svg
        ref={svgRef}
        width="64"
        height="72"
        viewBox="-22 -18 56 64"
        className="absolute top-0 left-0 overflow-visible"
        style={{
          marginLeft: '-25px',
          marginTop: '-20px',
          opacity: 0,
        }}
      >
        <circle
          ref={ringRef}
          cx="0"
          cy="0"
          r="8"
          fill="none"
          stroke="var(--lc-ring)"
          strokeWidth="2"
          style={{ transformOrigin: '0px 0px' }}
        />
        <path
          d={HAND_PATH_D}
          fill="#ffd4ad"
          stroke={INK_HEX}
          strokeWidth="3.5"
          strokeLinejoin="round"
          strokeLinecap="round"
        />
      </svg>
    </div>
  );
};
