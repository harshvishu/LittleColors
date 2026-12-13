export interface Point {
  x: number;
  y: number;
}

export class TargetCoverage {
  readonly cells: { from: Point; to: Point; length: number; covered: boolean }[] = [];
  private coveredLength = 0;
  private totalLength = 0;

  constructor(segments: readonly { from: Point; to: Point }[], readonly radius: number) {
    for (const { from, to } of segments) {
      const length = Math.hypot(to.x - from.x, to.y - from.y);
      const count = Math.max(1, Math.ceil(length / 4));
      for (let i = 0; i < count; i++) {
        const point = (t: number) => ({ x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t });
        this.cells.push({ from: point(i / count), to: point((i + 1) / count), length: Math.max(length, 0.001) / count, covered: false });
      }
      this.totalLength += Math.max(length, 0.001);
    }
  }

  get progress(): number { return this.totalLength > 0 ? this.coveredLength / this.totalLength : 0; }
  get complete(): boolean { return this.progress >= 0.9; }
  get guide(): Point | undefined { return this.cells.find(cell => !cell.covered)?.from; }

  mark(from: Point, to: Point): boolean {
    const dx = to.x - from.x, dy = to.y - from.y;
    const squared = dx * dx + dy * dy;
    if (squared < 0.04) return false;
    let changed = false;
    for (const cell of this.cells) {
      if (cell.covered) continue;
      const x = (cell.from.x + cell.to.x) / 2, y = (cell.from.y + cell.to.y) / 2;
      const t = Math.max(0, Math.min(1, ((x - from.x) * dx + (y - from.y) * dy) / squared));
      if (Math.hypot(x - from.x - t * dx, y - from.y - t * dy) > this.radius) continue;
      cell.covered = true;
      this.coveredLength += cell.length;
      changed = true;
    }
    return changed;
  }
}

export interface Rect {
  left: number;
  top: number;
  right: number;
  bottom: number;
  width: number;
  height: number;
}

export interface Lane {
  left: number;
  right: number;
}

export interface SampledContour {
  points: Point[];
  cumulative: number[];
  length: number;
  closed: boolean;
}

export interface SampledPath {
  raw: string;
  contours: SampledContour[];
  totalLength: number;
  isClosed: boolean;
  bounds: Rect;
}

export const SWEEP_END = 0.84;
export const FILL_TILT = 0.28;
export const INK_HEX = '#18243a';
export const DARK_INK_HEX = '#f3f5f7';
export const LESSON_INK_HEX = '#2d4fce';
export const DARK_LESSON_INK_HEX = '#a9b8ff';

/**
 * Returns true when the next coloring region shares the same recommended color
 * as the region that was just completed, so the color picker should be skipped.
 */
export function shouldAutoContinueColor(
  previewColors: readonly string[],
  completedIndex: number,
): boolean {
  const nextIndex = completedIndex + 1;
  if (completedIndex < 0 || nextIndex >= previewColors.length) return false;
  return previewColors[completedIndex].toLowerCase() === previewColors[nextIndex].toLowerCase();
}

export const DEFAULT_PALETTE: ReadonlyArray<readonly [string, string]> = [
  ['Coral', '#fa7481'],
  ['Gold', '#ffbf46'],
  ['Leaf', '#58ca94'],
  ['Sky', '#58bcf2'],
  ['Plum', '#af86ee'],
  ['Peach', '#ff995e'],
];

/**
 * Converts Android hex strings (#RRGGBB or #AARRGGBB) to valid CSS color strings.
 */
export function androidHexToCss(hex: string): string {
  const clean = hex.trim().toLowerCase();
  if (clean.length === 9 && clean.startsWith('#')) {
    const aa = parseInt(clean.slice(1, 3), 16);
    const rr = parseInt(clean.slice(3, 5), 16);
    const gg = parseInt(clean.slice(5, 7), 16);
    const bb = parseInt(clean.slice(7, 9), 16);
    const alpha = Math.round((aa / 255) * 1000) / 1000;
    return `rgba(${rr}, ${gg}, ${bb}, ${alpha})`;
  }
  return clean;
}

