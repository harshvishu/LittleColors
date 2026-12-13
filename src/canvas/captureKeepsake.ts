import { LearningLesson } from '../data/catalog';
import {
  buildShareFilename,
  formatKeepsakeTimestamp,
  GalleryItem,
  GalleryModeTag,
} from '../utils/galleryLogic';
import { drawPictureIllustration } from './drawArtwork';

export interface KeepsakeCaptureOptions {
  id?: string;
  title: string;
  modeTag: GalleryModeTag;
  modeLabel: string;
  darkMode: boolean;
  autoSaved: boolean;
  canvas?: HTMLCanvasElement | null;
  revealLesson?: LearningLesson | null;
}

function drawRoundedRectPath(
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

function drawLessonRevealIntoBox(
  ctx: CanvasRenderingContext2D,
  lesson: LearningLesson,
  x: number,
  y: number,
  w: number,
  h: number,
  darkMode: boolean,
): void {
  const count = Math.max(1, lesson.count);
  const columns = count <= 1 ? 1 : count <= 4 ? 2 : count <= 6 ? 3 : count <= 8 ? 4 : 5;
  const rows = Math.ceil(count / columns);
  const pad = 28;
  const captionH = 74;
  const availW = w - pad * 2;
  const availH = h - pad * 2 - captionH;
  const cellW = availW / columns;
  const cellH = availH / rows;
  const tileSize = Math.min(cellW, cellH) * 0.9;

  for (let i = 0; i < count; i++) {
    const col = i % columns;
    const row = Math.floor(i / columns);
    const itemsInRow = row === rows - 1 ? count - row * columns : columns;
    const rowStartX = x + pad + (availW - itemsInRow * cellW) / 2;
    const cx = rowStartX + col * cellW + cellW / 2;
    const cy = y + pad + row * cellH + cellH / 2;
    const scale = Math.min(tileSize / 320, tileSize / 300);

    ctx.save();
    ctx.translate(cx - 160 * scale, cy - 150 * scale);
    ctx.scale(scale, scale);
    drawPictureIllustration(ctx, lesson.illustration, lesson.illustration.previewColors, darkMode);
    ctx.restore();
  }

  // Reveal caption
  ctx.save();
  ctx.font = '800 42px Nunito, ui-rounded, system-ui, sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = darkMode ? '#f3f5f7' : '#18243a';
  ctx.fillText(lesson.revealCaption, x + w / 2, y + h - captionH / 2 - 4);
  ctx.restore();
}

/**
 * Renders a framed, memorable PNG keepsake card with the artwork, title, mode,
 * and a charming timestamp at the bottom.
 */
export function renderKeepsakeItem(options: KeepsakeCaptureOptions): GalleryItem | null {
  const now = Date.now();
  const timestampLabel = formatKeepsakeTimestamp(new Date(now));
  const dark = options.darkMode;

  const outW = 1080;
  const outH = 960;
  const out = document.createElement('canvas');
  out.width = outW;
  out.height = outH;
  const ctx = out.getContext('2d');
  if (!ctx) return null;

  ctx.fillStyle = dark ? '#121b2b' : '#f6f5ef';
  ctx.fillRect(0, 0, outW, outH);

  // Framed outer keepsake card
  const framePad = 36;
  const cardX = framePad;
  const cardY = framePad;
  const cardW = outW - framePad * 2;
  const cardH = outH - framePad * 2;

  ctx.save();
  drawRoundedRectPath(ctx, cardX, cardY, cardW, cardH, 40);
  ctx.fillStyle = dark ? '#1d2a3d' : '#fffefa';
  ctx.fill();
  ctx.lineWidth = 4;
  ctx.strokeStyle = dark ? '#3b4a60' : '#d9e0e8';
  ctx.stroke();
  ctx.restore();

  // Inner artwork stage
  const artPad = 24;
  const footerH = 112;
  const artX = cardX + artPad;
  const artY = cardY + artPad;
  const artW = cardW - artPad * 2;
  const artH = cardH - artPad * 2 - footerH;

  ctx.save();
  drawRoundedRectPath(ctx, artX, artY, artW, artH, 28);
  ctx.fillStyle = dark ? '#263348' : '#fffefa';
  ctx.fill();
  ctx.clip();

  if (options.revealLesson) {
    drawLessonRevealIntoBox(ctx, options.revealLesson, artX, artY, artW, artH, dark);
  } else if (options.canvas && options.canvas.width > 0 && options.canvas.height > 0) {
    const srcW = options.canvas.width;
    const srcH = options.canvas.height;
    const scale = Math.min((artW - 24) / srcW, (artH - 24) / srcH);
    const drawW = srcW * scale;
    const drawH = srcH * scale;
    const dx = artX + (artW - drawW) / 2;
    const dy = artY + (artH - drawH) / 2;
    ctx.drawImage(options.canvas, dx, dy, drawW, drawH);
  }
  ctx.restore();

  // Subtle divider above footer
  const footerY = artY + artH + 16;
  ctx.beginPath();
  ctx.moveTo(cardX + 32, footerY);
  ctx.lineTo(cardX + cardW - 32, footerY);
  ctx.lineWidth = 2;
  ctx.strokeStyle = dark ? '#2e3b50' : '#e8edf1';
  ctx.stroke();

  // Footer: title and mode on the left, brand and timestamp on the right
  const textCenterY = footerY + (cardY + cardH - footerY) / 2;

  // Little colorful emblem dots on bottom-left
  const emblemX = cardX + 54;
  const emblemDots: readonly [number, number, number, string][] = [
    [-7, -6, 6, '#fa7481'],
    [7, -6, 5.5, '#ffbf46'],
    [-6, 7, 5.5, '#58ca94'],
    [7, 7, 6, '#58bcf2'],
  ];
  for (const [dx, dy, r, c] of emblemDots) {
    ctx.beginPath();
    ctx.arc(emblemX + dx, textCenterY + dy, r, 0, Math.PI * 2);
    ctx.fillStyle = c;
    ctx.fill();
  }

  // Title & mode label
  ctx.textAlign = 'left';
  ctx.textBaseline = 'alphabetic';
  ctx.font = '800 32px Nunito, ui-rounded, system-ui, sans-serif';
  ctx.fillStyle = dark ? '#f3f5f7' : '#18243a';
  ctx.fillText(options.title, cardX + 86, textCenterY - 2);

  ctx.font = '700 20px Nunito, ui-rounded, system-ui, sans-serif';
  ctx.fillStyle = dark ? '#a9b8ff' : '#2d4fce';
  ctx.fillText(options.modeLabel, cardX + 86, textCenterY + 26);

  // Right side: Little Colors + Timestamp
  ctx.textAlign = 'right';
  ctx.font = '800 21px Nunito, ui-rounded, system-ui, sans-serif';
  ctx.fillStyle = dark ? 'rgba(243, 245, 247, 0.85)' : 'rgba(24, 36, 58, 0.82)';
  ctx.fillText('Little Colors', cardX + cardW - 38, textCenterY - 3);

  ctx.font = '700 18px Nunito, ui-rounded, system-ui, sans-serif';
  ctx.fillStyle = dark ? 'rgba(243, 245, 247, 0.62)' : 'rgba(24, 36, 58, 0.62)';
  ctx.fillText(timestampLabel, cardX + cardW - 38, textCenterY + 25);

  const dataUrl = out.toDataURL('image/png');
  return {
    id: options.id ?? `lc-${now}-${Math.random().toString(36).slice(2, 7)}`,
    title: options.title,
    modeTag: options.modeTag,
    modeLabel: options.modeLabel,
    createdAt: now,
    updatedAt: now,
    timestampLabel,
    darkMode: dark,
    dataUrl,
    autoSaved: options.autoSaved,
  };
}

function dataUrlToBlob(dataUrl: string): Blob {
  const [header, base64] = dataUrl.split(',');
  const mime = /data:([^;]+);/.exec(header)?.[1] ?? 'image/png';
  const binary = atob(base64 ?? '');
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return new Blob([bytes], { type: mime });
}

export function downloadKeepsakePng(item: Pick<GalleryItem, 'dataUrl' | 'title' | 'createdAt'>): void {
  const filename = buildShareFilename(item.title, item.createdAt);
  const link = document.createElement('a');
  link.href = item.dataUrl;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
}

export async function shareOrDownloadKeepsake(
  item: Pick<GalleryItem, 'dataUrl' | 'title' | 'createdAt' | 'timestampLabel'>,
): Promise<'shared' | 'downloaded' | 'cancelled'> {
  const filename = buildShareFilename(item.title, item.createdAt);
  try {
    const blob = dataUrlToBlob(item.dataUrl);
    const file = new File([blob], filename, { type: 'image/png' });
    const nav = navigator as Navigator & {
      canShare?: (data: ShareData) => boolean;
    };
    if (typeof nav.share === 'function' && (!nav.canShare || nav.canShare({ files: [file] }))) {
      await nav.share({
        title: `${item.title} — Little Colors`,
        text: `Colored "${item.title}" in Little Colors (${item.timestampLabel})`,
        files: [file],
      });
      return 'shared';
    }
  } catch (err) {
    if (err instanceof DOMException && err.name === 'AbortError') {
      return 'cancelled';
    }
    // Fall through to PNG download if Web Share isn't permitted
  }

  downloadKeepsakePng(item);
  return 'downloaded';
}
