import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { assetUrl, Cue, SoundEngine } from './audio/soundEngine';
import { renderKeepsakeItem, shareOrDownloadKeepsake } from './canvas/captureKeepsake';
import { ColorPickerOverlay } from './components/ColorPickerOverlay';
import { ConfettiBurstEvent, ConfettiOverlay } from './components/ConfettiOverlay';
import {
  BoardStatus,
  DrawingBoardCanvas,
  DrawingBoardHandle,
} from './components/DrawingBoardCanvas';
import { FingerGuideOverlay } from './components/FingerGuideOverlay';
import { GalleryModal } from './components/GalleryModal';
import { HoldButton } from './components/HoldButton';
import { LessonRevealCard } from './components/LessonRevealCard';
import { ParentMenu } from './components/ParentMenu';
import { PlayToolbar } from './components/PlayToolbar';
import { getLearningBooks, getPictures, Swatch } from './data/catalog';
import { GalleryItem, GalleryModeTag, sortGalleryItemsNewestFirst } from './utils/galleryLogic';
import { deleteGalleryItem, listGalleryItems, saveGalleryItem } from './utils/galleryStore';
import { colorLuminance, INK_HEX, Point } from './utils/pathMath';
import {
  DrawMode,
  LearningBookId,
  loadPreferences,
  PlayPreferences,
  savePreferences,
} from './utils/preferences';

const INITIAL_BOARD_STATUS: BoardStatus = {
  choosing: false,
  done: false,
  traceComplete: false,
  freehand: false,
  erasing: false,
  selected: null,
  suggestedColor: null,
  guidesFollowing: false,
  showingSymbol: false,
  hint: 'Touch and hold to draw',
  filledCount: 0,
  totalRegions: 0,
  outlineProgress: 0,
};

type FlipPhase = 'idle' | 'flipping-out' | 'flipping-in';