/**
 * Computes relative luminance matching Android Color.luminance(int).
 */
export function colorLuminance(hex: string): number {
  const clean = hex.trim().replace('#', '');
  const offset = clean.length === 8 ? 2 : 0;
  const r = parseInt(clean.slice(offset, offset + 2), 16) / 255;
  const g = parseInt(clean.slice(offset + 2, offset + 4), 16) / 255;
  const b = parseInt(clean.slice(offset + 4, offset + 6), 16) / 255;
  const linearize = (c: number) => (c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4));
  return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b);
}

export function slugifyName(name: string): string {
  return name.toLowerCase().replace(/ /g, '_');
}

function evalQuad(p0: Point, p1: Point, p2: Point, t: number): Point {
  const u = 1 - t;
  return {
    x: u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x,
    y: u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y,
  };
}

function evalCubic(p0: Point, p1: Point, p2: Point, p3: Point, t: number): Point {
  const u = 1 - t;
  const uu = u * u;
  const tt = t * t;
  return {
    x: uu * u * p0.x + 3 * uu * t * p1.x + 3 * u * tt * p2.x + tt * t * p3.x,
    y: uu * u * p0.y + 3 * uu * t * p1.y + 3 * u * tt * p2.y + tt * t * p3.y,
  };
}

function dist(a: Point, b: Point): number {
  return Math.hypot(b.x - a.x, b.y - a.y);
}

function buildContour(points: Point[], closed: boolean): SampledContour {
  const pts = points.slice();
  if (closed && pts.length > 1) {
    const first = pts[0];
    const last = pts[pts.length - 1];
    if (dist(first, last) > 1e-4) {
      pts.push({ x: first.x, y: first.y });
    }
  }
  const cumulative = new Array<number>(pts.length).fill(0);
  let total = 0;
  for (let i = 1; i < pts.length; i++) {
    total += dist(pts[i - 1], pts[i]);
    cumulative[i] = total;
  }
  return { points: pts, cumulative, length: total, closed };
}

export function computePointsBounds(contours: SampledContour[]): Rect {
  let left = Infinity;
  let top = Infinity;
  let right = -Infinity;
  let bottom = -Infinity;
  for (const contour of contours) {
    for (const p of contour.points) {
      if (p.x < left) left = p.x;
      if (p.x > right) right = p.x;
      if (p.y < top) top = p.y;
      if (p.y > bottom) bottom = p.y;
    }
  }
  if (!Number.isFinite(left)) {
    return { left: 0, top: 0, right: 0, bottom: 0, width: 0, height: 0 };
  }
  return {
    left,
    top,
    right,
    bottom,
    width: Math.max(0.001, right - left),
    height: Math.max(0.001, bottom - top),
  };
}

/**
 * Parses normalized absolute SVG commands (M, L, Q, C, Z) into a high-resolution sampled path.
 */
