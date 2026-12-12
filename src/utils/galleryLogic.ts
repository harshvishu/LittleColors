export type GalleryModeTag = 'assisted' | 'follow' | 'freehand' | 'abc' | 'numbers';

export type GalleryFilter = 'all' | 'coloring' | 'freehand' | 'learning';

export interface GalleryItem {
  id: string;
  title: string;
  modeTag: GalleryModeTag;
  modeLabel: string;
  createdAt: number;
  updatedAt: number;
  timestampLabel: string;
  darkMode: boolean;
  dataUrl: string;
  autoSaved: boolean;
}

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/**
 * Formats a compact, memorable keepsake timestamp like "Dec 12, 2026 · 3:36 PM".
 */
export function formatKeepsakeTimestamp(date: Date): string {
  const month = MONTHS[date.getMonth()] ?? 'Jan';
  const day = date.getDate();
  const year = date.getFullYear();
  let hours = date.getHours();
  const minutes = String(date.getMinutes()).padStart(2, '0');
  const meridiem = hours >= 12 ? 'PM' : 'AM';
  hours = hours % 12 || 12;
  return `${month} ${day}, ${year} · ${hours}:${minutes} ${meridiem}`;
}

/**
 * Generates a clean, filesystem-safe filename for downloading/sharing keepsakes.
 */
export function buildShareFilename(title: string, timestampMs: number): string {
  const safeTitle =
    title
      .trim()
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '-')
      .replace(/^-+|-+$/g, '') || 'drawing';
  const d = new Date(timestampMs);
  const yyyy = d.getFullYear();
  const mm = String(d.getMonth() + 1).padStart(2, '0');
  const dd = String(d.getDate()).padStart(2, '0');
  const hh = String(d.getHours()).padStart(2, '0');
  const min = String(d.getMinutes()).padStart(2, '0');
  return `little-colors-${safeTitle}-${yyyy}${mm}${dd}-${hh}${min}.png`;
}

export function sortGalleryItemsNewestFirst(items: readonly GalleryItem[]): GalleryItem[] {
  return [...items].sort((a, b) => b.updatedAt - a.updatedAt || b.createdAt - a.createdAt);
}

export function filterGalleryItems(
  items: readonly GalleryItem[],
  filter: GalleryFilter,
): GalleryItem[] {
  const sorted = sortGalleryItemsNewestFirst(items);
  if (filter === 'all') return sorted;
  if (filter === 'freehand') {
    return sorted.filter((item) => item.modeTag === 'freehand');
  }
  if (filter === 'coloring') {
    return sorted.filter((item) => item.modeTag === 'assisted' || item.modeTag === 'follow');
  }
  return sorted.filter((item) => item.modeTag === 'abc' || item.modeTag === 'numbers');
}
