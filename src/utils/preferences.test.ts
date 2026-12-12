import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {
  MUSIC_TRACK_URLS,
  MUSIC_VOLUME,
  NARRATION_VOLUME,
  PENCIL_VOLUME,
  pickRandomMusicTrackIndex,
  shouldPlayMusic,
  SOUND_CUE_VOLUME,
} from '../audio/soundEngine';
import {
  buildShareFilename,
  filterGalleryItems,
  formatKeepsakeTimestamp,
  GalleryItem,
} from './galleryLogic';
import {
  createCountState,
  DrawMode,
  LearningBookId,
  parseStoredPreferences,
  tapCountSlot,
} from './preferences';

test('parseStoredPreferences preserves legacy free fallback and clamps indexes', () => {
  const legacy = parseStoredPreferences({ free: true, page: 999, learningAbcLesson: 40 }, 100);
  assert.equal(legacy.mode, DrawMode.FREEHAND);
  assert.equal(legacy.page, 99);
  assert.equal(legacy.learningAbcLesson, 25);

  const explicit = parseStoredPreferences(
    { free: true, mode: DrawMode.FOLLOW, learningBook: LearningBookId.NUMBERS, learningNumbersLesson: -2 },
    100,
  );
  assert.equal(explicit.mode, DrawMode.FOLLOW);
  assert.equal(explicit.learningBook, LearningBookId.NUMBERS);
  assert.equal(explicit.learningNumbersLesson, 0);
});

test('tapCountSlot counts 1..N, repeats already counted items, and resets after N', () => {
  let state = createCountState(3);

  let step = tapCountSlot(state, 2);
  assert.equal(step.spokenNumber, 1);
  state = step.nextState;

  // Tapping the same slot before finishing repeats its assigned number
  step = tapCountSlot(state, 2);
  assert.equal(step.spokenNumber, 1);
  state = step.nextState;

  step = tapCountSlot(state, 0);
  assert.equal(step.spokenNumber, 2);
  state = step.nextState;

  step = tapCountSlot(state, 1);
  assert.equal(step.spokenNumber, 3);
  state = step.nextState;

  // Now all 3 have been counted; tapping any slot restarts at 1 on that slot
  step = tapCountSlot(state, 0);
  assert.equal(step.spokenNumber, 1);
  assert.deepEqual(step.nextState.assigned, [1, 0, 0]);
  assert.equal(step.nextState.counted, 1);
});

test('music stays enabled when sound is turned off, suspends during learning completion, and balances levels', () => {
  // Music only depends on playing + musicEnabled + !musicSuspended (independent of sound toggle)
  assert.equal(shouldPlayMusic(true, true), true);
  assert.equal(shouldPlayMusic(true, true, false), true);
  assert.equal(shouldPlayMusic(true, true, true), false);
  assert.equal(shouldPlayMusic(true, false, false), false);
  assert.equal(shouldPlayMusic(false, true, false), false);

  // Sound levels are strictly 50% lower than music volume
  assert.equal(SOUND_CUE_VOLUME, MUSIC_VOLUME * 0.5);
  assert.equal(NARRATION_VOLUME, MUSIC_VOLUME * 0.5);
  assert.ok(PENCIL_VOLUME <= MUSIC_VOLUME * 0.5);
});

test('parseStoredPreferences defaults darkMode to false, autoSaveGallery to true, and persists booleans', () => {
  const defaults = parseStoredPreferences({}, 100);
  assert.equal(defaults.darkMode, false);
  assert.equal(defaults.autoSaveGallery, true);
  assert.equal(parseStoredPreferences({ darkMode: true, autoSaveGallery: false }, 100).darkMode, true);
  assert.equal(parseStoredPreferences({ darkMode: true, autoSaveGallery: false }, 100).autoSaveGallery, false);
  assert.equal(parseStoredPreferences({ darkMode: 'yes', autoSaveGallery: 'no' }, 100).darkMode, false);
  assert.equal(parseStoredPreferences({ darkMode: 'yes', autoSaveGallery: 'no' }, 100).autoSaveGallery, true);
});

test('music catalog has at least 5 real WAV tracks and random switcher avoids repeating current track', () => {
  assert.ok(MUSIC_TRACK_URLS.length >= 5, 'Expected at least 5 soothing lullaby tracks');
  for (const url of MUSIC_TRACK_URLS) {
    const filePath = `public/${url.replace(/^\/+/, '')}`;
    assert.ok(fs.existsSync(filePath), `Missing audio asset on disk: ${filePath}`);
    assert.ok(fs.statSync(filePath).size > 50_000, `Audio asset unexpectedly tiny: ${filePath}`);
  }

  for (let current = 0; current < MUSIC_TRACK_URLS.length; current++) {
    for (const r of [0, 0.25, 0.5, 0.75, 0.999]) {
      const next = pickRandomMusicTrackIndex(MUSIC_TRACK_URLS.length, current, () => r);
      assert.ok(next >= 0 && next < MUSIC_TRACK_URLS.length);
      assert.notEqual(next, current, 'Random track switch should pick a different song');
    }
  }
});

test('galleryLogic formats keepsake timestamps, safe filenames, and filters modes accurately', () => {
  const sampleDate = new Date(2026, 11, 12, 15, 6); // Dec 12, 2026 3:06 PM
  assert.equal(formatKeepsakeTimestamp(sampleDate), 'Dec 12, 2026 · 3:06 PM');
  assert.equal(
    buildShareFilename('Hot Air Balloon!', sampleDate.getTime()),
    'little-colors-hot-air-balloon-20261212-1506.png',
  );

  const items: GalleryItem[] = [
    {
      id: '1',
      title: 'Balloon',
      modeTag: 'assisted',
      modeLabel: 'Assisted',
      createdAt: 1000,
      updatedAt: 1000,
      timestampLabel: 'Dec 12, 2026 · 3:01 PM',
      darkMode: false,
      dataUrl: 'data:image/png;base64,AA==',
      autoSaved: true,
    },
    {
      id: '2',
      title: 'Apple',
      modeTag: 'freehand',
      modeLabel: 'Freehand',
      createdAt: 2000,
      updatedAt: 5000,
      timestampLabel: 'Dec 12, 2026 · 3:05 PM',
      darkMode: true,
      dataUrl: 'data:image/png;base64,AA==',
      autoSaved: true,
    },
    {
      id: '3',
      title: 'A is for Apple',
      modeTag: 'abc',
      modeLabel: 'ABC Learning',
      createdAt: 3000,
      updatedAt: 3000,
      timestampLabel: 'Dec 12, 2026 · 3:03 PM',
      darkMode: false,
      dataUrl: 'data:image/png;base64,AA==',
      autoSaved: true,
    },
  ];

  assert.deepEqual(
    filterGalleryItems(items, 'all').map((x) => x.id),
    ['2', '3', '1'],
  );
  assert.deepEqual(
    filterGalleryItems(items, 'freehand').map((x) => x.id),
    ['2'],
  );
  assert.deepEqual(
    filterGalleryItems(items, 'coloring').map((x) => x.id),
    ['1'],
  );
  assert.deepEqual(
    filterGalleryItems(items, 'learning').map((x) => x.id),
    ['3'],
  );
});



