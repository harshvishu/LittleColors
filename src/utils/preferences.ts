export enum DrawMode {
  ASSISTED = 'ASSISTED',
  FOLLOW = 'FOLLOW',
  FREEHAND = 'FREEHAND',
}

export enum LearningBookId {
  ABC = 'abc',
  NUMBERS = 'numbers',
}

export interface PlayPreferences {
  sounds: boolean;
  music: boolean;
  darkMode: boolean;
  autoSaveGallery: boolean;
  mode: DrawMode;
  page: number;
  learningSelected: boolean;
  learningBook: LearningBookId;
  learningAbcLesson: number;
  learningNumbersLesson: number;
  learningFollow: boolean;
}

export const DEFAULT_PREFERENCES: PlayPreferences = {
  sounds: true,
  music: true,
  darkMode: false,
  autoSaveGallery: true,
  mode: DrawMode.ASSISTED,
  page: 0,
  learningSelected: false,
  learningBook: LearningBookId.ABC,
  learningAbcLesson: 0,
  learningNumbersLesson: 0,
  learningFollow: false,
};

const STORAGE_KEY = 'littlecolors.play';

export function parseStoredPreferences(
  raw: Record<string, unknown> | null | undefined,
  totalPages: number,
): PlayPreferences {
  if (!raw || typeof raw !== 'object') {
    return { ...DEFAULT_PREFERENCES };
  }

  // Preserve legacy `free` preference fallback from PlayActivity.kt
  const legacyMode = raw.free === true ? DrawMode.FREEHAND : DrawMode.ASSISTED;
  const rawMode = raw.mode;
  const mode =
    rawMode === DrawMode.ASSISTED || rawMode === DrawMode.FOLLOW || rawMode === DrawMode.FREEHAND
      ? rawMode
      : legacyMode;

  const clamp = (value: unknown, max: number) => {
    const n = typeof value === 'number' && Number.isFinite(value) ? Math.floor(value) : 0;
    return Math.max(0, Math.min(max, n));
  };

  return {
    sounds: typeof raw.sounds === 'boolean' ? raw.sounds : true,
    music: typeof raw.music === 'boolean' ? raw.music : true,
    darkMode: typeof raw.darkMode === 'boolean' ? raw.darkMode : false,
    autoSaveGallery: typeof raw.autoSaveGallery === 'boolean' ? raw.autoSaveGallery : true,
    mode,
    page: clamp(raw.page, Math.max(0, totalPages - 1)),
    learningSelected: typeof raw.learningSelected === 'boolean' ? raw.learningSelected : false,
    learningBook:
      raw.learningBook === LearningBookId.NUMBERS ? LearningBookId.NUMBERS : LearningBookId.ABC,
    learningAbcLesson: clamp(raw.learningAbcLesson, 25),
    learningNumbersLesson: clamp(raw.learningNumbersLesson, 9),
    learningFollow: typeof raw.learningFollow === 'boolean' ? raw.learningFollow : false,
  };
}

export function loadPreferences(totalPages: number): PlayPreferences {
  try {
    const text = window.localStorage.getItem(STORAGE_KEY);
    if (!text) return { ...DEFAULT_PREFERENCES };
    return parseStoredPreferences(JSON.parse(text) as Record<string, unknown>, totalPages);
  } catch {
    return { ...DEFAULT_PREFERENCES };
  }
}

export function savePreferences(prefs: PlayPreferences): void {
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(prefs));
  } catch {
    // Ignore storage quota / private mode failures
  }
}

export interface CountState {
  assigned: number[];
  counted: number;
}

export function createCountState(total: number): CountState {
  return {
    assigned: new Array<number>(total).fill(0),
    counted: 0,
  };
}

/**
 * Pure reducer mirroring LessonIllustration.kt tap-to-count logic:
 * - Tapping an uncounted slot assigns the next sequential number (1..total).
 * - Tapping an already-counted slot repeats its assigned number, UNLESS all
 *   objects have been counted, in which case tapping resets the count starting at 1.
 */
export function tapCountSlot(
  state: CountState,
  slot: number,
): { nextState: CountState; spokenNumber: number } {
  const total = state.assigned.length;
  const assigned = state.assigned.slice();
  let counted = state.counted;
  let spokenNumber: number;

  if (assigned[slot] > 0) {
    if (counted >= total) {
      assigned.fill(0);
      counted = 1;
      assigned[slot] = 1;
      spokenNumber = 1;
    } else {
      spokenNumber = assigned[slot];
    }
  } else {
    counted += 1;
    assigned[slot] = counted;
    spokenNumber = counted;
  }

  return {
    nextState: { assigned, counted },
    spokenNumber,
  };
}