export function parseVectorPath(data: string): SampledPath {
  const tokens = data.trim().split(/\s+/).filter(Boolean);
  let idx = 0;
  const num = () => parseFloat(tokens[idx++]);

  const contours: SampledContour[] = [];
  let currentPts: Point[] = [];
  let current: Point = { x: 0, y: 0 };
  let startPt: Point = { x: 0, y: 0 };

  const flushContour = (closed: boolean) => {
    if (currentPts.length > 0) {
      contours.push(buildContour(currentPts, closed));
      currentPts = [];
    }
  };

  while (idx < tokens.length) {
    const cmd = tokens[idx++];
    switch (cmd) {
      case 'M': {
        flushContour(false);
        const x = num();
        const y = num();
        current = { x, y };
        startPt = { x, y };
        currentPts = [current];
        break;
      }
      case 'L': {
        const x = num();
        const y = num();
        const next = { x, y };
        if (currentPts.length === 0) currentPts.push(current);
        currentPts.push(next);
        current = next;
        break;
      }
      case 'Q': {
        const cx = num();
        const cy = num();
        const x = num();
        const y = num();
        const p0 = current;
        const p1 = { x: cx, y: cy };
        const p2 = { x, y };
        const approxLen = dist(p0, p1) + dist(p1, p2);
        const steps = Math.max(6, Math.min(48, Math.ceil(approxLen / 3)));
        for (let s = 1; s <= steps; s++) {
          currentPts.push(evalQuad(p0, p1, p2, s / steps));
        }
        current = p2;
        break;
      }
      case 'C': {
        const c1x = num();
        const c1y = num();
        const c2x = num();
        const c2y = num();
        const x = num();
        const y = num();
        const p0 = current;
        const p1 = { x: c1x, y: c1y };
        const p2 = { x: c2x, y: c2y };
        const p3 = { x, y };
        const approxLen = dist(p0, p1) + dist(p1, p2) + dist(p2, p3);
        const steps = Math.max(8, Math.min(64, Math.ceil(approxLen / 3)));
        for (let s = 1; s <= steps; s++) {
          currentPts.push(evalCubic(p0, p1, p2, p3, s / steps));
        }
        current = p3;
        break;
      }
      case 'Z': {
        flushContour(true);
        current = { ...startPt };
        break;
      }
      default:
        throw new Error(`Unknown artwork command: ${cmd}`);
    }
  }
  flushContour(false);

  const totalLength = contours.reduce((sum, c) => sum + c.length, 0);
  const isClosed =
    contours.length === 1 &&
    (contours[0].closed ||
      (contours[0].points.length > 2 &&
        dist(contours[0].points[0], contours[0].points[contours[0].points.length - 1]) < 1.5));

  return {
    raw: data,
    contours,
    totalLength,
    isClosed,
    bounds: computePointsBounds(contours),
  };
}

/**
 * Skew a sampled path vertically by ky: x' = x, y' = y + ky * x.
 * Matches Android Matrix.setSkew(0f, ky).
 */
export function skewSampledPath(path: SampledPath, ky: number): SampledPath {
  const contours = path.contours.map((c) => {
    const pts = c.points.map((p) => ({ x: p.x, y: p.y + ky * p.x }));
    return buildContour(pts, c.closed);
  });
  const totalLength = contours.reduce((sum, c) => sum + c.length, 0);
  return {
    raw: path.raw,
    contours,
    totalLength,
    isClosed: path.isClosed,
    bounds: computePointsBounds(contours),
  };
}

/**
 * Evaluates position and unit tangent at arc-length `distance` along a SampledPath.
 */
export function getPosTanAt(
  path: SampledPath,
  distance: number,
): { x: number; y: number; tx: number; ty: number } {
  if (path.contours.length === 0) {
    return { x: 0, y: 0, tx: 1, ty: 0 };
  }
  let remaining = Math.max(0, Math.min(path.totalLength, distance));
  let contour = path.contours[path.contours.length - 1];
  for (const c of path.contours) {
    if (remaining <= c.length || c === contour) {
      contour = c;
      break;
    }
    remaining -= c.length;
  }

  const pts = contour.points;
  const cum = contour.cumulative;
  if (pts.length === 0) return { x: 0, y: 0, tx: 1, ty: 0 };
  if (pts.length === 1 || contour.length === 0) {
    return { x: pts[0].x, y: pts[0].y, tx: 1, ty: 0 };
  }

  // Binary search segment containing `remaining`
  let lo = 0;
  let hi = pts.length - 2;
  while (lo < hi) {
    const mid = (lo + hi + 1) >> 1;
    if (cum[mid] <= remaining) lo = mid;
    else hi = mid - 1;
  }

  const a = pts[lo];
  const b = pts[lo + 1];
  const segLen = cum[lo + 1] - cum[lo];
  const t = segLen > 1e-6 ? Math.max(0, Math.min(1, (remaining - cum[lo]) / segLen)) : 0;
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const mag = Math.hypot(dx, dy) || 1;
  return {
    x: a.x + dx * t,
    y: a.y + dy * t,
    tx: dx / mag,
    ty: dy / mag,
  };
}

