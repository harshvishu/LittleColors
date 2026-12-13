import React, { forwardRef, useEffect, useImperativeHandle, useRef } from 'react';
import { Cue } from '../audio/soundEngine';
import {
  drawCompletionSparkles,
  drawCrayon,
  drawEraser,
  drawPictureIllustration,
  drawPictureMarks,
  ERASER_BRUSH_DIAMETER,
  getPath2D,
} from '../canvas/drawArtwork';
import { LearningLesson, Picture } from '../data/catalog';
import {
  buildPaintPlan,
  currentPocketEnd,
  DARK_INK_HEX,
  DARK_LESSON_INK_HEX,
  getPosTanAt,
  getSubPathPoints,
  INK_HEX,
  LESSON_INK_HEX,
  orientClosedLoop,
  PaintFillPlan,
  Point,
  SampledPath,
  samplePaintPlan,
  shouldAutoContinueColor,
  TargetCoverage,
} from '../utils/pathMath';
import { DrawMode } from '../utils/preferences';

export interface BoardStatus {
  choosing: boolean;
  done: boolean;
  traceComplete: boolean;
  freehand: boolean;
  erasing: boolean;
  selected: string | null;
  suggestedColor: string | null;
  guidesFollowing: boolean;
  showingSymbol: boolean;
  hint: string;
  filledCount: number;
  totalRegions: number;
  outlineProgress: number;
}

export interface DrawingBoardHandle {
  pickColor: (color: string) => void;
  setErasing: () => void;
  finishFreehand: () => void;
  cancelTouch: () => void;
  endSymbolIntro: () => void;
  getGuidePoint: (t: number) => Point | null;
  getCanvasElement: () => HTMLCanvasElement | null;
  hasFreehandInk: () => boolean;
}

interface FreehandStroke {
  color: string;
  erase: boolean;
  points: Point[];
}

interface DrawingBoardCanvasProps {
  mode: DrawMode;
  picture?: Picture;
  pageIndex?: number;
  lesson?: LearningLesson;
  resetKey: number;
  darkMode?: boolean;
  onSoundCue: (cue: Cue) => void;
  onPencilSound: (active: boolean) => void;
  onStatusChange: (status: BoardStatus) => void;
  onPointerTouch?: (down: boolean) => void;
  onCompletedTap?: () => void;
  onFreehandStrokeEnd?: () => void;
}

const FOLLOW_RADIUS = 54;
const FOLLOW_LEAD = 32;
const PENCIL_UNITS_PER_MS = 0.16;
const FILL_UNITS_PER_MS = 0.26;
const DONE_BOUNCE_MS = 420;

