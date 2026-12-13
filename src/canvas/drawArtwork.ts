import { Picture } from '../data/catalog';
import { DARK_INK_HEX, DEFAULT_PALETTE, INK_HEX } from '../utils/pathMath';

const path2DCache = new Map<string, Path2D>();

export function getPath2D(raw: string): Path2D {
  let cached = path2DCache.get(raw);
  if (!cached) {
    cached = new Path2D(raw);
    path2DCache.set(raw, cached);
  }
  return cached;
}

let sparklePath: Path2D | null = null;
function getSparklePath(): Path2D {
  if (!sparklePath) {
    sparklePath = new Path2D(
      'M 0 -9 Q 1 -1 7 0 Q 1 1 0 9 Q -1 1 -7 0 Q -1 -1 0 -9 Z',
    );
  }
  return sparklePath;
}

let woodPath: Path2D | null = null;
let nibPath: Path2D | null = null;
function getWoodPath(): Path2D {
  if (!woodPath) woodPath = new Path2D('M 0 0 L 9 -4.8 L 9 4.8 Z');
  return woodPath;
}
function getNibPath(): Path2D {
  if (!nibPath) nibPath = new Path2D('M 0 0 L 3.6 -2 L 3.6 2 Z');
  return nibPath;
}

let handPath: Path2D | null = null;
function getHandPath(): Path2D {
  if (!handPath) {
    handPath = new Path2D(
      'M -4 14 L -4 1 C -4 -4 3 -5 4 0 L 6 12 Q 9 7 13 12 Q 17 9 20 15 Q 27 13 27 20 L 26 32 Q 24 43 13 42 Q 7 42 2 36 L -10 23 C -15 17 -10 13 -6 17 L -3 20 Z',
    );
  }
  return handPath;
}

export function drawPictureMarks(ctx: CanvasRenderingContext2D, picture: Picture): void {
  for (const mark of picture.marks) {
    ctx.fillStyle = mark.color;
    ctx.fill(getPath2D(mark.path.raw));
  }
}

export function drawPictureIllustration(
  ctx: CanvasRenderingContext2D,
  picture: Picture,
  colors: string[] = picture.previewColors,
  darkMode = false,
): void {
  picture.regions.forEach((region, i) => {
    ctx.fillStyle = colors[i] ?? picture.previewColors[i] ?? (darkMode ? '#263348' : '#ffffff');
    ctx.fill(getPath2D(region.raw));
  });
  drawPictureMarks(ctx, picture);
  ctx.strokeStyle = darkMode ? DARK_INK_HEX : INK_HEX;
  ctx.lineWidth = 4.8;
  ctx.lineJoin = 'round';
  ctx.lineCap = 'round';
  for (const outline of picture.outlines) {
    ctx.stroke(getPath2D(outline.raw));
  }
}

function drawRoundedRect(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  w: number,
  h: number,
  r: number,
): void {
  const radius = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + radius, y);
  ctx.arcTo(x + w, y, x + w, y + h, radius);
  ctx.arcTo(x + w, y + h, x, y + h, radius);
  ctx.arcTo(x, y + h, x, y, radius);
  ctx.arcTo(x, y, x + w, y, radius);
  ctx.closePath();
}