/**
 * Returns polyline segments representing [0, distance] along a SampledPath.
 */
export function getSubPathPoints(path: SampledPath, distance: number): Point[][] {
  if (distance <= 0 || path.contours.length === 0) return [];
  let remaining = Math.min(path.totalLength, distance);
  const result: Point[][] = [];

  for (const c of path.contours) {
    if (remaining <= 0) break;
    if (remaining >= c.length) {
      result.push(c.points);
      remaining -= c.length;
      continue;
    }
    const pts = c.points;
    const cum = c.cumulative;
    const partial: Point[] = [pts[0]];
    for (let i = 1; i < pts.length; i++) {
      if (cum[i] < remaining) {
        partial.push(pts[i]);
      } else {
        const prev = pts[i - 1];
        const next = pts[i];
        const segLen = cum[i] - cum[i - 1];
        const t = segLen > 1e-6 ? (remaining - cum[i - 1]) / segLen : 0;
        partial.push({
          x: prev.x + (next.x - prev.x) * t,
          y: prev.y + (next.y - prev.y) * t,
        });
        break;
      }
    }
    result.push(partial);
    remaining = 0;
  }

  return result;
}

export interface PaintSegment {
  from: Point;
  to: Point;
  length: number;
  cumStart: number;
  cumEnd: number;
  brushWidth: number;
  connectedFromPrev: boolean;
  pocketIndex: number;
}

export interface PaintFillPlan {
  segments: PaintSegment[];
  pocketEnds: number[];
  totalLength: number;
  brushWidth: number;
}

interface Interval {
  left: number;
  right: number;
}

/**
 * Returns sorted even-odd horizontal scanline intersection pairs [left, right] for a SampledPath at y.
 */
export function scanlineIntervals(path: SampledPath, y: number): Interval[] {
  const xs: number[] = [];
  for (const contour of path.contours) {
    const pts = contour.points;
    const n = pts.length;
    for (let i = 0; i < n - 1; i++) {
      const a = pts[i];
      const b = pts[i + 1];
      if ((a.y <= y && b.y > y) || (b.y <= y && a.y > y)) {
        const t = (y - a.y) / (b.y - a.y);
        xs.push(a.x + t * (b.x - a.x));
      }
    }
  }
  if (xs.length < 2) return [];
  xs.sort((a, b) => a - b);
  const intervals: Interval[] = [];
  for (let i = 0; i + 1 < xs.length; i += 2) {
    const left = xs[i];
    const right = xs[i + 1];
    if (right - left > 1e-4) {
      intervals.push({ left, right });
    }
  }
  return intervals;
}

/**
 * Even-odd point-in-polygon check against a SampledPath.
 */
export function isPointInSampledPath(path: SampledPath, x: number, y: number): boolean {
  const b = path.bounds;
  if (x < b.left - 1e-3 || x > b.right + 1e-3 || y < b.top - 1e-3 || y > b.bottom + 1e-3) {
    return false;
  }
  let inside = false;
  for (const contour of path.contours) {
    const pts = contour.points;
    for (let i = 0; i < pts.length - 1; i++) {
      const a = pts[i];
      const c = pts[i + 1];
      if ((a.y > y) !== (c.y > y)) {
        const xIntersect = a.x + ((y - a.y) * (c.x - a.x)) / (c.y - a.y);
        if (x < xIntersect) inside = !inside;
      }
    }
  }
  return inside;
}

/**
 * Subtracts a list of cut intervals from a list of base intervals.
 */