export const DrawingBoardCanvas = forwardRef<DrawingBoardHandle, DrawingBoardCanvasProps>(
  (
    {
      mode,
      picture,
      pageIndex = 0,
      lesson,
      resetKey,
      darkMode = false,
      onSoundCue,
      onPencilSound,
      onStatusChange,
      onPointerTouch,
      onCompletedTap,
      onFreehandStrokeEnd,
    },
    ref,
  ) => {
    const canvasRef = useRef<HTMLCanvasElement | null>(null);
    const marksBufferRef = useRef<HTMLCanvasElement | null>(null);
    const freehandBufferRef = useRef<HTMLCanvasElement | null>(null);

    const callbacksRef = useRef({
      onSoundCue,
      onPencilSound,
      onStatusChange,
      onPointerTouch,
      onCompletedTap,
      onFreehandStrokeEnd,
    });
    callbacksRef.current = {
      onSoundCue,
      onPencilSound,
      onStatusChange,
      onPointerTouch,
      onCompletedTap,
      onFreehandStrokeEnd,
    };

    // Mutable board engine state kept in a ref so 60fps Canvas draws never trigger React re-renders
    const stateRef = useRef({
      mode,
      darkMode,
      picture: picture ?? null,
      pageIndex,
      lesson: lesson ?? null,
      outlines: [] as SampledPath[],
      lengths: [] as number[],
      strokeDistances: [0] as number[],
      totalLength: 0.001,
      orientedLoop: -1,

      paintPlans: [] as PaintFillPlan[],
      outlineCoverage: [] as TargetCoverage[],
      fillCoverage: [] as TargetCoverage[],

      outlineDistance: 0,
      outline: 0,
      fillDistance: 0,
      colors: [] as string[],
      selected: null as string | null,
      erasing: false,
      freehandDone: false,
      strokes: [] as FreehandStroke[],
      freehandToolPos: null as Point | null,

      showingSymbol: false,
      symbolFadeStart: 0,
      doneBounceStart: 0,

      pointerId: -1,
      lastX: 0,
      lastY: 0,
      lastTime: -1,
      followTarget: 0,
      lastFollowFrame: -1,
      hushTimer: null as number | null,
      rafId: null as number | null,

      cssW: 320,
      cssH: 300,
    });

    const getBoardMetrics = () => {
      const s = stateRef.current;
      const scale = Math.max(0.001, Math.min(s.cssW / 300, s.cssH / 288));
      const left = (s.cssW - 320 * scale) / 2;
      const top = (s.cssH - 300 * scale) / 2;
      return { scale, left, top };
    };

    const isFreehand = () => {
      const s = stateRef.current;
      return !s.lesson && s.mode === DrawMode.FREEHAND;
    };

    const isTraceComplete = () => {
      const s = stateRef.current;
      return s.lesson !== null && s.outline >= 1;
    };

    const isDone = () => {
      const s = stateRef.current;
      if (s.lesson) return isTraceComplete();
      if (!s.picture) return false;
      if (isFreehand()) return s.freehandDone;
      return s.colors.length === s.picture.regions.length;
    };

    const isChoosing = () => {
      const s = stateRef.current;
      return s.lesson === null && !isFreehand() && s.outline >= 1 && !isDone() && s.selected === null;
    };

    const isGuidesFollowing = () => {
      const s = stateRef.current;
      return s.mode === DrawMode.FOLLOW && !s.showingSymbol && !isChoosing() && !isDone();
    };

    const computeStatus = (): BoardStatus => {
      const s = stateRef.current;
      const freehand = isFreehand();
      const done = isDone();
      const choosing = isChoosing();
      const traceComplete = isTraceComplete();
      let hint: string;
      if (freehand) {
        hint = s.erasing ? 'Erase with your finger' : 'Draw with your finger';
      } else if (s.mode === DrawMode.FOLLOW && !done && !choosing) {
        hint = s.lesson ? 'Follow the outline' : s.outline < 1 ? 'Draw on the dotted outline' : 'Color the highlighted area';
      } else if (done) {
        hint = 'Picture complete!';
      } else if (s.outline < 1) {
        hint = 'Touch and hold to draw';
      } else if (choosing) {
        hint = 'Pick a color';
      } else {
        hint = 'Touch and hold to paint';
      }

      return {
        choosing,
        done,
        traceComplete,
        freehand,
        erasing: s.erasing,
        selected: s.selected,
        suggestedColor: s.picture ? (s.picture.previewColors[s.colors.length] ?? null) : null,
        guidesFollowing: isGuidesFollowing(),
        showingSymbol: s.showingSymbol,
        hint,
        filledCount: s.colors.length,
        totalRegions: s.picture ? s.picture.regions.length : 0,
        outlineProgress: s.outline,
      };
    };

    const emitStatus = () => {
      callbacksRef.current.onStatusChange(computeStatus());
    };

    const measureOutlines = () => {
      const s = stateRef.current;
      s.lengths = s.outlines.map((p) => p.totalLength);
      const dists = [0];
      let sum = 0;
      for (const len of s.lengths) {
        sum += len;
        dists.push(sum);
      }
      s.strokeDistances = dists;
      s.totalLength = Math.max(0.001, sum);
    };

    const strokeIndex = (distance: number): number => {
      const s = stateRef.current;
      for (let i = 0; i < s.lengths.length; i++) {
        if (distance < s.strokeDistances[i + 1]) return i;
      }
      return Math.max(0, s.lengths.length - 1);
    };

    const cancelTouchInternal = () => {
      const s = stateRef.current;
      if (s.hushTimer !== null) {
        window.clearTimeout(s.hushTimer);
        s.hushTimer = null;
      }
      if (s.pointerId !== -1 && canvasRef.current) {
        try {
          if (canvasRef.current.hasPointerCapture(s.pointerId)) {
            canvasRef.current.releasePointerCapture(s.pointerId);
          }
        } catch {
          // Ignore if pointer capture is already released
        }
      }
      callbacksRef.current.onPencilSound(false);
      s.pointerId = -1;
      s.lastTime = -1;
      s.lastFollowFrame = -1;
      s.followTarget = 0;
      if (s.mode === DrawMode.FOLLOW) s.freehandToolPos = null;
    };

    const playMovingPencil = () => {
      const s = stateRef.current;
      callbacksRef.current.onPencilSound(true);
      if (s.hushTimer !== null) window.clearTimeout(s.hushTimer);
      s.hushTimer = window.setTimeout(() => {
        s.hushTimer = null;
        callbacksRef.current.onPencilSound(false);
      }, 160);
    };

    const pointAt = (value: number, tracing: boolean): Point | null => {
      const s = stateRef.current;
      const { scale, left, top } = getBoardMetrics();
      if (tracing) {
        if (s.outlines.length === 0) return null;
        const clamped = Math.max(0, Math.min(1, value)) * s.totalLength;
        const idx = strokeIndex(clamped);
        const pos = getPosTanAt(s.outlines[idx], clamped - s.strokeDistances[idx]);
        return { x: left + pos.x * scale, y: top + pos.y * scale };
      }
      if (!isDone()) {
        const plan = s.paintPlans[s.colors.length];
        if (!plan) return null;
        const pt = samplePaintPlan(plan, Math.max(0, Math.min(1, value)) * plan.totalLength);
        return {
          x: left + pt.x * scale,
          y: top + pt.y * scale,
        };
      }
      return null;
    };

    const getGuidePoint = (t: number): Point | null => {
      const s = stateRef.current;
      const tracing = isFreehand() || s.outline < 1;
      if (isGuidesFollowing() && !s.lesson) {
        const coverage = tracing ? s.outlineCoverage[strokeIndex(s.outlineDistance)] : s.fillCoverage[s.colors.length];
        const point = coverage?.guide;
        const { scale, left, top } = getBoardMetrics();
        return point ? { x: left + point.x * scale, y: top + point.y * scale } : null;
      }
      if (isGuidesFollowing()) {
        const lead = 16 + 9 * t;
        if (tracing) {
          const drawn = s.outlineDistance;
          const endOfStroke = s.strokeDistances[strokeIndex(drawn) + 1] ?? s.totalLength;
          const progress = Math.min(endOfStroke - 0.001, drawn + lead) / s.totalLength;
          return pointAt(progress, true);
        }
        const plan = s.paintPlans[s.colors.length];
        if (!plan) return null;
        const pocketEnd = currentPocketEnd(plan, s.fillDistance);
        const targetDist = Math.min(pocketEnd - 0.001, s.fillDistance + lead);
        return pointAt(targetDist / plan.totalLength, false);
      }
      if (tracing) {
        const progress = (isFreehand() ? 0 : s.outline) + 0.09 * t;
        return pointAt(progress, true);
      }
      const plan = s.paintPlans[s.colors.length];
      if (!plan) return null;
      const pocketEnd = currentPocketEnd(plan, s.fillDistance);
      const demoDist = Math.min(pocketEnd, s.fillDistance + 42 * t);
      return pointAt(demoDist / plan.totalLength, false);
    };

    const advanceOutline = (distance: number) => {
      const s = stateRef.current;
      s.outlineDistance = Math.min(s.totalLength, distance);
      s.outline = s.outlineDistance / s.totalLength;
      if (s.outline >= 1) {
        s.outline = 1;
        s.outlineDistance = s.totalLength;
        cancelTouchInternal();
        if (!s.lesson) {
          callbacksRef.current.onSoundCue(Cue.READY);
        }
        emitStatus();
      }
    };

    const advanceFillDistance = (distance: number) => {
      const s = stateRef.current;
      if (s.selected !== null && !isDone()) {
        const completedIndex = s.colors.length;
        const plan = s.paintPlans[completedIndex];
        if (!plan) return;
        s.fillDistance = Math.min(plan.totalLength, Math.max(0, distance));
        if (s.fillDistance >= plan.totalLength - 0.01) {
          const finishedColor = s.selected;
          s.colors.push(finishedColor);
          s.fillDistance = 0;
          s.followTarget = 0;
          s.lastFollowFrame = -1;
          const finished = isDone();
          const autoContinue =
            !finished &&
            s.picture !== null &&
            shouldAutoContinueColor(s.picture.previewColors, completedIndex);

          if (autoContinue) {
            // Same recommended color for the next path: keep the current color and skip the picker!
            s.selected = finishedColor;
            if (s.mode === DrawMode.FOLLOW) {
              cancelTouchInternal();
            }
            callbacksRef.current.onSoundCue(Cue.READY);
          } else {
            s.selected = null;
            cancelTouchInternal();
            callbacksRef.current.onSoundCue(finished ? Cue.FINISH : Cue.READY);
          }
          emitStatus();
        }
      }
    };

    const advanceAssisted = (dtMs: number) => {
      const s = stateRef.current;
      if (s.outline < 1) {
        advanceOutline(s.outlineDistance + dtMs * PENCIL_UNITS_PER_MS);
      } else if (s.selected !== null && !isDone()) {
        advanceFillDistance(s.fillDistance + dtMs * FILL_UNITS_PER_MS);
      }
    };

    const animateFollow = (now: number) => {
      const s = stateRef.current;
      const dt = Math.max(0, Math.min(50, now - s.lastFollowFrame));
      s.lastFollowFrame = now;
      const tracing = s.outline < 1;
      const drawn = tracing ? s.outlineDistance : s.fillDistance;
      const pending = Math.max(0, s.followTarget - drawn);
      const speed = 0.24 + pending * 0.021;
      const next = Math.min(s.followTarget, drawn + dt * speed);
      if (next <= drawn && s.followTarget > drawn) return;
      if (next >= s.followTarget) {
        s.lastFollowFrame = -1;
        if (s.pointerId < 0) callbacksRef.current.onPencilSound(false);
      }
      if (next > drawn) {
        if (tracing) advanceOutline(next);
        else advanceFillDistance(next);
      }
    };

    const tryOrientLoop = (startX: number, startY: number, x: number, y: number) => {
      const s = stateRef.current;
      const idx = strokeIndex(Math.max(s.outlineDistance, s.followTarget));
      const start = s.strokeDistances[idx];
      if (idx === s.orientedLoop || Math.max(s.outlineDistance, s.followTarget) !== start) return;
      const targetPath = s.outlines[idx];
      if (!targetPath || !targetPath.isClosed) return;
      const { scale, left, top } = getBoardMetrics();
      const oriented = orientClosedLoop(
        targetPath,
        (startX - left) / scale,
        (startY - top) / scale,
        (x - left) / scale,
        (y - top) / scale,
        FOLLOW_RADIUS,
      );
      if (oriented) {
        s.outlines = s.outlines.slice();
        s.outlines[idx] = oriented;
        s.orientedLoop = idx;
        measureOutlines();
      }
    };

    const followPointer = (x: number, y: number) => {
      const s = stateRef.current;
      if (s.pointerId < 0 || !isGuidesFollowing()) return;
      const { scale, left, top } = getBoardMetrics();
      const travel = Math.hypot(x - s.lastX, y - s.lastY) / scale;
      if (travel < 0.2) return;
      if (!s.lesson) {
        const from = { x: (s.lastX - left) / scale, y: (s.lastY - top) / scale };
        const to = { x: (x - left) / scale, y: (y - top) / scale };
        s.lastX = x;
        s.lastY = y;
        const tracing = s.outline < 1;
        const index = tracing ? strokeIndex(s.outlineDistance) : s.colors.length;
        const coverage = tracing ? s.outlineCoverage[index] : s.fillCoverage[index];
        if (!coverage?.mark(from, to)) return;
        s.freehandToolPos = to;
        playMovingPencil();
        if (tracing) {
          advanceOutline(s.strokeDistances[index] + (coverage.complete ? 1 : coverage.progress) * s.lengths[index]);
        } else {
          advanceFillDistance((coverage.complete ? 1 : coverage.progress) * s.paintPlans[index].totalLength);
        }
        return;
      }
      if (s.lesson && s.outline < 1) {
        tryOrientLoop(s.lastX, s.lastY, x, y);
      }
      s.lastX = x;
      s.lastY = y;

      const tracing = s.outline < 1;
      const plan = tracing ? null : s.paintPlans[s.colors.length] ?? null;
      if (!tracing && !plan) return;
      const drawn = tracing ? s.outlineDistance : s.fillDistance;
      const from = Math.max(drawn, s.followTarget);
      const stroke = tracing ? strokeIndex(from) : 0;
      const end = tracing ? s.strokeDistances[stroke + 1] : currentPocketEnd(plan!, from);
      const limit = Math.min(end, from + travel * 1.65, drawn + FOLLOW_LEAD);
      if (limit <= from) return;

      const locate = (distance: number): Point => {
        if (tracing) {
          const pos = getPosTanAt(s.outlines[stroke], distance - s.strokeDistances[stroke]);
          return { x: left + pos.x * scale, y: top + pos.y * scale };
        }
        const pt = samplePaintPlan(plan!, distance);
        return { x: left + pt.x * scale, y: top + pt.y * scale };
      };

      let prev = locate(from);
      let bestError = Math.hypot(x - prev.x, y - prev.y);
      if (bestError > FOLLOW_RADIUS * scale) return;
      let best = from;
      let segStart = from;
      while (segStart < limit) {
        const candidate = Math.min(segStart + 2, limit);
        const cur = locate(candidate);
        const dx = cur.x - prev.x;
        const dy = cur.y - prev.y;
        const sq = dx * dx + dy * dy;
        if (sq > 0) {
          const fraction = Math.max(0, Math.min(1, ((x - prev.x) * dx + (y - prev.y) * dy) / sq));
          const err = Math.hypot(x - prev.x - fraction * dx, y - prev.y - fraction * dy);
          if (err < bestError) {
            bestError = err;
            best = segStart + (candidate - segStart) * fraction;
          }
        }
        segStart = candidate;
        prev = cur;
      }

      if (end - best < (s.lesson ? 9 : 4) && best > from) {
        best = end;
      }
      if (best <= from) return;
      s.followTarget = best;
      if (s.lastFollowFrame < 0) s.lastFollowFrame = performance.now();
      playMovingPencil();
    };

    const drawOutlineProgress = (
      ctx: CanvasRenderingContext2D,
      color: string,
      weight: number,
      tipOut: Point,
    ) => {
      const s = stateRef.current;
      ctx.strokeStyle = color;
      ctx.lineWidth = weight;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.setLineDash([]);

      const distance = s.outlineDistance;
      s.outlines.forEach((outlinePath, i) => {
        const remaining = distance - s.strokeDistances[i];
        if (s.outline >= 1 || distance >= s.strokeDistances[i + 1]) {
          ctx.stroke(getPath2D(outlinePath.raw));
        } else if (!s.lesson && s.mode === DrawMode.FOLLOW) {
          ctx.beginPath();
          for (const cell of s.outlineCoverage[i].cells) {
            if (!cell.covered) continue;
            ctx.moveTo(cell.from.x, cell.from.y);
            ctx.lineTo(cell.to.x, cell.to.y);
          }
          ctx.stroke();
        } else if (
          remaining > 0 ||
          (remaining === 0 && (s.lesson !== null || s.mode === DrawMode.FOLLOW))
        ) {
          const pos = getPosTanAt(outlinePath, remaining);
          tipOut.x = pos.x;
          tipOut.y = pos.y;
          const segments = getSubPathPoints(outlinePath, remaining);
          for (const seg of segments) {
            if (seg.length < 2) continue;
            ctx.beginPath();
            ctx.moveTo(seg[0].x, seg[0].y);
            for (let k = 1; k < seg.length; k++) {
              ctx.lineTo(seg[k].x, seg[k].y);
            }
            ctx.stroke();
          }
        }
      });
    };

    const paintRegion = (
      ctx: CanvasRenderingContext2D,
      index: number,
      tipOut: Point,
    ) => {
      const s = stateRef.current;
      const plan = s.paintPlans[index];
      const origRegion = s.picture?.regions[index];
      if (!plan || !origRegion || !s.selected) return;

      const drawn = s.fillDistance;
      ctx.save();
      // Clip strictly to the exact vector path of the active region
      ctx.clip(getPath2D(origRegion.raw));
      ctx.strokeStyle = s.selected;
      ctx.fillStyle = s.selected;
      ctx.lineWidth = plan.brushWidth;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.setLineDash([]);

      if (s.mode === DrawMode.FOLLOW) {
        ctx.lineWidth = s.fillCoverage[index].radius * 2;
        ctx.beginPath();
        for (const cell of s.fillCoverage[index].cells) {
          if (!cell.covered) continue;
          ctx.moveTo(cell.from.x, cell.from.y);
          ctx.lineTo(cell.to.x, cell.to.y);
        }
        ctx.stroke();
        ctx.restore();
        return;
      }

      let pathOpen = false;
      for (const seg of plan.segments) {
        if (seg.cumStart >= drawn) break;
        const partial = drawn < seg.cumEnd;
        const t = partial && seg.length > 1e-6 ? Math.max(0, Math.min(1, (drawn - seg.cumStart) / seg.length)) : 1;
        const endX = seg.from.x + (seg.to.x - seg.from.x) * t;
        const endY = seg.from.y + (seg.to.y - seg.from.y) * t;

        if (!seg.connectedFromPrev || !pathOpen) {
          if (pathOpen) ctx.stroke();
          ctx.beginPath();
          ctx.moveTo(seg.from.x, seg.from.y);
          pathOpen = true;
        }
        ctx.lineTo(endX, endY);
        if (partial) break;
      }
      if (pathOpen) ctx.stroke();

      const tipPos = samplePaintPlan(plan, drawn);
      ctx.beginPath();
      ctx.arc(tipPos.x, tipPos.y, plan.brushWidth * 0.5, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();

      tipOut.x = tipPos.x;
      tipOut.y = tipPos.y;
    };

    const renderFrame = () => {
      const s = stateRef.current;
      s.rafId = null;
      const canvas = canvasRef.current;
      if (!canvas) return;
      const ctx = canvas.getContext('2d');
      if (!ctx) return;

      const now = performance.now();
      if (s.lastFollowFrame >= 0) {
        animateFollow(now);
      }
      if (s.lastTime >= 0) {
        const dt = Math.max(0, Math.min(80, now - s.lastTime));
        s.lastTime = now;
        advanceAssisted(dt);
      }

      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const cssW = canvas.clientWidth || 320;
      const cssH = canvas.clientHeight || 300;
      s.cssW = cssW;
      s.cssH = cssH;
      const targetW = Math.round(cssW * dpr);
      const targetH = Math.round(cssH * dpr);
      if (canvas.width !== targetW || canvas.height !== targetH) {
        canvas.width = targetW;
        canvas.height = targetH;
      }

      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, cssW, cssH);

      const { scale, left, top } = getBoardMetrics();
      ctx.save();
      ctx.translate(left, top);
      ctx.scale(scale, scale);

      let needsNextFrame = s.lastTime >= 0 || s.lastFollowFrame >= 0;
      const tip: Point = { x: 0, y: 0 };

      const dark = s.darkMode;
      const inkColor = dark ? DARK_INK_HEX : INK_HEX;
      const lessonInkColor = dark ? DARK_LESSON_INK_HEX : LESSON_INK_HEX;
      const dottedColor = dark ? '#8291a6' : '#7d899a';
      const uncoloredFill = dark ? '#263348' : '#ffffff';
      const activeRegionFill = dark ? '#35455d' : '#fff1d6';

      // 1. Learning trace board
      if (s.lesson) {
        if (s.showingSymbol) {
          ctx.strokeStyle = lessonInkColor;
          ctx.lineWidth = 15;
          ctx.lineCap = 'round';
          ctx.lineJoin = 'round';
          ctx.setLineDash([]);
          for (const p of s.outlines) {
            ctx.stroke(getPath2D(p.raw));
          }
          ctx.restore();
          return;
        }

        // Dotted letter/number guide
        ctx.strokeStyle = dottedColor;
        ctx.lineWidth = 4;
        ctx.lineCap = 'round';
        ctx.lineJoin = 'round';
        ctx.setLineDash([0.4, 6.2]);
        for (const p of s.outlines) {
          ctx.stroke(getPath2D(p.raw));
        }
        ctx.setLineDash([]);

        if (s.outline === 0 && s.outlines.length > 0) {
          const p0 = getPosTanAt(s.outlines[0], 0);
          tip.x = p0.x;
          tip.y = p0.y;
        }
        drawOutlineProgress(ctx, lessonInkColor, 12, tip);

        const fadeElapsed = now - s.symbolFadeStart;
        if (s.symbolFadeStart > 0 && fadeElapsed < 180) {
          ctx.save();
          ctx.globalAlpha = Math.max(0, 1 - fadeElapsed / 180);
          ctx.strokeStyle = lessonInkColor;
          ctx.lineWidth = 15;
          ctx.lineCap = 'round';
          ctx.lineJoin = 'round';
          for (const p of s.outlines) {
            ctx.stroke(getPath2D(p.raw));
          }
          ctx.restore();
          needsNextFrame = true;
        }

        if (!isTraceComplete()) {
          drawCrayon(ctx, tip.x, tip.y, lessonInkColor, 0);
        }

        ctx.restore();
        if (needsNextFrame) scheduleRender();
        return;
      }

      // 2. Coloring board
      const pic = s.picture;
      if (!pic) {
        ctx.restore();
        return;
      }

      const freehand = isFreehand();

      if (isDone() && !freehand) {
        const bounceElapsed = now - s.doneBounceStart;
        let popScale = 1;
        let wiggleRad = 0;
        if (s.doneBounceStart > 0 && bounceElapsed < DONE_BOUNCE_MS) {
          const p = bounceElapsed / DONE_BOUNCE_MS;
          popScale = 1 + 0.1 * Math.sin(Math.PI * p) * Math.exp(-p * 1.4);
          wiggleRad = 0.055 * Math.sin(p * Math.PI * 3) * (1 - p);
          needsNextFrame = true;
        }
        ctx.save();
        ctx.translate(160, 150);
        ctx.rotate(wiggleRad);
        ctx.scale(popScale, popScale);
        ctx.translate(-160, -150);
        drawCompletionSparkles(ctx, s.pageIndex);
        drawPictureIllustration(ctx, pic, s.colors, dark);
        ctx.restore();
        ctx.restore();
        if (needsNextFrame) scheduleRender();
        return;
      }

      // Freehand completed bounce wrapper
      let freehandBounceWrapped = false;
      if (freehand && s.freehandDone) {
        const bounceElapsed = now - s.doneBounceStart;
        let popScale = 1;
        let wiggleRad = 0;
        if (s.doneBounceStart > 0 && bounceElapsed < DONE_BOUNCE_MS) {
          const p = bounceElapsed / DONE_BOUNCE_MS;
          popScale = 1 + 0.08 * Math.sin(Math.PI * p) * Math.exp(-p * 1.4);
          wiggleRad = 0.045 * Math.sin(p * Math.PI * 3) * (1 - p);
          needsNextFrame = true;
        }
        ctx.save();
        ctx.translate(160, 150);
        ctx.rotate(wiggleRad);
        ctx.scale(popScale, popScale);
        ctx.translate(-160, -150);
        drawCompletionSparkles(ctx, s.pageIndex);
        freehandBounceWrapped = true;
      }

      // Regions + active inside-path paint
      pic.regions.forEach((region, i) => {
        if (i < s.colors.length) {
          ctx.fillStyle = s.colors[i];
        } else if (!freehand && s.outline >= 1 && i === s.colors.length) {
          ctx.fillStyle = activeRegionFill;
        } else {
          ctx.fillStyle = uncoloredFill;
        }
        ctx.fill(getPath2D(region.raw));
        if (!freehand && i === s.colors.length && s.fillDistance > 0) {
          paintRegion(ctx, i, tip);
        }
      });

      // Marks (clipped out of uncolored regions in guided modes)
      if (freehand || s.outline >= 1) {
        if (freehand) {
          drawPictureMarks(ctx, pic);
        } else if (s.colors.length > 0 && pic.marks.length > 0) {
          let marksCanvas = marksBufferRef.current;
          if (!marksCanvas) {
            marksCanvas = document.createElement('canvas');
            marksCanvas.width = 640;
            marksCanvas.height = 600;
            marksBufferRef.current = marksCanvas;
          }
          const mctx = marksCanvas.getContext('2d');
          if (mctx) {
            mctx.setTransform(2, 0, 0, 2, 0, 0);
            mctx.clearRect(0, 0, 320, 300);
            mctx.globalCompositeOperation = 'source-over';
            drawPictureMarks(mctx, pic);
            mctx.globalCompositeOperation = 'destination-out';
            mctx.fillStyle = '#000000';
            for (let i = s.colors.length; i < pic.regions.length; i++) {
              mctx.fill(getPath2D(pic.regions[i].raw));
            }
            mctx.globalCompositeOperation = 'source-over';
            ctx.drawImage(marksCanvas, 0, 0, 320, 300);
          }
        }
      }

      // Base outlines (solid in freehand, dotted in guided modes)
      ctx.strokeStyle = dottedColor;
      ctx.lineWidth = 2.6;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.setLineDash(freehand ? [] : [0.4, 6.2]);
      for (const p of pic.outlines) {
        ctx.stroke(getPath2D(p.raw));
      }
      ctx.setLineDash([]);

      if (freehand) {
        if (s.strokes.length > 0) {
          let inkCanvas = freehandBufferRef.current;
          if (!inkCanvas) {
            inkCanvas = document.createElement('canvas');
            inkCanvas.width = 960;
            inkCanvas.height = 900;
            freehandBufferRef.current = inkCanvas;
          }
          const ictx = inkCanvas.getContext('2d');
          if (ictx) {
            ictx.setTransform(3, 0, 0, 3, 0, 0);
            ictx.clearRect(0, 0, 320, 300);
            ictx.lineCap = 'round';
            ictx.lineJoin = 'round';
            for (const st of s.strokes) {
              ictx.globalCompositeOperation = st.erase ? 'destination-out' : 'source-over';
              ictx.strokeStyle = st.color;
              ictx.fillStyle = st.color;
              ictx.lineWidth = st.erase ? ERASER_BRUSH_DIAMETER : 5.5;
              if (st.points.length <= 1) {
                const pt = st.points[0];
                if (pt) {
                  ictx.beginPath();
                  ictx.arc(pt.x, pt.y, (st.erase ? ERASER_BRUSH_DIAMETER : 5.5) / 2, 0, Math.PI * 2);
                  ictx.fill();
                }
              } else {
                ictx.beginPath();
                ictx.moveTo(st.points[0].x, st.points[0].y);
                for (let k = 1; k < st.points.length; k++) {
                  ictx.lineTo(st.points[k].x, st.points[k].y);
                }
                ictx.stroke();
              }
            }
            ictx.globalCompositeOperation = 'source-over';
            ctx.drawImage(inkCanvas, 0, 0, 320, 300);
          }
        }

        // Interactive tool cursor on canvas (hidden once Freehand is finished)
        if (s.freehandToolPos && !s.freehandDone) {
          if (s.erasing) {
            drawEraser(ctx, s.freehandToolPos.x, s.freehandToolPos.y, s.pointerId !== -1, dark);
          } else {
            drawCrayon(
              ctx,
              s.freehandToolPos.x,
              s.freehandToolPos.y,
              s.selected ?? pic.swatches[0]?.color ?? inkColor,
              s.pageIndex,
            );
          }
        }
      } else {
        drawOutlineProgress(ctx, inkColor, 4.8, tip);

        if (s.outline < 1 || s.selected !== null) {
          if (s.outline === 0 && pic.outlines.length > 0) {
            const p0 = getPosTanAt(pic.outlines[0], 0);
            tip.x = p0.x;
            tip.y = p0.y;
          } else if (s.outline >= 1 && s.fillDistance === 0 && s.paintPlans[s.colors.length]) {
            const startPt = samplePaintPlan(s.paintPlans[s.colors.length], 0);
            tip.x = startPt.x;
            tip.y = startPt.y;
          }
          const coverage = s.outline < 1 ? s.outlineCoverage[strokeIndex(s.outlineDistance)] : s.fillCoverage[s.colors.length];
          const tool = s.mode === DrawMode.FOLLOW ? s.freehandToolPos ?? coverage?.guide ?? tip : tip;
          drawCrayon(
            ctx,
            tool.x,
            tool.y,
            s.selected ?? pic.swatches[0]?.color ?? inkColor,
            s.pageIndex + s.colors.length,
          );
        }
      }

      if (freehandBounceWrapped) {
        ctx.restore();
      }

      ctx.restore();
      if (needsNextFrame) scheduleRender();
    };

    const scheduleRender = () => {
      const s = stateRef.current;
      if (s.rafId === null) {
        s.rafId = window.requestAnimationFrame(renderFrame);
      }
    };

    // Initialize or reset board when picture/lesson/mode/resetKey changes
    useEffect(() => {
      cancelTouchInternal();
      const s = stateRef.current;
      s.mode = mode;
      s.picture = picture ?? null;
      s.pageIndex = pageIndex;
      s.lesson = lesson ?? null;
      s.orientedLoop = -1;
      s.erasing = false;
      s.freehandDone = false;
      s.outlineDistance = 0;
      s.outline = 0;
      s.fillDistance = 0;
      s.colors = [];
      s.strokes = [];
      s.freehandToolPos = null;
      s.symbolFadeStart = 0;
      s.doneBounceStart = 0;

      if (lesson) {
        s.outlines = lesson.strokes.slice();
        s.paintPlans = [];
        s.selected = null;
        s.showingSymbol = true;
      } else if (picture) {
        s.outlines = picture.outlines.slice();
        s.showingSymbol = false;
        s.selected = mode === DrawMode.FREEHAND ? (picture.swatches[0]?.color ?? null) : null;
        s.paintPlans = picture.regions.map((region, idx) =>
          buildPaintPlan(region, picture.regions.slice(idx + 1)),
        );
      } else {
        s.outlines = [];
        s.paintPlans = [];
        s.selected = null;
        s.showingSymbol = false;
      }

      measureOutlines();
      s.outlineCoverage = s.outlines.map(path => new TargetCoverage(path.contours.flatMap(contour =>
        contour.points.slice(1).map((to, i) => ({ from: contour.points[i], to }))), 20));
      s.fillCoverage = s.paintPlans.map(plan => new TargetCoverage(plan.segments, Math.max(11, plan.brushWidth * 0.75)));
      emitStatus();
      scheduleRender();

      return () => {
        cancelTouchInternal();
        if (s.rafId !== null) {
          window.cancelAnimationFrame(s.rafId);
          s.rafId = null;
        }
      };
      // eslint-disable-next-line react-hooks/exhaustive-deps
    }, [mode, picture, pageIndex, lesson, resetKey]);

    // Update darkMode live without resetting current drawing progress
    useEffect(() => {
      stateRef.current.darkMode = darkMode;
      scheduleRender();
      // eslint-disable-next-line react-hooks/exhaustive-deps
    }, [darkMode]);

    // Resize observer to keep vector canvas crisp on window resize / rotation
    useEffect(() => {
      const canvas = canvasRef.current;
      if (!canvas) return;
      const observer = new ResizeObserver(() => scheduleRender());
      observer.observe(canvas);
      return () => observer.disconnect();
      // eslint-disable-next-line react-hooks/exhaustive-deps
    }, []);

    useImperativeHandle(ref, () => ({
      pickColor(color: string) {
        const s = stateRef.current;
        if (isFreehand() || (s.outline >= 1 && !isDone())) {
          callbacksRef.current.onSoundCue(Cue.SWATCH);
          s.erasing = false;
          s.selected = color;
          emitStatus();
          scheduleRender();
        }
      },
      setErasing() {
        const s = stateRef.current;
        if (s.freehandDone) return;
        s.erasing = true;
        if (isFreehand() && !s.freehandToolPos) {
          const lastStroke = s.strokes[s.strokes.length - 1];
          const lastPt = lastStroke?.points[lastStroke.points.length - 1];
          s.freehandToolPos = lastPt ? { x: lastPt.x, y: lastPt.y } : { x: 160, y: 150 };
        }
        emitStatus();
        scheduleRender();
      },
      finishFreehand() {
        const s = stateRef.current;
        if (!isFreehand() || s.freehandDone) return;
        cancelTouchInternal();
        s.freehandDone = true;
        s.freehandToolPos = null;
        s.doneBounceStart = performance.now();
        callbacksRef.current.onSoundCue(Cue.FINISH);
        emitStatus();
        scheduleRender();
      },
      cancelTouch() {
        cancelTouchInternal();
        scheduleRender();
      },
      endSymbolIntro() {
        const s = stateRef.current;
        if (s.showingSymbol) {
          s.showingSymbol = false;
          s.symbolFadeStart = performance.now();
          emitStatus();
          scheduleRender();
        }
      },
      getGuidePoint,
      getCanvasElement() {
        return canvasRef.current;
      },
      hasFreehandInk() {
        return stateRef.current.strokes.some((st) => !st.erase);
      },
    }));

    const getLocalCoords = (e: React.PointerEvent<HTMLCanvasElement>): Point => {
      const rect = e.currentTarget.getBoundingClientRect();
      return {
        x: e.clientX - rect.left,
        y: e.clientY - rect.top,
      };
    };

    const handlePointerDown = (e: React.PointerEvent<HTMLCanvasElement>) => {
      const s = stateRef.current;
      callbacksRef.current.onPointerTouch?.(true);
      if (s.lesson && (s.showingSymbol || isTraceComplete())) return;

      // Once a coloring level is completed, tapping the illustration plays its sound and bounces!
      if (!s.lesson && isDone()) {
        s.doneBounceStart = performance.now();
        callbacksRef.current.onCompletedTap?.();
        scheduleRender();
        return;
      }

      if (s.pointerId !== -1 && s.mode !== DrawMode.ASSISTED) return;

      e.currentTarget.setPointerCapture(e.pointerId);
      const { x, y } = getLocalCoords(e);
      const { scale, left, top } = getBoardMetrics();

      if (isFreehand() || (!isChoosing() && !isDone())) {
        callbacksRef.current.onSoundCue(Cue.TOUCH);
      }

      if (isFreehand()) {
        s.pointerId = e.pointerId;
        s.lastX = x;
        s.lastY = y;
        const bx = (x - left) / scale;
        const by = (y - top) / scale;
        s.freehandToolPos = { x: bx, y: by };
        s.strokes.push({
          color: s.selected ?? INK_HEX,
          erase: s.erasing,
          points: [{ x: bx, y: by }],
        });
      } else if (s.mode === DrawMode.FOLLOW && !isChoosing() && !isDone()) {
        s.pointerId = e.pointerId;
        s.lastX = x;
        s.lastY = y;
      } else if (!isChoosing() && !isDone()) {
        s.pointerId = e.pointerId;
        s.lastTime = performance.now();
        callbacksRef.current.onPencilSound(true);
        advanceAssisted(45);
      }

      scheduleRender();
    };

    const handlePointerMove = (e: React.PointerEvent<HTMLCanvasElement>) => {
      const s = stateRef.current;
      const { x, y } = getLocalCoords(e);
      const { scale, left, top } = getBoardMetrics();

      if (isFreehand()) {
        if (s.freehandDone) return;
        const bx = (x - left) / scale;
        const by = (y - top) / scale;
        s.freehandToolPos = { x: bx, y: by };

        if (s.pointerId === e.pointerId) {
          const stroke = s.strokes[s.strokes.length - 1];
          if (stroke) {
            if (!stroke.erase && Math.hypot(x - s.lastX, y - s.lastY) / scale >= 0.2) {
              playMovingPencil();
              s.lastX = x;
              s.lastY = y;
            }
            stroke.points.push({ x: bx, y: by });
          }
        }
        scheduleRender();
        return;
      }

      if (s.pointerId !== e.pointerId) return;
      if (s.mode === DrawMode.FOLLOW) {
        followPointer(x, y);
        scheduleRender();
      }
    };

    const handlePointerUp = (e: React.PointerEvent<HTMLCanvasElement>) => {
      const s = stateRef.current;
      callbacksRef.current.onPointerTouch?.(false);
      if (s.pointerId !== e.pointerId) return;
      const wasFreehandDrawing = isFreehand() && !s.freehandDone && s.strokes.length > 0;
      if (s.mode === DrawMode.FOLLOW && s.lastFollowFrame >= 0) {
        s.pointerId = -1;
      } else {
        cancelTouchInternal();
      }
      if (isFreehand() && e.pointerType === 'touch') {
        s.freehandToolPos = null;
      }
      scheduleRender();
      if (wasFreehandDrawing) {
        callbacksRef.current.onFreehandStrokeEnd?.();
      }
    };

    const handlePointerLeave = (e: React.PointerEvent<HTMLCanvasElement>) => {
      const s = stateRef.current;
      if (isFreehand() && s.pointerId === -1 && e.pointerType !== 'touch' && s.freehandToolPos) {
        s.freehandToolPos = null;
        scheduleRender();
      }
    };

    const handlePointerCancel = () => {
      callbacksRef.current.onPointerTouch?.(false);
      stateRef.current.freehandToolPos = null;
      cancelTouchInternal();
      scheduleRender();
    };

    const ariaLabel = lesson
      ? stateRef.current.showingSymbol
        ? lesson.symbol
        : `Trace ${lesson.symbol}`
      : picture
        ? `${picture.name}. ${computeStatus().hint}`
        : 'Drawing board';

    return (
      <canvas
        ref={canvasRef}
        data-testid="drawing-board"
        role="img"
        aria-label={ariaLabel}
        className={`w-full h-full block touch-none ${
          mode === DrawMode.FREEHAND && !lesson ? 'cursor-none' : 'cursor-pointer'
        }`}
        onPointerDown={handlePointerDown}
        onPointerMove={handlePointerMove}
        onPointerUp={handlePointerUp}
        onPointerLeave={handlePointerLeave}
        onPointerCancel={handlePointerCancel}
      />
    );
  },
);
DrawingBoardCanvas.displayName = 'DrawingBoardCanvas';