export function drawCrayon(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  color: string,
  variantIndex: number,
): void {
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate((-48 * Math.PI) / 180);

  // Outer dark casing
  ctx.fillStyle = INK_HEX;
  drawRoundedRect(ctx, 7, -5.8, 36, 11.6, 3);
  ctx.fill();

  // Inner colored body
  ctx.fillStyle = color;
  drawRoundedRect(ctx, 8, -4.8, 34, 9.6, 2);
  ctx.fill();

  // Wooden cone + colored nib
  ctx.fillStyle = '#ffdea9';
  ctx.fill(getWoodPath());
  ctx.fillStyle = color;
  ctx.fill(getNibPath());

  // White collar stripe
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(13, -4.7, 2, 9.4);

  const variant = ((variantIndex % 3) + 3) % 3;
  if (variant === 0) {
    // Candy stripes
    ctx.strokeStyle = '#ffffff';
    ctx.lineWidth = 2;
    ctx.lineCap = 'round';
    for (let sx = 19; sx <= 36; sx += 7) {
      ctx.beginPath();
      ctx.moveTo(sx, 4);
      ctx.lineTo(sx + 4, -4);
      ctx.stroke();
    }
  } else if (variant === 1) {
    // Star wand
    ctx.fillStyle = '#ffffff';
    for (let sx = 21; sx <= 35; sx += 14) {
      ctx.save();
      ctx.translate(sx, 0);
      ctx.scale(0.37, 0.43);
      ctx.fill(getSparklePath());
      ctx.restore();
    }
    ctx.fillStyle = '#ffce55';
    ctx.beginPath();
    ctx.arc(42, 0, 5, 0, Math.PI * 2);
    ctx.fill();
  } else {
    // Caterpillar pencil
    for (let i = 0; i <= 3; i++) {
      ctx.fillStyle = DEFAULT_PALETTE[(i + 2) % DEFAULT_PALETTE.length][1];
      ctx.beginPath();
      ctx.arc(19 + i * 7, 0, 5.5, 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.fillStyle = INK_HEX;
    ctx.beginPath();
    ctx.arc(40, -2, 1, 0, Math.PI * 2);
    ctx.fill();
  }

  ctx.restore();
}

export const ERASER_BRUSH_DIAMETER = 19;

/**
 * Draws a clear circular eraser brush outline centered at (x, y) plus an angled
 * two-tone storybook rubber eraser so children can always see where they are erasing.
 */
export function drawEraser(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  active: boolean,
  darkMode = false,
): void {
  const radius = ERASER_BRUSH_DIAMETER / 2;

  ctx.save();
  ctx.translate(x, y);

  // 1. Crisp circular eraser footprint outline (visible on both light and dark surfaces)
  ctx.beginPath();
  ctx.arc(0, 0, radius, 0, Math.PI * 2);
  ctx.fillStyle = active
    ? 'rgba(255, 155, 179, 0.24)'
    : darkMode
      ? 'rgba(240, 235, 248, 0.14)'
      : 'rgba(48, 41, 64, 0.08)';
  ctx.fill();

  // Outer contrast halo so the outline pops against dark fills AND white paper
  ctx.lineWidth = 2.6;
  ctx.strokeStyle = darkMode ? 'rgba(18, 27, 43, 0.85)' : 'rgba(255, 255, 255, 0.9)';
  ctx.setLineDash([]);
  ctx.stroke();

  // Inner dashed (hover) or solid pink-ink (active) outline
  ctx.beginPath();
  ctx.arc(0, 0, radius, 0, Math.PI * 2);
  ctx.lineWidth = 1.6;
  ctx.strokeStyle = active ? darkMode ? '#8da2ff' : '#3457e8' : darkMode ? DARK_INK_HEX : INK_HEX;
  ctx.setLineDash(active ? [] : [3.2, 2.4]);
  ctx.stroke();
  ctx.setLineDash([]);

  // 2. Angled storybook two-tone rubber eraser anchored to the top-right edge of the tip
  ctx.rotate((active ? -40 : -46) * (Math.PI / 180));
  ctx.translate(radius * 0.55, 0);

  // Outer ink casing
  ctx.fillStyle = INK_HEX;
  drawRoundedRect(ctx, -1, -7.8, 30, 15.6, 4.4);
  ctx.fill();

  // Pink rubber erasing end
  ctx.fillStyle = '#ff9bb3';
  drawRoundedRect(ctx, 0.6, -6.2, 11.8, 12.4, 3.2);
  ctx.fill();

  // Glossy rubber highlight
  ctx.fillStyle = '#ffd6e0';
  drawRoundedRect(ctx, 2.2, -4.6, 8.2, 2.6, 1.3);
  ctx.fill();

  // Crisp white paper collar band
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(11.4, -6.2, 2.6, 12.4);

  // Sky-blue paper sleeve
  ctx.fillStyle = '#63bef7';
  drawRoundedRect(ctx, 13.6, -6.2, 13.8, 12.4, 3);
  ctx.fill();

  // Sleeve glossy highlight
  ctx.fillStyle = '#aee0ff';
  drawRoundedRect(ctx, 15.5, -4.5, 9.6, 2.4, 1.2);
  ctx.fill();

  // Tiny white star on the sleeve matching the SVG asset
  ctx.save();
  ctx.translate(20.6, 1.4);
  ctx.scale(0.32, 0.32);
  ctx.fillStyle = '#ffffff';
  ctx.fill(getSparklePath());
  ctx.restore();

  ctx.restore();
}

export function drawCompletionSparkles(ctx: CanvasRenderingContext2D, pageIndex: number): void {
  const positions: readonly [number, number][] = [
    [45, 105],
    [59, 86],
    [260, 175],
    [274, 193],
  ];
  positions.forEach(([sx, sy], i) => {
    ctx.save();
    ctx.translate(sx, sy);
    const size = i % 2 === 0 ? 1.15 : 0.55;
    ctx.scale(size, size);
    ctx.fillStyle = DEFAULT_PALETTE[(pageIndex + i) % DEFAULT_PALETTE.length][1];
    ctx.fill(getSparklePath());
    ctx.restore();
  });
}

export function drawFingerHand(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  t: number,
  scale = 1,
): void {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(scale, scale);

  // Expanding touch ring
  ctx.strokeStyle = 'rgba(110, 85, 153, 0.6)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(0, 0, 8 + 5 * t, 0, Math.PI * 2);
  ctx.stroke();

  // Hand outline + peach fill
  const hand = getHandPath();
  ctx.strokeStyle = INK_HEX;
  ctx.lineWidth = 3.5;
  ctx.lineJoin = 'round';
  ctx.lineCap = 'round';
  ctx.stroke(hand);
  ctx.fillStyle = '#ffd4ad';
  ctx.fill(hand);

  ctx.restore();
}