export function subtractIntervals(base: Interval[], cuts: Interval[]): Interval[] {
  let current = base;
  for (const cut of cuts) {
    if (cut.right <= cut.left) continue;
    const next: Interval[] = [];
    for (const seg of current) {
      if (cut.right <= seg.left || cut.left >= seg.right) {
        next.push(seg);
      } else {
        if (cut.left > seg.left) {
          next.push({ left: seg.left, right: cut.left });
        }
        if (cut.right < seg.right) {
          next.push({ left: cut.right, right: seg.right });
        }
      }
    }
    current = next;
    if (current.length === 0) break;
  }
  return current;
}

function unskewPoint(x: number, ySkewed: number, tilt: number): Point {
  return { x, y: ySkewed + x * tilt };
}

interface RowSpan {
  row: number;
  y: number;
  left: number;
  right: number;
}

/**
 * Builds an inside-path crayon coloring plan for `region` in board coordinates:
 * 1. Scans the skewed region using exact even-odd polygon intersections (never spanning concave gaps).
 * 2. Subtracts all upper occluding regions rendered on top of this region so the pencil never wastes
 *    strokes over covered areas.
 * 3. Insets each visible span strictly inside the region boundary.
 * 4. Groups vertically connected spans into monotone pockets so concave/split shapes color one
 *    contiguous area smoothly before lifting cleanly to the next pocket.
 */
