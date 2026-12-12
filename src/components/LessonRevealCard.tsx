import React, { useEffect, useRef } from 'react';
import { drawPictureIllustration } from '../canvas/drawArtwork';
import { LearningLesson } from '../data/catalog';
import { createCountState, LearningBookId, tapCountSlot } from '../utils/preferences';

interface LessonRevealCardProps {
  lesson: LearningLesson;
  darkMode?: boolean;
  onItemCounted?: (count: number) => void;
  onSpeakReveal: () => void;
}

interface SlotRect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export const LessonRevealCard: React.FC<LessonRevealCardProps> = ({
  lesson,
  darkMode = false,
  onItemCounted,
  onSpeakReveal,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const countStateRef = useRef(createCountState(lesson.count));
  const bounceAtRef = useRef<number[]>(new Array(lesson.count).fill(0));
  const slotsRef = useRef<SlotRect[]>([]);
  const downSlotRef = useRef(-1);
  const rafRef = useRef<number | null>(null);

  const isNumbers = lesson.book === LearningBookId.NUMBERS;

  const render = () => {
    rafRef.current = null;
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const width = canvas.clientWidth || 320;
    const height = canvas.clientHeight || 260;
    const tw = Math.round(width * dpr);
    const th = Math.round(height * dpr);
    if (canvas.width !== tw || canvas.height !== th) {
      canvas.width = tw;
      canvas.height = th;
    }

    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, width, height);

    const perRow = Math.min(lesson.count, width >= height ? 5 : 3);
    const rows = Math.ceil(lesson.count / perRow);
    const edge = Math.min(width / (perRow + 0.25), height / (rows + 0.2));
    const scale = edge / 320;
    const now = performance.now();
    let animating = false;

    const nextSlots: SlotRect[] = [];
    for (let index = 0; index < lesson.count; index++) {
      const row = Math.floor(index / perRow);
      const columns = Math.min(perRow, lesson.count - row * perRow);
      const x = (width - columns * edge) / 2 + (index % perRow) * edge;
      const y = (height - rows * edge) / 2 + row * edge + (edge - 300 * scale) / 2;
      const w = 320 * scale;
      const h = 300 * scale;
      nextSlots.push({ x, y, w, h });

      const started = bounceAtRef.current[index] ?? 0;
      const elapsed = now - started;
      let pop = 1;
      if (started > 0 && elapsed < 320) {
        animating = true;
        pop = 1 + 0.16 * Math.sin((Math.PI * elapsed) / 320);
      }

      const cx = x + w / 2;
      const cy = y + h / 2;
      ctx.save();
      ctx.translate(cx, cy);
      ctx.scale(pop, pop);
      ctx.translate(-cx, -cy);
      ctx.translate(x, y);
      ctx.scale(scale, scale);
      drawPictureIllustration(ctx, lesson.illustration, lesson.illustration.previewColors, darkMode);
      ctx.restore();
    }

    slotsRef.current = nextSlots;
    if (animating) {
      rafRef.current = window.requestAnimationFrame(render);
    }
  };

  useEffect(() => {
    countStateRef.current = createCountState(lesson.count);
    bounceAtRef.current = new Array(lesson.count).fill(0);
    render();
    const canvas = canvasRef.current;
    if (!canvas) return;
    const obs = new ResizeObserver(() => render());
    obs.observe(canvas);
    return () => {
      obs.disconnect();
      if (rafRef.current !== null) window.cancelAnimationFrame(rafRef.current);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [lesson, darkMode]);

  const triggerBounce = (slotIndex: number) => {
    if (slotIndex >= 0 && slotIndex < bounceAtRef.current.length) {
      bounceAtRef.current[slotIndex] = performance.now();
    } else {
      const now = performance.now();
      for (let i = 0; i < bounceAtRef.current.length; i++) {
        bounceAtRef.current[i] = now;
      }
    }
    if (rafRef.current === null) {
      rafRef.current = window.requestAnimationFrame(render);
    }
  };

  const slotAt = (x: number, y: number): number => {
    const slots = slotsRef.current;
    for (let i = 0; i < slots.length; i++) {
      const r = slots[i];
      if (x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h) {
        return i;
      }
    }
    return -1;
  };

  const handleCanvasPointerDown = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const rect = e.currentTarget.getBoundingClientRect();
    downSlotRef.current = slotAt(e.clientX - rect.left, e.clientY - rect.top);
  };

  const handleCanvasPointerUp = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const slot = downSlotRef.current;
    downSlotRef.current = -1;
    const rect = e.currentTarget.getBoundingClientRect();
    const upSlot = slotAt(e.clientX - rect.left, e.clientY - rect.top);

    if (isNumbers) {
      if (slot >= 0 && slot === upSlot) {
        const { nextState, spokenNumber } = tapCountSlot(countStateRef.current, slot);
        countStateRef.current = nextState;
        triggerBounce(slot);
        onItemCounted?.(spokenNumber);
      } else {
        triggerBounce(-1);
        onSpeakReveal();
      }
    } else {
      // In ABC mode, tapping the revealed object plays its spoken sound and bounces (never restarts!)
      triggerBounce(0);
      onSpeakReveal();
    }
  };

  const handleCanvasPointerCancel = () => {
    downSlotRef.current = -1;
  };

  return (
    <div
      data-testid="lesson-reveal"
      className="w-full h-full flex flex-col items-center justify-between select-none"
    >
      <div className="flex-1 w-full min-h-0">
        <canvas
          ref={canvasRef}
          data-testid="lesson-reveal-canvas"
          className="w-full h-full block touch-none cursor-pointer"
          onPointerDown={handleCanvasPointerDown}
          onPointerUp={handleCanvasPointerUp}
          onPointerCancel={handleCanvasPointerCancel}
        />
      </div>
      <button
        type="button"
        onClick={() => {
          triggerBounce(-1);
          onSpeakReveal();
        }}
        aria-label={
          isNumbers
            ? `${lesson.revealCaption}. Tap objects to count or tap caption to hear again`
            : `${lesson.revealCaption}. Tap to hear again`
        }
        className="lc-btn px-5 py-2 mb-3 rounded-[18px] text-center text-[28px] sm:text-[34px] font-extrabold text-[var(--lc-ink)] leading-tight tracking-tight bg-transparent hover:bg-[var(--lc-purple-soft)] active:scale-[0.97] border-0 cursor-pointer"
      >
        {lesson.revealCaption}
      </button>
    </div>
  );
};
