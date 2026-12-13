import React, { useState } from 'react';
import { LearningLesson, Picture } from '../data/catalog';
import { DrawMode, LearningBookId } from '../utils/preferences';
import { VectorThumbnail } from './VectorThumbnail';

interface ParentMenuProps {
  sessionActive: boolean;
  pictures: Picture[];
  learningBooks: Record<LearningBookId, LearningLesson[]>;
  learningSelected: boolean;
  pageIndex: number;
  shelf: number;
  coloringMode: DrawMode;
  learningBook: LearningBookId;
  learningIndex: number;
  learningMode: DrawMode;
  soundsEnabled: boolean;
  musicEnabled: boolean;
  darkMode: boolean;
  autoSaveGallery: boolean;
  galleryCount: number;
  onSelectSection: (learning: boolean) => void;
  onChangeShelf: (shelf: number) => void;
  onSelectPage: (index: number) => void;
  onSelectColoringMode: (mode: DrawMode) => void;
  onSelectLearningBook: (book: LearningBookId) => void;
  onSelectLesson: (index: number) => void;
  onSelectLearningMode: (mode: DrawMode) => void;
  onToggleSounds: () => void;
  onToggleMusic: () => void;
  onToggleDarkMode: () => void;
  onToggleAutoSaveGallery: () => void;
  onOpenGallery: () => void;
  onStartPlay: () => void;
  onExitPlay: () => void;
}

const MODE_OPTIONS: readonly { mode: DrawMode; label: string }[] = [
  { mode: DrawMode.ASSISTED, label: 'Assisted' },
  { mode: DrawMode.FOLLOW, label: 'Follow Along' },
  { mode: DrawMode.FREEHAND, label: 'Freehand' },
];