export function buildPaintPlan(
  region: SampledPath,
  occluders: SampledPath[] = [],
  tilt: number = FILL_TILT,
): PaintFillPlan {
  const skewed = skewSampledPath(region, -tilt);
  const skewedOccluders = occluders.map((o) => skewSampledPath(o, -tilt));
  const bounds = skewed.bounds;

  const targetStep = 10.5;
  const rowCount = Math.max(3, Math.ceil(bounds.height / targetStep));
  const step = bounds.height / rowCount;
  const brushWidth = Math.max(11, step * 1.75);

  const rowSpans: RowSpan[][] = [];

  for (let r = 0; r < rowCount; r++) {
    const y = bounds.top + (r + 0.5) * step;
    const rawSpans = scanlineIntervals(skewed, y);
    if (rawSpans.length === 0) {
      rowSpans.push([]);
      continue;
    }

    // Collect cuts from upper occluding regions (shrunk by 1.2px so seams fill cleanly without gaps)
    const cuts: Interval[] = [];
    for (const occ of skewedOccluders) {
      if (y < occ.bounds.top || y > occ.bounds.bottom) continue;
      const occSpans = scanlineIntervals(occ, y);
      for (const s of occSpans) {
        const shrink = Math.min(1.2, (s.right - s.left) * 0.15);
        if (s.right - shrink > s.left + shrink) {
          cuts.push({ left: s.left + shrink, right: s.right - shrink });
        }
      }
    }

    const visible = cuts.length > 0 ? subtractIntervals(rawSpans, cuts) : rawSpans;
    const valid: RowSpan[] = [];
    for (const span of visible) {
      const width = span.right - span.left;
      if (width < 1.2) continue;
      // Inset endpoints strictly inside the visible span so the crayon tip never crosses outside
      const inset = Math.min(2.2, width * 0.25);
      const left = span.left + inset;
      const right = span.right - inset;
      if (right >= left) {
        valid.push({ row: r, y, left, right });
      }
    }
    rowSpans.push(valid);
  }

  // Group vertically overlapping spans into connected pockets
  interface Pocket {
    spans: RowSpan[];
    lastRow: number;
    lastLeft: number;
    lastRight: number;
  }

  const allPockets: Pocket[] = [];
  let activePockets: Pocket[] = [];

  for (let r = 0; r < rowSpans.length; r++) {
    const spans = rowSpans[r];
    const nextActive: Pocket[] = [];
    const usedPockets = new Set<Pocket>();

    for (const span of spans) {
      let bestPocket: Pocket | null = null;
      let bestOverlap = 0;

      for (const pocket of activePockets) {
        if (usedPockets.has(pocket) || pocket.lastRow !== r - 1) continue;
        const overlap =
          Math.min(span.right, pocket.lastRight) - Math.max(span.left, pocket.lastLeft);
        if (overlap > -2 && overlap >= bestOverlap) {
          // Also verify midpoint between previous row and current row stays inside the region
          const midX =
            (Math.max(span.left, pocket.lastLeft) + Math.min(span.right, pocket.lastRight)) / 2;
          const prevSpan = pocket.spans[pocket.spans.length - 1];
          const midY = (span.y + prevSpan.y) / 2;
          const midBoard = unskewPoint(midX, midY, tilt);
          if (isPointInSampledPath(region, midBoard.x, midBoard.y)) {
            bestOverlap = overlap;
            bestPocket = pocket;
          }
        }
      }

      if (bestPocket) {
        usedPockets.add(bestPocket);
        bestPocket.spans.push(span);
        bestPocket.lastRow = r;
        bestPocket.lastLeft = span.left;
        bestPocket.lastRight = span.right;
        nextActive.push(bestPocket);
      } else {
        const created: Pocket = {
          spans: [span],
          lastRow: r,
          lastLeft: span.left,
          lastRight: span.right,
        };
        allPockets.push(created);
        nextActive.push(created);
      }
    }

    activePockets = nextActive;
  }

  // Order pockets top-to-bottom, then left-to-right
  allPockets.sort((a, b) => {
    const a0 = a.spans[0];
    const b0 = b.spans[0];
    if (a0.row !== b0.row) return a0.row - b0.row;
    return a0.left - b0.left;
  });

  const segments: PaintSegment[] = [];
  const pocketEnds: number[] = [];
  let cum = 0;

  const pushSeg = (from: Point, to: Point, connectedFromPrev: boolean, pocketIndex: number) => {
    const length = Math.max(0.5, dist(from, to));
    segments.push({
      from,
      to,
      length,
      cumStart: cum,
      cumEnd: cum + length,
      brushWidth,
      connectedFromPrev,
      pocketIndex,
    });
    cum += length;
  };

  allPockets.forEach((pocket, pocketIndex) => {
    let prevEndBoard: Point | null = null;

    pocket.spans.forEach((span, idx) => {
      const forward = idx % 2 === 0;
      const startX = forward ? span.left : span.right;
      const endX = forward ? span.right : span.left;
      const startBoard = unskewPoint(startX, span.y, tilt);
      const endBoard = unskewPoint(endX, span.y, tilt);

      let connected = false;
      if (prevEndBoard) {
        // Connect consecutive rows inside the pocket ONLY if the entire turn stays inside the region
        // and does not cross through an occluder
        const m1 = {
          x: prevEndBoard.x * 0.7 + startBoard.x * 0.3,
          y: prevEndBoard.y * 0.7 + startBoard.y * 0.3,
        };
        const m2 = {
          x: (prevEndBoard.x + startBoard.x) * 0.5,
          y: (prevEndBoard.y + startBoard.y) * 0.5,
        };
        const m3 = {
          x: prevEndBoard.x * 0.3 + startBoard.x * 0.7,
          y: prevEndBoard.y * 0.3 + startBoard.y * 0.7,
        };
        const turnInside =
          dist(prevEndBoard, startBoard) <= step * 2.4 &&
          isPointInSampledPath(region, m1.x, m1.y) &&
          isPointInSampledPath(region, m2.x, m2.y) &&
          isPointInSampledPath(region, m3.x, m3.y) &&
          !occluders.some(
            (occ) =>
              isPointInSampledPath(occ, m1.x, m1.y) ||
              isPointInSampledPath(occ, m2.x, m2.y) ||
              isPointInSampledPath(occ, m3.x, m3.y),
          );

        if (turnInside) {
          pushSeg(prevEndBoard, startBoard, true, pocketIndex);
          connected = true;
        }
      }

      pushSeg(startBoard, endBoard, connected, pocketIndex);
      prevEndBoard = endBoard;
    });

    pocketEnds.push(cum);
  });

  // Fallback for degenerate / tiny completely occluded regions: single center dot inside region
  if (segments.length === 0) {
    const midY = bounds.top + bounds.height * 0.5;
    const raw = scanlineIntervals(skewed, midY);
    const pt =
      raw.length > 0
        ? unskewPoint((raw[0].left + raw[0].right) * 0.5, midY, tilt)
        : {
            x: region.bounds.left + region.bounds.width * 0.5,
            y: region.bounds.top + region.bounds.height * 0.5,
          };
    pushSeg(pt, { x: pt.x + 0.5, y: pt.y }, false, 0);
    pocketEnds.push(cum);
  }

  return {
    segments,
    pocketEnds,
    totalLength: Math.max(0.5, cum),
    brushWidth,
  };
}

