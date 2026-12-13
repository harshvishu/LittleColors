import React from 'react';
import { HoldButton } from './HoldButton';

interface PlayToolbarProps {
  title?: React.ReactNode;
  onHome: () => void;
  darkMode?: boolean;
  onToggleDarkMode?: () => void;
  onCaptureSnapshot?: () => void;
  showReplay?: boolean;
  replayEnabled?: boolean;
  onReplay?: () => void;
  overlay?: boolean;
}

export const PlayToolbar: React.FC<PlayToolbarProps> = ({
  title,
  onHome,
  darkMode = false,
  onToggleDarkMode,
  onCaptureSnapshot,
  showReplay = false,
  replayEnabled = true,
  onReplay,
  overlay = false,
}) => {
  return (
    <header
      className={`relative w-full min-h-[56px] flex items-center justify-between shrink-0 ${
        overlay ? 'pointer-events-none' : ''
      }`}
    >
      <div className={`flex items-center gap-2 ${overlay ? 'pointer-events-auto' : ''}`}>
        <HoldButton
          idleLabel="⌂"
          ariaLabel="Hold two seconds for home"
          durationMs={2000}
          onComplete={onHome}
          testId="home-hold-btn"
          overlayTestId="home-hold-overlay"
          overlayTitle="Returning to Home"
          overlayMessage="Keep holding to cancel current progress and open the Home menu."
          overlayReleaseHint="Release to stay and keep playing"
        />
      </div>

      {title && (
        <div
          className={`flex-1 flex flex-col items-center justify-center text-center min-w-0 px-2 ${
            showReplay ? 'pr-2' : ''
          }`}
        >
          {title}
        </div>
      )}

      <div className={`flex items-center gap-2 ${overlay ? 'pointer-events-auto' : ''}`}>
        {showReplay && (
          <button
            type="button"
            aria-label="Replay narration"
            disabled={!replayEnabled}
            onClick={onReplay}
            className="lc-btn lc-btn-soft w-[50px] sm:w-[54px] h-[48px] rounded-[18px] text-[20px] font-bold flex items-center justify-center cursor-pointer disabled:opacity-40 disabled:cursor-not-allowed border-0"
          >
            ♫
          </button>
        )}
        {onCaptureSnapshot && (
          <button
            type="button"
            data-testid="toolbar-camera-btn"
            aria-label="Save snapshot to gallery"
            title="Save snapshot to gallery"
            onClick={onCaptureSnapshot}
            className="lc-btn lc-btn-soft w-[50px] sm:w-[54px] h-[48px] rounded-[18px] flex items-center justify-center cursor-pointer border-0"
          >
            <svg
              width="24"
              height="24"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              strokeWidth="2.2"
              strokeLinecap="round"
              strokeLinejoin="round"
              aria-hidden="true"
            >
              <path d="M4 8.5A2.5 2.5 0 0 1 6.5 6H8l1.4-2h5.2L16 6h1.5A2.5 2.5 0 0 1 20 8.5v9A2.5 2.5 0 0 1 17.5 20h-11A2.5 2.5 0 0 1 4 17.5v-9Z" />
              <circle cx="12" cy="13" r="3.5" />
            </svg>
          </button>
        )}
        {onToggleDarkMode && (
          <HoldButton
            idleLabel={darkMode ? '☀' : '🌙'}
            ariaLabel={
              darkMode
                ? 'Hold to switch to light mode'
                : 'Hold to switch to dark mode'
            }
            title={
              darkMode
                ? 'Hold to switch to light mode'
                : 'Hold to switch to dark mode'
            }
            ariaPressed={darkMode}
            durationMs={1200}
            onComplete={onToggleDarkMode}
            testId="toolbar-theme-btn"
            overlayTestId="theme-hold-overlay"
            overlayTitle={darkMode ? 'Switching to Light Mode' : 'Switching to Dark Mode'}
            overlayMessage="Keep holding to adjust screen brightness. Your drawing stays safe."
            overlayReleaseHint="Release to keep current theme"
            className="w-[50px] sm:w-[54px]"
          />
        )}
      </div>
    </header>
  );
};