export const ParentMenu: React.FC<ParentMenuProps> = ({
  sessionActive,
  pictures,
  learningBooks,
  learningSelected,
  pageIndex,
  shelf,
  coloringMode,
  learningBook,
  learningIndex,
  learningMode,
  soundsEnabled,
  musicEnabled,
  darkMode,
  autoSaveGallery,
  galleryCount,
  onSelectSection,
  onChangeShelf,
  onSelectPage,
  onSelectColoringMode,
  onSelectLearningBook,
  onSelectLesson,
  onSelectLearningMode,
  onToggleSounds,
  onToggleMusic,
  onToggleDarkMode,
  onToggleAutoSaveGallery,
  onOpenGallery,
  onStartPlay,
  onExitPlay,
}) => {
  const [privacyOpen, setPrivacyOpen] = useState(false);

  const maxShelf = Math.floor((pictures.length - 1) / 10);
  const shelfStart = shelf * 10;
  const shelfEnd = Math.min(shelfStart + 10, pictures.length);
  const shelfPictures = pictures.slice(shelfStart, shelfEnd);
  const currentMode = learningSelected ? learningMode : coloringMode;
  const lessons = learningBooks[learningBook];

  const activePicture = pictures[pageIndex] ?? pictures[0];
  const activeLesson = lessons[learningIndex] ?? lessons[0];

  return (
    <main className="w-full h-full lc-studio-bg overflow-y-auto flex flex-col items-center px-3 py-4 pb-24 sm:px-6 sm:py-6 md:pb-6">
      <div className="w-full max-w-[1060px] flex flex-col gap-[var(--lc-space-4)] my-auto">
        {/* Top Studio Header Bar — Fixed height & consistent across all selections */}
        <header
          data-testid="menu-header"
          className="lc-panel w-full px-4 sm:px-6 py-3 flex flex-col lg:flex-row items-center justify-between gap-3"
        >
          <div className="flex items-center gap-3 min-w-0">
            {/* Playful studio emblem */}
            <div
              aria-hidden="true"
              className="w-[46px] h-[46px] rounded-[16px] bg-[var(--lc-purple-soft)] border-2 border-[var(--lc-border)] flex items-center justify-center shrink-0"
            >
              <svg width="28" height="28" viewBox="0 0 28 28" fill="none">
                <circle cx="9" cy="10" r="5" fill="#fa7481" />
                <circle cx="19" cy="9.5" r="4.5" fill="#ffbf46" />
                <circle cx="10" cy="19.5" r="4.5" fill="#58ca94" />
                <circle cx="19.5" cy="19" r="5" fill="#58bcf2" />
                <circle cx="14.2" cy="14.5" r="3.2" fill="var(--lc-brand)" />
              </svg>
            </div>
            <div className="min-w-0">
              <h1 className="text-[26px] sm:text-[30px] font-extrabold text-[var(--lc-ink)] tracking-tight leading-none m-0">
                {sessionActive ? 'Parent menu' : 'Little Colors'}
              </h1>
              <p className="text-[13px] font-semibold text-[var(--lc-ink-muted)] m-0 mt-1">
                100 coloring pages · ABC &amp; 123 tracing studio
              </p>
            </div>
          </div>

          {/* Primary Activity Section Switcher + Eye-Comfort Theme Toggle (anchored right) */}
          <div className="flex w-full lg:w-auto items-center gap-2">
            <div
              data-testid="section-tabs"
              className="flex flex-1 min-w-0 items-center gap-2"
              role="tablist"
              aria-label="Activity section"
            >
              <button
                type="button"
                role="tab"
                aria-selected={!learningSelected}
                onClick={() => onSelectSection(false)}
                className={`lc-btn flex-1 min-w-0 lg:flex-none lg:w-[128px] h-[46px] rounded-[16px] text-[14px] lg:text-[15px] font-extrabold cursor-pointer border-0 flex items-center justify-center gap-1.5 ${
                  !learningSelected ? 'lc-btn-primary' : 'lc-btn-soft'
                }`}
              >
                <span aria-hidden="true">✎</span>
                <span>Coloring</span>
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={learningSelected}
                onClick={() => onSelectSection(true)}
                className={`lc-btn flex-1 min-w-0 lg:flex-none lg:w-[128px] h-[46px] rounded-[16px] text-[14px] lg:text-[15px] font-extrabold cursor-pointer border-0 flex items-center justify-center gap-1.5 ${
                  learningSelected ? 'lc-btn-primary' : 'lc-btn-soft'
                }`}
              >
                <span aria-hidden="true">★</span>
                <span>Learning</span>
              </button>
            </div>

            <button
              type="button"
              data-testid="toggle-theme-btn"
              aria-label={darkMode ? 'Switch to light mode' : 'Switch to dark mode'}
              aria-pressed={darkMode}
              onClick={onToggleDarkMode}
              className={`lc-btn w-[46px] min-[380px]:w-[92px] lg:w-[104px] h-[46px] rounded-[16px] text-[14px] font-extrabold cursor-pointer border-0 flex items-center justify-center gap-1.5 shrink-0 ${
                darkMode ? 'lc-btn-on' : 'lc-btn-soft'
              }`}
            >
              <span aria-hidden="true">{darkMode ? '☀' : '🌙'}</span>
              <span className="hidden min-[380px]:inline">{darkMode ? 'Light' : 'Dark'}</span>
            </button>
          </div>
        </header>

        {/* Balanced Two-Column Studio Workspace — Fixed heights guarantee ZERO layout shift */}
        <div className="w-full grid grid-cols-1 md:grid-cols-[1fr_356px] gap-4 items-stretch">
          {/* LEFT: Fixed-Size Content Stage (only inner content swaps between Coloring / ABC / 123) */}
          <section
            data-testid="catalog-stage"
            aria-label={learningSelected ? 'Learning lessons' : 'Coloring pictures'}
            className="lc-panel @container w-full md:h-[468px] p-4 sm:p-5 flex flex-col"
          >
            {/* Consistent 52px Sub-Header Slot */}
            <div className="h-[52px] pb-3 border-b-2 border-[var(--lc-divider)] flex items-center justify-between gap-2 shrink-0">
              {!learningSelected ? (
                <>
                  <div className="flex items-baseline gap-2.5 min-w-0">
                    <h2 className="text-[19px] sm:text-[21px] font-extrabold text-[var(--lc-ink)] m-0 leading-none">
                      Levels {shelfStart + 1}–{shelfEnd}
                    </h2>
                    <span className="text-[13px] font-bold text-[var(--lc-ink-muted)] hidden sm:inline">
                      of {pictures.length} pictures
                    </span>
                  </div>
                  <div className="flex items-center gap-2 shrink-0">
                    <button
                      type="button"
                      aria-label="Previous ten pictures"
                      disabled={shelf <= 0}
                      onClick={() => onChangeShelf(shelf - 1)}
                      className="lc-btn lc-btn-soft w-[46px] h-[40px] rounded-[14px] text-[24px] font-extrabold flex items-center justify-center cursor-pointer disabled:opacity-35 disabled:cursor-not-allowed border-0"
                    >
                      ‹
                    </button>
                    <button
                      type="button"
                      aria-label="Next ten pictures"
                      disabled={shelf >= maxShelf}
                      onClick={() => onChangeShelf(shelf + 1)}
                      className="lc-btn lc-btn-soft w-[46px] h-[40px] rounded-[14px] text-[24px] font-extrabold flex items-center justify-center cursor-pointer disabled:opacity-35 disabled:cursor-not-allowed border-0"
                    >
                      ›
                    </button>
                  </div>
                </>
              ) : (
                <>
                  <div className="flex items-center gap-2">
                    <button
                      type="button"
                      aria-label="ABC letters"
                      aria-pressed={learningBook === LearningBookId.ABC}
                      onClick={() => onSelectLearningBook(LearningBookId.ABC)}
                      className={`lc-btn w-[92px] h-[40px] rounded-[14px] text-[17px] font-extrabold cursor-pointer border-0 flex items-center justify-center ${
                        learningBook === LearningBookId.ABC ? 'lc-btn-primary' : 'lc-btn-soft'
                      }`}
                    >
                      ABC
                    </button>
                    <button
                      type="button"
                      aria-label="123 numbers"
                      aria-pressed={learningBook === LearningBookId.NUMBERS}
                      onClick={() => onSelectLearningBook(LearningBookId.NUMBERS)}
                      className={`lc-btn w-[92px] h-[40px] rounded-[14px] text-[17px] font-extrabold cursor-pointer border-0 flex items-center justify-center ${
                        learningBook === LearningBookId.NUMBERS ? 'lc-btn-primary' : 'lc-btn-soft'
                      }`}
                    >
                      123
                    </button>
                  </div>
                  <span className="text-[14px] font-bold text-[var(--lc-ink-muted)] shrink-0">
                    {learningBook === LearningBookId.ABC ? '26 letters' : '10 numbers'}
                  </span>
                </>
              )}
            </div>

            {/* Swappable Inner Stage Content (always stays inside the locked container height) */}
            <div className="flex-1 min-h-0 pt-3.5 flex items-start justify-center md:overflow-y-auto">
              {!learningSelected ? (
                <div
                  key={`coloring-${shelf}`}
                  className="lc-stage-swap w-full grid grid-cols-3 @min-[600px]:grid-cols-5 auto-rows-[116px] @min-[600px]:auto-rows-auto @min-[600px]:grid-rows-2 @min-[600px]:h-full gap-3"
                >
                  {shelfPictures.map((pic, offset) => {
                    const idx = shelfStart + offset;
                    const selected = idx === pageIndex;
                    return (
                      <button
                        key={pic.name}
                        type="button"
                        aria-pressed={selected}
                        aria-label={pic.name}
                        onClick={() => onSelectPage(idx)}
                        className={`lc-btn flex flex-col items-center justify-between p-2 rounded-[18px] border-2 cursor-pointer ${
                          selected
                            ? 'bg-[var(--lc-selected-tile-bg)] border-[var(--lc-purple)] shadow-[0_3px_0_var(--lc-purple)]'
                            : 'lc-btn-paper border-[var(--lc-border)] hover:border-[var(--lc-purple)]/60'
                        }`}
                      >
                        <div className="w-full flex-1 min-h-0 flex items-center justify-center">
                          <VectorThumbnail
                            picture={pic}
                            darkMode={darkMode}
                            className="w-full h-full max-h-[96px] block pointer-events-none"
                          />
                        </div>
                        <span className="text-[13px] font-extrabold text-[var(--lc-ink)] leading-tight text-center line-clamp-2 w-full min-h-[30px] pt-1">
                          {pic.name}
                        </span>
                      </button>
                    );
                  })}
                </div>
              ) : learningBook === LearningBookId.ABC ? (
                <div
                  key="learning-abc"
                  className="lc-stage-swap w-full grid grid-cols-6 sm:grid-cols-7 gap-2 content-center"
                >
                  {lessons.map((item, idx) => {
                    const selected = idx === learningIndex;
                    return (
                      <button
                        key={item.symbol}
                        type="button"
                        aria-pressed={selected}
                        aria-label={item.symbol}
                        onClick={() => onSelectLesson(idx)}
                        className={`lc-btn h-[48px] sm:h-[58px] rounded-[16px] text-[22px] sm:text-[24px] font-extrabold flex items-center justify-center cursor-pointer border-0 ${
                          selected ? 'lc-btn-primary' : 'lc-btn-soft'
                        }`}
                      >
                        {item.symbol}
                      </button>
                    );
                  })}
                </div>
              ) : (
                <div
                  key="learning-123"
                  className="lc-stage-swap w-full grid grid-cols-2 @min-[320px]:grid-cols-3 @min-[600px]:grid-cols-5 auto-rows-[104px] @min-[600px]:auto-rows-auto @min-[600px]:grid-rows-2 @min-[600px]:h-full gap-3 content-center py-2"
                >
                  {lessons.map((item, idx) => {
                    const selected = idx === learningIndex;
                    return (
                      <button
                        key={item.symbol}
                        type="button"
                        aria-pressed={selected}
                        aria-label={item.symbol}
                        onClick={() => onSelectLesson(idx)}
                        className={`lc-btn w-full h-full min-h-[68px] rounded-[22px] text-[30px] sm:text-[36px] font-extrabold flex flex-col items-center justify-center gap-0.5 cursor-pointer border-0 ${
                          selected ? 'lc-btn-primary' : 'lc-btn-soft'
                        }`}
                      >
                        <span className="leading-none">{item.symbol}</span>
                        <span
                          className={`text-[12px] font-bold leading-snug text-center px-1.5 ${
                            selected ? 'text-[var(--lc-primary-ink)]/85' : 'text-[var(--lc-ink-muted)]'
                          }`}
                        >
                          {item.caption}
                        </span>
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          </section>

          {/* RIGHT: Fixed-Structure Control Deck — Identical coordinates across all selections */}
          <aside
            data-testid="menu-control-deck"
            className="lc-panel w-full md:h-[468px] p-4 sm:p-5 flex flex-col justify-between gap-3"
          >
            {/* Selected Live Preview Card (Fixed 122px height) */}
            <div className="h-[122px] rounded-[20px] bg-[var(--lc-well)] border-2 border-[var(--lc-well-border)] px-3.5 py-2.5 flex items-center gap-3.5 overflow-hidden shrink-0">
              <div className="w-[92px] h-[92px] rounded-[16px] bg-[var(--lc-canvas-paper)] border border-[var(--lc-border)] p-1.5 flex items-center justify-center shrink-0">
                <VectorThumbnail
                  picture={learningSelected ? activeLesson.illustration : activePicture}
                  darkMode={darkMode}
                  className="w-full h-full block pointer-events-none"
                />
              </div>
              <div className="min-w-0 flex-1 flex flex-col justify-center">
                <span className="text-[12px] font-extrabold text-[var(--lc-lesson-ink)]">
                  {learningSelected
                    ? learningBook === LearningBookId.ABC
                      ? 'Letter lesson'
                      : 'Number lesson'
                    : `Picture ${pageIndex + 1} of ${pictures.length}`}
                </span>
                <span className="text-[21px] font-extrabold text-[var(--lc-ink)] leading-tight line-clamp-2 mt-0.5">
                  {learningSelected ? activeLesson.revealCaption : activePicture.name}
                </span>
                <span className="text-[12px] font-semibold text-[var(--lc-ink-muted)] mt-0.5">
                  {learningSelected
                    ? `${activeLesson.strokes.length} trace ${
                        activeLesson.strokes.length === 1 ? 'stroke' : 'strokes'
                      }`
                    : `${activePicture.regions.length} color ${
                        activePicture.regions.length === 1 ? 'region' : 'regions'
                      }`}
                </span>
              </div>
            </div>

            {/* Drawing Mode — Fixed 3-column grid so button positions NEVER shift */}
            <div className="flex flex-col gap-1">
              <span className="text-[12px] font-extrabold text-[var(--lc-ink-muted)] px-0.5">
                Play mode
              </span>
              <div
                data-testid="mode-buttons"
                className="grid grid-cols-3 gap-2"
                role="group"
                aria-label="Drawing mode"
              >
                {MODE_OPTIONS.map(({ mode, label }) => {
                  const unavailable = learningSelected && mode === DrawMode.FREEHAND;
                  const selected = !unavailable && currentMode === mode;
                  return (
                    <button
                      key={mode}
                      type="button"
                      disabled={unavailable}
                      aria-pressed={selected}
                      title={unavailable ? 'Available in Coloring mode' : undefined}
                      onClick={() => {
                        if (unavailable) return;
                        if (learningSelected) onSelectLearningMode(mode);
                        else onSelectColoringMode(mode);
                      }}
                      className={`lc-btn min-h-[48px] px-1.5 rounded-[14px] text-[13px] leading-tight text-center font-extrabold cursor-pointer border-0 flex items-center justify-center disabled:opacity-35 disabled:cursor-not-allowed ${
                        selected ? 'lc-btn-primary' : 'lc-btn-soft'
                      }`}
                    >
                      {label}
                    </button>
                  );
                })}
              </div>
            </div>

            {/* Independent Audio Toggles — Fixed 2-column grid */}
            <div className="flex flex-col gap-1">
              <span className="text-[12px] font-extrabold text-[var(--lc-ink-muted)] px-0.5">
                Sound and keepsakes
              </span>
              <div className="grid grid-cols-2 gap-2">
                <button
                  type="button"
                  data-testid="toggle-sound-btn"
                  aria-pressed={soundsEnabled}
                  onClick={onToggleSounds}
                  className={`lc-btn h-[40px] rounded-[14px] text-[13px] font-extrabold cursor-pointer border-0 flex items-center justify-center gap-1.5 ${
                    soundsEnabled ? 'lc-btn-on' : 'lc-btn-soft opacity-80'
                  }`}
                >
                  <span aria-hidden="true">{soundsEnabled ? '🔊' : '🔇'}</span>
                  <span>{soundsEnabled ? 'Sound on' : 'Sound off'}</span>
                </button>

                <button
                  type="button"
                  data-testid="toggle-music-btn"
                  aria-pressed={musicEnabled}
                  onClick={onToggleMusic}
                  className={`lc-btn h-[40px] rounded-[14px] text-[13px] font-extrabold cursor-pointer border-0 flex items-center justify-center gap-1.5 ${
                    musicEnabled ? 'lc-btn-on' : 'lc-btn-soft opacity-80'
                  }`}
                >
                  <span aria-hidden="true">{musicEnabled ? '♪' : '✕'}</span>
                  <span>{musicEnabled ? 'Music on' : 'Music off'}</span>
                </button>
              </div>

              <div className="grid grid-cols-2 gap-2 mt-1">
                <button
                  type="button"
                  data-testid="open-gallery-btn"
                  onClick={onOpenGallery}
                  className="lc-btn lc-btn-soft h-[40px] rounded-[14px] text-[13px] font-extrabold cursor-pointer border-0 flex items-center justify-center gap-1.5"
                >
                  <span aria-hidden="true">🖼</span>
                  <span>Gallery{galleryCount > 0 ? ` (${galleryCount})` : ''}</span>
                </button>

                <button
                  type="button"
                  data-testid="toggle-autosave-btn"
                  aria-pressed={autoSaveGallery}
                  onClick={onToggleAutoSaveGallery}
                  className={`lc-btn h-[40px] rounded-[14px] text-[13px] font-extrabold cursor-pointer border-0 flex items-center justify-center gap-1.5 ${
                    autoSaveGallery ? 'lc-btn-on' : 'lc-btn-soft opacity-80'
                  }`}
                >
                  <span aria-hidden="true">{autoSaveGallery ? '📷' : '○'}</span>
                  <span>{autoSaveGallery ? 'Auto-save' : 'Manual save'}</span>
                </button>
              </div>
            </div>

            {/* Primary Start Play CTA + Secondary Footer Row */}
            <div className="flex flex-col gap-2 pt-0.5">
              <button
                type="button"
                data-testid="start-play-btn"
                onClick={onStartPlay}
                className="lc-btn lc-btn-primary fixed inset-x-4 bottom-[max(12px,env(safe-area-inset-bottom))] z-30 w-auto h-[50px] rounded-[18px] text-[18px] font-extrabold cursor-pointer border-0 flex items-center justify-center gap-2 md:static md:z-auto md:w-full"
              >
                <span aria-hidden="true" className="text-[16px]">
                  ▶
                </span>
                <span>{sessionActive ? 'Resume play' : 'Start play'}</span>
              </button>

              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => setPrivacyOpen(true)}
                  className="lc-btn lc-btn-soft flex-1 h-[36px] rounded-[14px] text-[13px] font-bold cursor-pointer border-0"
                >
                  Privacy policy
                </button>

                {sessionActive && (
                  <button
                    type="button"
                    onClick={onExitPlay}
                    className="lc-btn lc-btn-soft flex-1 h-[36px] rounded-[14px] text-[13px] font-bold cursor-pointer border-0"
                  >
                    Exit play
                  </button>
                )}
              </div>
            </div>
          </aside>
        </div>

        <p className="text-[12px] font-semibold text-[var(--lc-ink-muted)] text-center m-0">
          Vector illustrations adapted from Twemoji · CC BY 4.0 · Works offline with no accounts or ads
        </p>
      </div>

      {/* Privacy Policy Dialog */}
      {privacyOpen && (
        <div
          role="dialog"
          aria-modal="true"
          aria-labelledby="privacy-dialog-title"
          className="fixed inset-0 z-50 bg-black/55 flex items-center justify-center p-4"
          onClick={() => setPrivacyOpen(false)}
        >
          <div
            className="lc-pop-in lc-panel max-w-[440px] w-full p-6 text-[var(--lc-ink)] shadow-xl"
            onClick={(e) => e.stopPropagation()}
          >
            <h2 id="privacy-dialog-title" className="text-[22px] font-extrabold m-0 mb-3">
              Privacy policy
            </h2>
            <div className="text-[15px] leading-relaxed space-y-3 text-[var(--lc-ink-muted)]">
              <p className="m-0">
                Little Colors is an offline coloring and learning app for young children. The app
                does not collect or share personal information from children or adults. It has no
                accounts, advertising, or analytics.
              </p>
              <p className="m-0">
                The app saves sound, music, dark mode, drawing mode, and the last selected picture
                and lessons locally in your browser. Drawings stay on your device during play.
              </p>
            </div>
            <div className="mt-5 flex justify-end">
              <button
                type="button"
                onClick={() => setPrivacyOpen(false)}
                className="lc-btn lc-btn-primary px-6 h-[42px] rounded-[14px] font-extrabold text-[15px] cursor-pointer border-0"
              >
                OK
              </button>
            </div>
          </div>
        </div>
      )}
    </main>
  );
};