/**
 * Evaluates board-space crayon tip position at physical arc-length `distance` along a PaintFillPlan.
 */
export function samplePaintPlan(plan: PaintFillPlan, distance: number): Point {
  const segs = plan.segments;
  if (segs.length === 0) return { x: 0, y: 0 };
  if (distance <= 0) return { ...segs[0].from };
  if (distance >= plan.totalLength) return { ...segs[segs.length - 1].to };

  let lo = 0;
  let hi = segs.length - 1;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (segs[mid].cumEnd < distance) lo = mid + 1;
    else hi = mid;
  }
  const seg = segs[lo];
  const t = seg.length > 1e-6 ? Math.max(0, Math.min(1, (distance - seg.cumStart) / seg.length)) : 0;
  return {
    x: seg.from.x + (seg.to.x - seg.from.x) * t,
    y: seg.from.y + (seg.to.y - seg.from.y) * t,
  };
}

/**
 * Returns the cumulative end distance of the pocket containing `distance`.
 */
export function currentPocketEnd(plan: PaintFillPlan, distance: number): number {
  for (const end of plan.pocketEnds) {
    if (distance < end - 1e-4) return end;
  }
  return plan.totalLength;
}

/**
 * Legacy-compatible lane helper retained for tests/utilities.
 */
export function computePaintLanes(skewedPath: SampledPath): Lane[] {
  const bounds = skewedPath.bounds;
  const count = Math.max(1, Math.ceil(bounds.height / 18));
  const lanes: Lane[] = [];

  for (let row = 0; row < count; row++) {
    const y = bounds.top + ((row + 0.5) * bounds.height) / count;
    const spans = scanlineIntervals(skewedPath, y);
    if (spans.length > 0) {
      const first = spans[0];
      const last = spans[spans.length - 1];
      lanes.push({ left: first.left, right: last.right });
    } else {
      lanes.push({ left: bounds.left, right: bounds.right });
    }
  }

  return lanes;
}

export class FillDistance {
  private readonly ends: number[];
  private readonly lastRow: number;

  constructor(rows: Lane[], step: number, tilt: number) {
    this.ends = new Array<number>(rows.length * 2).fill(0);
    this.lastRow = rows.length - 1;

    rows.forEach((lane, row) => {
      const width = Math.max(0.001, lane.right - lane.left);
      const sweepEnd = row * 2 + 1;
      this.ends[sweepEnd] = this.ends[sweepEnd - 1] + Math.hypot(width, width * tilt);
      if (row < this.lastRow) {
        const next = rows[row + 1];
        const dx = row % 2 === 0 ? next.right - lane.right : next.left - lane.left;
        this.ends[sweepEnd + 1] = this.ends[sweepEnd] + Math.hypot(dx, step + dx * tilt);
      }
    });
  }

  get length(): number {
    return this.ends[this.ends.length - 1] || 0.001;
  }