export function App() {
  const pictures = useMemo(() => getPictures(), []);
  const learningBooks = useMemo(() => getLearningBooks(), []);

  const [prefs, setPrefs] = useState<PlayPreferences>(() => loadPreferences(pictures.length));
  const [shelf, setShelf] = useState<number>(() => Math.floor(loadPreferences(pictures.length).page / 10));

  // Support ?autostart=1 query param for direct verification while keeping Parent Menu as default
  const initialAutostart = useMemo(() => {
    if (typeof window === 'undefined') return false;
    return new URLSearchParams(window.location.search).get('autostart') === '1';
  }, []);

  const [playing, setPlaying] = useState<boolean>(initialAutostart);
  const [sessionActive, setSessionActive] = useState<boolean>(initialAutostart);
  const [boardResetKey, setBoardResetKey] = useState<number>(0);
  const [boardStatus, setBoardStatus] = useState<BoardStatus>(INITIAL_BOARD_STATUS);
  const [revealVisible, setRevealVisible] = useState<boolean>(false);
  const [flipPhase, setFlipPhase] = useState<FlipPhase>('idle');
  const [touchHeld, setTouchHeld] = useState<boolean>(false);
  const [guideStepSignal, setGuideStepSignal] = useState<number>(0);
  const [confettiBurst, setConfettiBurst] = useState<ConfettiBurstEvent | null>(null);

  // Keepsake Gallery state
  const [galleryItems, setGalleryItems] = useState<GalleryItem[]>([]);
  const [galleryOpen, setGalleryOpen] = useState<boolean>(false);
  const [toastMessage, setToastMessage] = useState<string | null>(null);
  const [shutterFlash, setShutterFlash] = useState<boolean>(false);

  const boardRef = useRef<DrawingBoardHandle | null>(null);
  const suggestedButtonRef = useRef<HTMLButtonElement | null>(null);
  const nextButtonRef = useRef<HTMLButtonElement | null>(null);
  const soundEngineRef = useRef<SoundEngine | null>(null);

  const introTimerRef = useRef<number | null>(null);
  const speakPictureTimerRef = useRef<number | null>(null);
  const flipTimerRef = useRef<number | null>(null);
  const toastTimerRef = useRef<number | null>(null);
  const shutterTimerRef = useRef<number | null>(null);
  const freehandAutoSaveTimerRef = useRef<number | null>(null);
  const lastManualCameraMsRef = useRef<number>(0);
  const burstCounterRef = useRef<number>(1);
  // Stable per-drawing session ID so Freehand auto-saves update a single Gallery entry cleanly
  const freehandSessionIdRef = useRef<string>(`fh-${Date.now()}`);

  if (!soundEngineRef.current) {
    soundEngineRef.current = new SoundEngine();
  }

  const currentPicture = pictures[prefs.page] ?? pictures[0];
  const currentLessonList = learningBooks[prefs.learningBook];
  const currentLessonIndex =
    prefs.learningBook === LearningBookId.ABC
      ? prefs.learningAbcLesson
      : prefs.learningNumbersLesson;
  const currentLesson = currentLessonList[currentLessonIndex] ?? currentLessonList[0];
  const learningMode = prefs.learningFollow ? DrawMode.FOLLOW : DrawMode.ASSISTED;

  // Load saved gallery items from local IndexedDB on mount
  useEffect(() => {
    void listGalleryItems().then(setGalleryItems);
  }, []);

  // Keep SoundEngine synchronized with preferences and playing state
  useEffect(() => {
    const engine = soundEngineRef.current;
    if (!engine) return;
    engine.setSoundsEnabled(prefs.sounds);
    engine.setMusicEnabled(prefs.music);
    engine.setPlaying(playing);
  }, [prefs.sounds, prefs.music, playing]);

  // Persist preferences whenever they change and sync root theme attribute
  useEffect(() => {
    savePreferences(prefs);
  }, [prefs]);

  useEffect(() => {
    document.documentElement.dataset.theme = prefs.darkMode ? 'dark' : 'light';
  }, [prefs.darkMode]);

  // Pause audio on tab hidden and clean up timers on unmount
  useEffect(() => {
    const handleVisibility = () => {
      const engine = soundEngineRef.current;
      if (!engine) return;
      if (document.hidden) {
        engine.stopEffects();
        engine.stopNarration();
        engine.setPlaying(false);
        boardRef.current?.cancelTouch();
        setTouchHeld(false);
      } else {
        engine.setPlaying(playing);
      }
    };
    document.addEventListener('visibilitychange', handleVisibility);
    return () => {
      document.removeEventListener('visibilitychange', handleVisibility);
    };
  }, [playing]);

  useEffect(() => {
    return () => {
      if (introTimerRef.current !== null) window.clearTimeout(introTimerRef.current);
      if (speakPictureTimerRef.current !== null) window.clearTimeout(speakPictureTimerRef.current);
      if (flipTimerRef.current !== null) window.clearTimeout(flipTimerRef.current);
      if (toastTimerRef.current !== null) window.clearTimeout(toastTimerRef.current);
      if (shutterTimerRef.current !== null) window.clearTimeout(shutterTimerRef.current);
      if (freehandAutoSaveTimerRef.current !== null) {
        window.clearTimeout(freehandAutoSaveTimerRef.current);
      }
      soundEngineRef.current?.dispose();
    };
  }, []);

  const clearTimers = useCallback(() => {
    if (introTimerRef.current !== null) {
      window.clearTimeout(introTimerRef.current);
      introTimerRef.current = null;
    }
    if (speakPictureTimerRef.current !== null) {
      window.clearTimeout(speakPictureTimerRef.current);
      speakPictureTimerRef.current = null;
    }
    if (flipTimerRef.current !== null) {
      window.clearTimeout(flipTimerRef.current);
      flipTimerRef.current = null;
    }
    if (freehandAutoSaveTimerRef.current !== null) {
      window.clearTimeout(freehandAutoSaveTimerRef.current);
      freehandAutoSaveTimerRef.current = null;
    }
  }, []);

  const showToast = useCallback((message: string) => {
    setToastMessage(message);
    if (toastTimerRef.current !== null) window.clearTimeout(toastTimerRef.current);
    toastTimerRef.current = window.setTimeout(() => {
      toastTimerRef.current = null;
      setToastMessage(null);
    }, 2400);
  }, []);

  const triggerShutterFlash = useCallback(() => {
    setShutterFlash(true);
    if (shutterTimerRef.current !== null) window.clearTimeout(shutterTimerRef.current);
    shutterTimerRef.current = window.setTimeout(() => {
      shutterTimerRef.current = null;
      setShutterFlash(false);
    }, 220);
  }, []);

  const triggerConfetti = useCallback((big: boolean) => {
    burstCounterRef.current += 1;
    setConfettiBurst({ id: burstCounterRef.current, big });
  }, []);

  const updatePrefs = useCallback((updater: (prev: PlayPreferences) => PlayPreferences) => {
    setPrefs((prev) => updater(prev));
  }, []);

  const handleToggleDarkMode = useCallback(() => {
    updatePrefs((p) => ({ ...p, darkMode: !p.darkMode }));
  }, [updatePrefs]);

  const handleToggleAutoSaveGallery = useCallback(() => {
    updatePrefs((p) => ({ ...p, autoSaveGallery: !p.autoSaveGallery }));
  }, [updatePrefs]);

  const upsertGalleryItem = useCallback((item: GalleryItem) => {
    void saveGalleryItem(item);
    setGalleryItems((prev) => {
      const next = prev.filter((x) => x.id !== item.id);
      next.unshift(item);
      return sortGalleryItemsNewestFirst(next);
    });
  }, []);

  const handleDeleteGalleryItem = useCallback((id: string) => {
    void deleteGalleryItem(id);
    setGalleryItems((prev) => prev.filter((x) => x.id !== id));
  }, []);

  // Build & save a framed timestamped keepsake from the current play stage
  const captureCurrentKeepsake = useCallback(
    (opts: {
      id?: string;
      autoSaved: boolean;
      forceRevealLesson?: boolean;
    }): GalleryItem | null => {
      const isLearning = prefs.learningSelected;
      const useReveal = isLearning && (opts.forceRevealLesson || revealVisible);
      let modeTag: GalleryModeTag;
      let modeLabel: string;
      let title: string;

      if (isLearning) {
        modeTag = prefs.learningBook === LearningBookId.ABC ? 'abc' : 'numbers';
        modeLabel = prefs.learningBook === LearningBookId.ABC ? 'ABC Learning' : '123 Learning';
        title = currentLesson.revealCaption;
      } else {
        title = currentPicture.name;
        if (prefs.mode === DrawMode.FREEHAND) {
          modeTag = 'freehand';
          modeLabel = 'Freehand';
        } else if (prefs.mode === DrawMode.FOLLOW) {
          modeTag = 'follow';
          modeLabel = 'Follow Along';
        } else {
          modeTag = 'assisted';
          modeLabel = 'Assisted';
        }
      }

      const item = renderKeepsakeItem({
        id: opts.id,
        title,
        modeTag,
        modeLabel,
        darkMode: prefs.darkMode,
        autoSaved: opts.autoSaved,
        canvas: useReveal ? null : boardRef.current?.getCanvasElement() ?? null,
        revealLesson: useReveal ? currentLesson : null,
      });

      if (item) {
        upsertGalleryItem(item);
      }
      return item;
    },
    [
      prefs.learningSelected,
      prefs.learningBook,
      prefs.mode,
      prefs.darkMode,
      revealVisible,
      currentLesson,
      currentPicture.name,
      upsertGalleryItem,
    ],
  );

  // Manual camera button in PlayToolbar (saves timestamped snapshot to Gallery)
  const handleToolbarCamera = useCallback(() => {
    const now = performance.now();
    if (now - lastManualCameraMsRef.current < 900) return;
    lastManualCameraMsRef.current = now;
    soundEngineRef.current?.unlock();
    soundEngineRef.current?.playCue(Cue.SWATCH);
    const saved = captureCurrentKeepsake({ autoSaved: false });
    if (saved) {
      triggerShutterFlash();
      showToast('Saved snapshot to Gallery');
    }
  }, [captureCurrentKeepsake, triggerShutterFlash, showToast]);

  // Share / Save button on completed artwork or learning reveal
  const handleShareCompleted = useCallback(async () => {
    soundEngineRef.current?.unlock();
    const isFreehand = !prefs.learningSelected && prefs.mode === DrawMode.FREEHAND;
    const item = captureCurrentKeepsake({
      id: isFreehand ? freehandSessionIdRef.current : undefined,
      autoSaved: false,
    });
    if (!item) return;
    const result = await shareOrDownloadKeepsake(item);
    if (result === 'shared') {
      showToast('Shared keepsake!');
    } else if (result === 'downloaded') {
      showToast('Saved PNG & added to Gallery');
    }
  }, [prefs.learningSelected, prefs.mode, captureCurrentKeepsake, showToast]);

  // Debounced auto-save for Freehand strokes whenever parent enables Auto-save
  const handleFreehandStrokeEnd = useCallback(() => {
    if (!prefs.autoSaveGallery || prefs.learningSelected || prefs.mode !== DrawMode.FREEHAND) return;
    if (freehandAutoSaveTimerRef.current !== null) {
      window.clearTimeout(freehandAutoSaveTimerRef.current);
    }
    freehandAutoSaveTimerRef.current = window.setTimeout(() => {
      freehandAutoSaveTimerRef.current = null;
      if (boardRef.current?.hasFreehandInk()) {
        captureCurrentKeepsake({
          id: freehandSessionIdRef.current,
          autoSaved: true,
        });
      }
    }, 900);
  }, [prefs.autoSaveGallery, prefs.learningSelected, prefs.mode, captureCurrentKeepsake]);

  // Start lesson intro timer & narration whenever entering a learning trace
  useEffect(() => {
    if (!playing || !prefs.learningSelected || revealVisible) return;
    if (introTimerRef.current !== null) window.clearTimeout(introTimerRef.current);

    soundEngineRef.current?.playNarration(currentLesson.introAudio);
    introTimerRef.current = window.setTimeout(() => {
      introTimerRef.current = null;
      boardRef.current?.endSymbolIntro();
      setGuideStepSignal((n) => n + 1);
    }, 1200);

    return () => {
      if (introTimerRef.current !== null) {
        window.clearTimeout(introTimerRef.current);
        introTimerRef.current = null;
      }
    };
  }, [playing, prefs.learningSelected, revealVisible, currentLesson, boardResetKey]);

  const handleRevealLesson = useCallback(() => {
    if (revealVisible || flipPhase !== 'idle') return;
    // Quickly fade out and stop background music while learning reveal & counting audio speaks
    soundEngineRef.current?.fadeOutAndSuspendMusic();
    setFlipPhase('flipping-out');
    flipTimerRef.current = window.setTimeout(() => {
      setRevealVisible(true);
      setFlipPhase('flipping-in');
      flipTimerRef.current = window.setTimeout(() => {
        setFlipPhase('idle');
        triggerConfetti(true);
        soundEngineRef.current?.playCue(Cue.READY);
        soundEngineRef.current?.playNarration(currentLesson.revealAudio);
        if (prefs.autoSaveGallery) {
          captureCurrentKeepsake({ autoSaved: true, forceRevealLesson: true });
        }
        setGuideStepSignal((n) => n + 1);
      }, 170);
    }, 170);
  }, [
    revealVisible,
    flipPhase,
    triggerConfetti,
    currentLesson,
    prefs.autoSaveGallery,
    captureCurrentKeepsake,
  ]);

  const handleFlipBackToTrace = useCallback(() => {
    if (!revealVisible || flipPhase !== 'idle') return;
    soundEngineRef.current?.stopNarration();
    // Child is starting another drawing/trace: start another random lullaby with smooth fade-in
    soundEngineRef.current?.switchToRandomMusicTrack();
    setFlipPhase('flipping-out');
    flipTimerRef.current = window.setTimeout(() => {
      setRevealVisible(false);
      setBoardResetKey((k) => k + 1);
      setFlipPhase('flipping-in');
      flipTimerRef.current = window.setTimeout(() => {
        setFlipPhase('idle');
      }, 170);
    }, 170);
  }, [revealVisible, flipPhase]);

  const handleSoundCue = useCallback(
    (cue: Cue) => {
      const engine = soundEngineRef.current;
      engine?.playCue(cue);
      if (playing && !prefs.learningSelected && cue === Cue.FINISH) {
        triggerConfetti(true);
        if (prefs.autoSaveGallery) {
          const isFreehand = prefs.mode === DrawMode.FREEHAND;
          window.requestAnimationFrame(() => {
            captureCurrentKeepsake({
              id: isFreehand ? freehandSessionIdRef.current : undefined,
              autoSaved: true,
            });
          });
        }
        if (prefs.sounds) {
          if (speakPictureTimerRef.current !== null) {
            window.clearTimeout(speakPictureTimerRef.current);
          }
          const picName = currentPicture.name;
          speakPictureTimerRef.current = window.setTimeout(() => {
            speakPictureTimerRef.current = null;
            soundEngineRef.current?.speakPictureName(picName);
          }, 650);
        }
      }
    },
    [
      playing,
      prefs.learningSelected,
      prefs.sounds,
      prefs.autoSaveGallery,
      prefs.mode,
      currentPicture.name,
      triggerConfetti,
      captureCurrentKeepsake,
    ],
  );

  const handlePencilSound = useCallback((active: boolean) => {
    soundEngineRef.current?.setPencil(active);
  }, []);

  const handleBoardStatusChange = useCallback(
    (status: BoardStatus) => {
      setBoardStatus(status);
      setGuideStepSignal((n) => n + 1);
      if (playing && prefs.learningSelected && status.traceComplete && !revealVisible) {
        handleRevealLesson();
      }
    },
    [playing, prefs.learningSelected, revealVisible, handleRevealLesson],
  );

  const flushFreehandAutoSave = useCallback(() => {
    if (
      prefs.autoSaveGallery &&
      !prefs.learningSelected &&
      prefs.mode === DrawMode.FREEHAND &&
      boardRef.current?.hasFreehandInk()
    ) {
      captureCurrentKeepsake({
        id: freehandSessionIdRef.current,
        autoSaved: true,
      });
    }
  }, [prefs.autoSaveGallery, prefs.learningSelected, prefs.mode, captureCurrentKeepsake]);

  const openParentMenu = useCallback(() => {
    flushFreehandAutoSave();
    clearTimers();
    boardRef.current?.cancelTouch();
    soundEngineRef.current?.stopEffects();
    soundEngineRef.current?.stopNarration();
    setPlaying(false);
    setRevealVisible(false);
    setFlipPhase('idle');
    setTouchHeld(false);
    setShelf(Math.floor(prefs.page / 10));
  }, [flushFreehandAutoSave, clearTimers, prefs.page]);

  const exitPlaySession = useCallback(() => {
    flushFreehandAutoSave();
    clearTimers();
    boardRef.current?.cancelTouch();
    soundEngineRef.current?.stopEffects();
    soundEngineRef.current?.stopNarration();
    setPlaying(false);
    setSessionActive(false);
    setRevealVisible(false);
    setFlipPhase('idle');
    setTouchHeld(false);
    setBoardResetKey((k) => k + 1);
  }, [flushFreehandAutoSave, clearTimers]);

  const startPlay = useCallback(() => {
    soundEngineRef.current?.unlock();
    clearTimers();
    freehandSessionIdRef.current = `fh-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;
    setSessionActive(true);
    setPlaying(true);
    setRevealVisible(false);
    setFlipPhase('idle');
    setBoardResetKey((k) => k + 1);
    setGuideStepSignal((n) => n + 1);
    // Start a fresh random soothing lullaby with smooth fade across every play mode
    soundEngineRef.current?.setPlaying(true, { deferMusicSync: true });
    soundEngineRef.current?.switchToRandomMusicTrack();
  }, [clearTimers]);

  const handlePickSwatch = useCallback((swatch: Swatch) => {
    soundEngineRef.current?.unlock();
    soundEngineRef.current?.speakSwatchName(swatch.name);
    boardRef.current?.pickColor(swatch.color);
  }, []);

  const handleNextPicture = useCallback(() => {
    flushFreehandAutoSave();
    clearTimers();
    soundEngineRef.current?.stopNarration();
    freehandSessionIdRef.current = `fh-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;
    const nextIdx = (prefs.page + 1) % pictures.length;
    updatePrefs((p) => ({ ...p, page: nextIdx }));
    setShelf(Math.floor(nextIdx / 10));
    setBoardResetKey((k) => k + 1);
    // Smoothly fade and switch to a different random lullaby for the new drawing
    soundEngineRef.current?.switchToRandomMusicTrack();
  }, [flushFreehandAutoSave, clearTimers, prefs.page, pictures.length, updatePrefs]);

  const handleRestartColoringLevel = useCallback(() => {
    clearTimers();
    soundEngineRef.current?.unlock();
    soundEngineRef.current?.stopNarration();
    soundEngineRef.current?.playCue(Cue.SWATCH);
    freehandSessionIdRef.current = `fh-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;
    setBoardResetKey((k) => k + 1);
    setGuideStepSignal((n) => n + 1);
    soundEngineRef.current?.switchToRandomMusicTrack();
  }, [clearTimers]);

  const handleFinishFreehand = useCallback(() => {
    soundEngineRef.current?.unlock();
    boardRef.current?.finishFreehand();
  }, []);

  const handleCompletedPictureTap = useCallback(() => {
    soundEngineRef.current?.unlock();
    soundEngineRef.current?.speakPictureName(currentPicture.name);
  }, [currentPicture.name]);

  const handleNextLesson = useCallback(() => {
    clearTimers();
    soundEngineRef.current?.stopNarration();
    const isLast = currentLessonIndex >= currentLessonList.length - 1;
    if (isLast) {
      openParentMenu();
      return;
    }
    const nextIdx = currentLessonIndex + 1;
    updatePrefs((p) =>
      p.learningBook === LearningBookId.ABC
        ? { ...p, learningAbcLesson: nextIdx }
        : { ...p, learningNumbersLesson: nextIdx },
    );
    setRevealVisible(false);
    setFlipPhase('idle');
    setBoardResetKey((k) => k + 1);
    soundEngineRef.current?.switchToRandomMusicTrack();
  }, [clearTimers, currentLessonIndex, currentLessonList.length, openParentMenu, updatePrefs]);

  const handleReplayLessonAudio = useCallback(() => {
    soundEngineRef.current?.unlock();
    if (!prefs.sounds) return;
    soundEngineRef.current?.playNarration(
      revealVisible ? currentLesson.revealAudio : currentLesson.introAudio,
    );
  }, [prefs.sounds, revealVisible, currentLesson]);

  const handleSpeakReveal = useCallback(() => {
    soundEngineRef.current?.unlock();
    if (!prefs.sounds) return;
    soundEngineRef.current?.playNarration(currentLesson.revealAudio);
  }, [prefs.sounds, currentLesson]);

  const handleItemCounted = useCallback((count: number) => {
    soundEngineRef.current?.unlock();
    soundEngineRef.current?.speakCount(count);
  }, []);

  // FingerGuide target locator matching PlayActivity.locateFinger()
  const locateFinger = useCallback(
    (t: number, stageRect: DOMRect): Point | null => {
      if (!playing) return null;

      // Priority 1: Suggested swatch on full-screen Color Picker
      if (!prefs.learningSelected && boardStatus.choosing) {
        if (!suggestedButtonRef.current) return null;
        const rect = suggestedButtonRef.current.getBoundingClientRect();
        if (rect.width <= 0) return null;
        return {
          x: rect.left - stageRect.left + rect.width * 0.5,
          y: rect.top - stageRect.top + rect.height * 0.5 - 12 * (1 - t),
        };
      }

      // Priority 2: Next picture arrow button when coloring is done
      if (!prefs.learningSelected && boardStatus.done && nextButtonRef.current) {
        const rect = nextButtonRef.current.getBoundingClientRect();
        if (rect.width <= 0) return null;
        return {
          x: rect.left - stageRect.left + rect.width * 0.5,
          y: rect.top - stageRect.top + rect.height * 0.5 - 12 * (1 - t),
        };
      }

      // Priority 3: Active drawing board guide point
      const boardHandle = boardRef.current;
      const canvas = boardHandle?.getCanvasElement();
      if (!boardHandle || !canvas) return null;
      const pt = boardHandle.getGuidePoint(t);
      if (!pt) return null;
      const rect = canvas.getBoundingClientRect();
      return {
        x: rect.left - stageRect.left + pt.x,
        y: rect.top - stageRect.top + pt.y,
      };
    },
    [playing, prefs.learningSelected, boardStatus.choosing, boardStatus.done],
  );

  const fingerVisible =
    playing &&
    !(prefs.learningSelected && (boardStatus.showingSymbol || revealVisible || flipPhase !== 'idle'));
  const fingerContinuous =
    playing &&
    !boardStatus.choosing &&
    !boardStatus.done &&
    !revealVisible &&
    boardStatus.guidesFollowing;

  // Parent Menu Screen
  if (!playing) {
    return (
      <>
        <ParentMenu
          sessionActive={sessionActive}
          pictures={pictures}
          learningBooks={learningBooks}
          learningSelected={prefs.learningSelected}
          pageIndex={prefs.page}
          shelf={shelf}
          coloringMode={prefs.mode}
          learningBook={prefs.learningBook}
          learningIndex={currentLessonIndex}
          learningMode={learningMode}
          soundsEnabled={prefs.sounds}
          musicEnabled={prefs.music}
          darkMode={prefs.darkMode}
          autoSaveGallery={prefs.autoSaveGallery}
          galleryCount={galleryItems.length}
          onSelectSection={(learning) => updatePrefs((p) => ({ ...p, learningSelected: learning }))}
          onChangeShelf={setShelf}
          onSelectPage={(idx) => {
            updatePrefs((p) => ({ ...p, page: idx }));
            setShelf(Math.floor(idx / 10));
          }}
          onSelectColoringMode={(mode) => updatePrefs((p) => ({ ...p, mode }))}
          onSelectLearningBook={(book) => updatePrefs((p) => ({ ...p, learningBook: book }))}
          onSelectLesson={(idx) =>
            updatePrefs((p) =>
              p.learningBook === LearningBookId.ABC
                ? { ...p, learningAbcLesson: idx }
                : { ...p, learningNumbersLesson: idx },
            )
          }
          onSelectLearningMode={(mode) =>
            updatePrefs((p) => ({ ...p, learningFollow: mode === DrawMode.FOLLOW }))
          }
          onToggleSounds={() => {
            soundEngineRef.current?.unlock();
            const next = !prefs.sounds;
            updatePrefs((p) => ({ ...p, sounds: next }));
            if (next) {
              soundEngineRef.current?.setSoundsEnabled(true);
              soundEngineRef.current?.playCue(Cue.SWATCH);
            }
          }}
          onToggleMusic={() => {
            soundEngineRef.current?.unlock();
            updatePrefs((p) => ({ ...p, music: !p.music }));
          }}
          onToggleDarkMode={handleToggleDarkMode}
          onToggleAutoSaveGallery={handleToggleAutoSaveGallery}
          onOpenGallery={() => setGalleryOpen(true)}
          onStartPlay={startPlay}
          onExitPlay={exitPlaySession}
        />

        {galleryOpen && (
          <GalleryModal
            items={galleryItems}
            autoSaveEnabled={prefs.autoSaveGallery}
            onToggleAutoSave={handleToggleAutoSaveGallery}
            onDeleteItem={handleDeleteGalleryItem}
            onClose={() => setGalleryOpen(false)}
          />
        )}
      </>
    );
  }

  // Active Play Stage (Coloring or Learning)
  const cardTransform =
    flipPhase === 'flipping-out'
      ? revealVisible
        ? 'rotateY(-90deg)'
        : 'rotateY(90deg)'
      : undefined;

  const showFreehandTools = !prefs.learningSelected && boardStatus.freehand && !boardStatus.done;
  const showColoringDoneFooter = !prefs.learningSelected && boardStatus.done;
  const showColoringFooter = showFreehandTools || showColoringDoneFooter;
  const showLearningFooter = prefs.learningSelected && revealVisible && flipPhase === 'idle';
  const isLastLesson = currentLessonIndex >= currentLessonList.length - 1;

  const musicState = !prefs.music
    ? 'off'
    : soundEngineRef.current?.musicSuspended
      ? 'suspended'
      : 'playing';
  const currentMusicTrack = soundEngineRef.current?.getCurrentTrackIndex() ?? -1;

  return (
    <div
      data-testid="play-stage"
      data-section={prefs.learningSelected ? 'learning' : 'coloring'}
      data-music-state={musicState}
      data-music-track={currentMusicTrack}
      data-state={
        prefs.learningSelected
          ? revealVisible
            ? 'reveal'
            : boardStatus.showingSymbol
              ? 'intro'
              : 'tracing'
          : boardStatus.choosing
            ? 'choosing'
            : boardStatus.done
              ? 'done'
              : 'drawing'
      }
      className="relative w-full h-full lc-studio-bg overflow-hidden flex flex-col px-3 py-2 gap-2"
      onPointerDownCapture={() => {
        soundEngineRef.current?.unlock();
        setTouchHeld(true);
      }}
      onPointerUpCapture={() => setTouchHeld(false)}
      onPointerCancelCapture={() => setTouchHeld(false)}
    >
      {/* Main Play Layout (hidden behind Color Picker when choosing) */}
      <div
        className={`flex-1 flex flex-col min-h-0 gap-2 ${
          !prefs.learningSelected && boardStatus.choosing ? 'invisible' : 'visible'
        }`}
      >
        <PlayToolbar
          title={
            prefs.learningSelected ? (
              <span className="text-[25px] font-extrabold text-[var(--lc-ink)] leading-none">
                {prefs.learningBook === LearningBookId.ABC ? 'ABC' : '123'}
              </span>
            ) : (
              <div className="w-full min-w-0 flex flex-col items-center">
                <span className="text-[20px] sm:text-[23px] font-extrabold text-[var(--lc-ink)] leading-tight text-center line-clamp-2 max-w-full">
                  {currentPicture.name}
                </span>
                <span
                  aria-label={`Picture ${prefs.page + 1} of ${pictures.length}`}
                  className="text-[13px] font-semibold text-[var(--lc-ink-muted)] leading-tight"
                >
                  {boardStatus.done
                    ? `★ ${prefs.page + 1} / ${pictures.length} · Tap picture to hear`
                    : `★ ${prefs.page + 1} / ${pictures.length}`}
                </span>
              </div>
            )
          }
          darkMode={prefs.darkMode}
          onToggleDarkMode={handleToggleDarkMode}
          onCaptureSnapshot={handleToolbarCamera}
          showReplay={prefs.learningSelected}
          replayEnabled={prefs.sounds}
          onReplay={handleReplayLessonAudio}
          onHome={openParentMenu}
        />

        {/* Paper Drawing / Reveal Card */}
        <div className="relative flex-1 min-h-0 w-full lc-card-stage">
          <div
            className="w-full h-full rounded-[24px] bg-[var(--lc-canvas-paper)] border border-[var(--lc-border)] shadow-sm overflow-hidden lc-card-flip"
            style={cardTransform ? { transform: cardTransform } : undefined}
          >
            {prefs.learningSelected && revealVisible ? (
              <LessonRevealCard
                lesson={currentLesson}
                darkMode={prefs.darkMode}
                onItemCounted={
                  prefs.learningBook === LearningBookId.NUMBERS ? handleItemCounted : undefined
                }
                onSpeakReveal={handleSpeakReveal}
              />
            ) : (
              <DrawingBoardCanvas
                ref={boardRef}
                mode={prefs.learningSelected ? learningMode : prefs.mode}
                picture={prefs.learningSelected ? undefined : currentPicture}
                pageIndex={prefs.page}
                lesson={prefs.learningSelected ? currentLesson : undefined}
                resetKey={boardResetKey}
                darkMode={prefs.darkMode}
                onSoundCue={handleSoundCue}
                onPencilSound={handlePencilSound}
                onStatusChange={handleBoardStatusChange}
                onPointerTouch={setTouchHeld}
                onCompletedTap={handleCompletedPictureTap}
                onFreehandStrokeEnd={handleFreehandStrokeEnd}
              />
            )}
          </div>

          {/* Subtle shutter flash when capturing a keepsake snapshot */}
          {shutterFlash && (
            <div
              aria-hidden="true"
              className="pointer-events-none absolute inset-0 rounded-[26px] bg-white/60 transition-opacity duration-200"
            />
          )}
        </div>

        {/* Footer for Freehand Swatches + Child-Safe Finish, Coloring Done + Share, or Learning Reveal + Share */}
        {(showColoringFooter || prefs.learningSelected) && (
          <footer
            className={`w-full shrink-0 flex items-center justify-center gap-3 ${
              prefs.learningSelected ? 'h-[64px]' : 'h-[74px]'
            }`}
          >
            {showFreehandTools && (
              <div className="flex items-center justify-center gap-1.5 sm:gap-2 w-full max-w-[740px]">
                {currentPicture.swatches.map((swatch) => {
                  const active = !boardStatus.erasing && boardStatus.selected === swatch.color;
                  const dark = colorLuminance(swatch.color) < 0.38;
                  return (
                    <button
                      key={swatch.name + swatch.color}
                      type="button"
                      aria-label={swatch.name}
                      aria-pressed={active}
                      onClick={() => handlePickSwatch(swatch)}
                      style={{
                        backgroundColor: swatch.color,
                        color: dark ? '#ffffff' : INK_HEX,
                      }}
                      className={`lc-btn lc-btn-swatch flex-1 max-w-[66px] h-[52px] sm:h-[58px] rounded-[17px] border-2 ${
                        prefs.darkMode ? 'border-[#121b2b]' : 'border-[#18243a]'
                      } flex items-center justify-center text-[24px] font-extrabold cursor-pointer ${
                        active ? 'ring-3 ring-[var(--lc-purple)] ring-offset-2 ring-offset-[var(--lc-cream)]' : ''
                      }`}
                    >
                      {active ? '✓' : ''}
                    </button>
                  );
                })}
                <button
                  type="button"
                  data-testid="eraser-btn"
                  aria-label="Eraser"
                  aria-pressed={boardStatus.erasing}
                  onClick={() => boardRef.current?.setErasing()}
                  className={`lc-btn flex-1 max-w-[66px] h-[52px] sm:h-[58px] rounded-[17px] border-0 flex items-center justify-center cursor-pointer ${
                    boardStatus.erasing
                      ? 'lc-btn-primary ring-3 ring-[var(--lc-gold)]/85 ring-offset-2 ring-offset-[var(--lc-cream)]'
                      : 'lc-btn-soft'
                  }`}
                >
                  <img
                    src={assetUrl('assets/eraser.svg')}
                    alt=""
                    aria-hidden="true"
                    className="w-[32px] h-[32px] sm:w-[36px] sm:h-[36px] pointer-events-none select-none drop-shadow-xs"
                  />
                </button>
                <button
                  type="button"
                  data-testid="restart-level-btn"
                  aria-label="Clear drawing"
                  onClick={handleRestartColoringLevel}
                  className="lc-btn lc-btn-soft w-[48px] sm:w-[54px] h-[52px] sm:h-[58px] rounded-[17px] border-0 flex items-center justify-center text-[22px] font-extrabold cursor-pointer shrink-0"
                >
                  ↻
                </button>
                {/* Child-safe Hold-to-Finish button for Freehand mode */}
                <HoldButton
                  idleLabel="✓"
                  idleContent={
                    <span className="flex items-center gap-1 text-[14px] sm:text-[15px] font-extrabold px-1">
                      <span aria-hidden="true">✓</span>
                      <span className="hidden sm:inline">Finish</span>
                    </span>
                  }
                  ariaLabel="Hold to finish freehand drawing and save keepsake"
                  title="Hold to finish drawing"
                  durationMs={1500}
                  onComplete={handleFinishFreehand}
                  variant="primary"
                  testId="freehand-finish-btn"
                  overlayTestId="freehand-finish-overlay"
                  overlayTitle="Finishing Artwork"
                  overlayMessage="Keep holding to finish this drawing, save it to Gallery, and share."
                  overlayReleaseHint="Release to keep drawing"
                  className="w-[54px] sm:w-[98px] h-[52px] sm:h-[58px] rounded-[17px] shrink-0"
                />
              </div>
            )}

            {showColoringDoneFooter && (
              <div className="lc-pop-in flex items-center justify-center gap-2.5 sm:gap-3">
                <button
                  type="button"
                  data-testid="restart-level-btn"
                  aria-label="Restart picture"
                  onClick={handleRestartColoringLevel}
                  className="lc-btn lc-btn-soft h-[56px] px-4 sm:px-5 rounded-[18px] text-[16px] sm:text-[17px] font-extrabold flex items-center justify-center gap-2 cursor-pointer border-0"
                >
                  <span aria-hidden="true" className="text-[20px] leading-none">
                    ↻
                  </span>
                  <span>Again</span>
                </button>
                <button
                  type="button"
                  data-testid="share-keepsake-btn"
                  aria-label="Save and share keepsake"
                  onClick={() => void handleShareCompleted()}
                  className="lc-btn lc-btn-on h-[56px] px-4 sm:px-5 rounded-[18px] text-[16px] sm:text-[17px] font-extrabold flex items-center justify-center gap-2 cursor-pointer border-0"
                >
                  <span aria-hidden="true" className="text-[18px] leading-none">
                    📷
                  </span>
                  <span>Share</span>
                </button>
                <button
                  ref={nextButtonRef}
                  type="button"
                  data-testid="next-level-btn"
                  aria-label={prefs.page === pictures.length - 1 ? 'Play again' : 'Next picture'}
                  onClick={handleNextPicture}
                  className="lc-btn lc-btn-primary h-[56px] px-6 sm:px-7 rounded-[18px] text-[17px] sm:text-[18px] font-extrabold flex items-center justify-center gap-2 cursor-pointer border-0"
                >
                  <span>Next</span>
                  <span aria-hidden="true" className="text-[20px] leading-none">
                    ➜
                  </span>
                </button>
              </div>
            )}

            {showLearningFooter && (
              <div className="lc-pop-in flex items-center justify-center gap-2.5 sm:gap-3">
                <button
                  type="button"
                  data-testid="restart-level-btn"
                  aria-label="Trace again"
                  onClick={handleFlipBackToTrace}
                  className="lc-btn lc-btn-soft h-[54px] px-4 sm:px-5 rounded-[18px] text-[15px] sm:text-[16px] font-extrabold flex items-center justify-center gap-2 cursor-pointer border-0"
                >
                  <span aria-hidden="true" className="text-[19px] leading-none">
                    ↻
                  </span>
                  <span>Trace again</span>
                </button>
                <button
                  type="button"
                  data-testid="share-keepsake-btn"
                  aria-label="Save and share keepsake"
                  onClick={() => void handleShareCompleted()}
                  className="lc-btn lc-btn-on h-[54px] px-4 sm:px-5 rounded-[18px] text-[15px] sm:text-[16px] font-extrabold flex items-center justify-center gap-2 cursor-pointer border-0"
                >
                  <span aria-hidden="true" className="text-[17px] leading-none">
                    📷
                  </span>
                  <span>Share</span>
                </button>
                <button
                  type="button"
                  data-testid="next-level-btn"
                  aria-label={isLastLesson ? 'Finish book' : 'Next lesson'}
                  onClick={handleNextLesson}
                  className="lc-btn lc-btn-primary h-[54px] px-6 sm:px-7 rounded-[18px] text-[16px] sm:text-[17px] font-extrabold flex items-center justify-center gap-2 cursor-pointer border-0"
                >
                  <span>{isLastLesson ? 'Finish' : 'Next'}</span>
                  <span aria-hidden="true" className="text-[19px] leading-none">
                    ➜
                  </span>
                </button>
              </div>
            )}
          </footer>
        )}
      </div>

      {/* Full-Screen Color Picker Overlay */}
      {!prefs.learningSelected && boardStatus.choosing && (
        <ColorPickerOverlay
          swatches={currentPicture.swatches}
          suggestedColor={boardStatus.suggestedColor}
          darkMode={prefs.darkMode}
          onToggleDarkMode={handleToggleDarkMode}
          onPick={handlePickSwatch}
          onHome={openParentMenu}
          suggestedRef={suggestedButtonRef}
        />
      )}

      {/* Non-intrusive snapshot / share confirmation toast */}
      {toastMessage && (
        <div
          data-testid="keepsake-toast"
          role="status"
          aria-live="polite"
          className="lc-pop-in pointer-events-none fixed top-[70px] left-1/2 -translate-x-1/2 z-40 bg-[var(--lc-paper)] border-2 border-[var(--lc-border)] text-[var(--lc-ink)] px-4 py-2 rounded-[16px] shadow-lg text-[14px] font-extrabold flex items-center gap-2"
        >
          <span aria-hidden="true">✓</span>
          <span>{toastMessage}</span>
        </div>
      )}

      {/* Animated Hand Guide Overlay */}
      <FingerGuideOverlay
        visible={fingerVisible}
        continuous={fingerContinuous}
        held={touchHeld}
        stepSignal={guideStepSignal}
        locate={locateFinger}
      />

      {/* Celebratory Confetti Overlay */}
      <ConfettiOverlay burst={confettiBurst} />
    </div>
  );
}

export default App;