  at(progress: number): number {
    const clamped = Math.max(0, Math.min(1, progress));
    const location = clamped * (this.lastRow + 1);
    const row = Math.min(Math.floor(location), this.lastRow);
    const local = location - row;
    const sweepEnd = row === this.lastRow ? 1 : SWEEP_END;
    const segment = row * 2 + (local <= sweepEnd ? 0 : 1);
    const fraction = local <= sweepEnd ? local / sweepEnd : (local - sweepEnd) / (1 - sweepEnd);
    return this.ends[segment] + (this.ends[segment + 1] - this.ends[segment]) * fraction;
  }

  progressAt(distance: number): number {
    if (distance >= this.length) return 1;
    if (distance <= 0) return 0;
    let next = 0;
    while (next + 1 < this.ends.length - 1 && distance >= this.ends[next + 1]) {
      next++;
    }
    const segSpan = this.ends[next + 1] - this.ends[next];
    const along = segSpan > 1e-6 ? (distance - this.ends[next]) / segSpan : 0;
    const rowIdx = Math.floor(next / 2);
    let position: number;
    if (rowIdx === this.lastRow) {
      position = along;
    } else if (next % 2 === 0) {
      position = along * SWEEP_END;
    } else {
      position = SWEEP_END + along * (1 - SWEEP_END);
    }
    return Math.max(0, Math.min(1, (rowIdx + position) / (this.lastRow + 1)));
  }
}

export function zigzagPoint(rows: Lane[], bounds: Rect, progress: number): Point {
  const lastIndex = rows.length - 1;
  const row = Math.max(0, Math.min(Math.floor(progress), lastIndex));
  const lane = rows[row];
  const forward = row % 2 === 0;
  const local = progress - row;
  const sweep = row === lastIndex ? 1 : SWEEP_END;
  const across = Math.min(1, Math.max(0, local / sweep));
  const fraction = forward ? across : 1 - across;
  const step = bounds.height / rows.length;
  let x = lane.left + (lane.right - lane.left) * fraction;
  let y = bounds.top + (row + 0.5) * step;

  if (local > sweep && row < lastIndex) {
    const turn = (local - sweep) / (1 - sweep);
    const next = rows[row + 1];
    x += ((forward ? next.right : next.left) - x) * turn;
    y += step * turn;
  }

  return { x, y };
}

/**
 * Re-orients a closed loop stroke so the child can enter anywhere on the rim
 * and trace in either clockwise or counterclockwise direction (e.g. digit "0" in "10").
 */
export function orientClosedLoop(
  path: SampledPath,
  boardStartX: number,
  boardStartY: number,
  boardX: number,
  boardY: number,
  followRadius: number,
): SampledPath | null {
  if (!path.isClosed || path.totalLength <= 0) return null;
  const length = path.totalLength;
  const count = Math.max(12, Math.ceil(length / 2));

  let closest = 0;
  let bestError = Infinity;
  for (let i = 0; i < count; i++) {
    const pt = getPosTanAt(path, (length * i) / count);
    const sep = Math.hypot(pt.x - boardStartX, pt.y - boardStartY);
    if (sep < bestError) {
      bestError = sep;
      closest = i;
    }
  }
  if (bestError > followRadius) return null;

  const atClosest = getPosTanAt(path, (length * closest) / count);
  const dot = (boardX - boardStartX) * atClosest.tx + (boardY - boardStartY) * atClosest.ty;
  const direction = dot >= 0 ? 1 : -1;

  const pts: Point[] = [];
  for (let i = 0; i < count; i++) {
    const sample = (closest + direction * i + count) % count;
    const p = getPosTanAt(path, (length * sample) / count);
    pts.push({ x: p.x, y: p.y });
  }
  const contour = buildContour(pts, true);
  const rawParts = contour.points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${p.x.toFixed(2)} ${p.y.toFixed(2)}`);
  rawParts.push('Z');
  return {
    raw: rawParts.join(' '),
    contours: [contour],
    totalLength: contour.length,
    isClosed: true,
    bounds: computePointsBounds([contour]),
  };
}
