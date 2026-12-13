import React from 'react';
import { Swatch } from '../data/catalog';
import { colorLuminance, INK_HEX } from '../utils/pathMath';
import { PlayToolbar } from './PlayToolbar';

interface ColorPickerOverlayProps {
  swatches: Swatch[];
  suggestedColor: string | null;
  darkMode?: boolean;
  onToggleDarkMode?: () => void;
  onPick: (swatch: Swatch) => void;
  onHome: () => void;
  suggestedRef: React.RefObject<HTMLButtonElement | null>;
}

/**
 * Tactile animated paint-card color picker overlay.
 */
export const ColorPickerOverlay: React.FC<ColorPickerOverlayProps> = ({
  swatches,
  suggestedColor,
  darkMode = false,
  onToggleDarkMode,
  onPick,
  onHome,
  suggestedRef,
}) => {
  return (
    <div
      data-testid="color-picker"
      role="dialog"
      aria-label="Pick a color"
      className="absolute inset-0 z-20 lc-studio-bg px-3 py-2 flex flex-col gap-2"
    >
      <PlayToolbar
        title={
          <div className="flex flex-col items-center">
            <span className="text-[22px] sm:text-[25px] font-extrabold text-[var(--lc-ink)] leading-tight">
              Pick a color
            </span>
          </div>
        }
        darkMode={darkMode}
        onToggleDarkMode={onToggleDarkMode}
        onHome={onHome}
      />

      <div className="flex-1 min-h-0 w-full max-w-[1100px] mx-auto bg-[var(--lc-paper)] border-2 border-[var(--lc-border)] rounded-[28px] p-3 sm:p-4 shadow-sm flex flex-col">
        <div className="grid grid-cols-2 grid-rows-3 sm:grid-cols-3 sm:grid-rows-2 gap-3 sm:gap-4 flex-1 w-full h-full">
          {swatches.map((swatch, idx) => {
            const suggested = swatch.color === suggestedColor;
            const dark = colorLuminance(swatch.color) < 0.38;
            const fgColor = dark ? '#ffffff' : INK_HEX;
            return (
              <button
                key={swatch.name + swatch.color}
                ref={suggested ? suggestedRef : undefined}
                type="button"
                aria-label={suggested ? `${swatch.name}, suggested color` : swatch.name}
                onClick={() => onPick(swatch)}
                style={{
                  backgroundColor: swatch.color,
                  color: fgColor,
                  animationDelay: `${idx * 35}ms`,
                }}
                className={`lc-btn lc-btn-swatch lc-pop-in relative overflow-hidden w-full h-full rounded-[24px] border-[3px] flex flex-col items-center justify-between p-3 sm:p-4 cursor-pointer ${
                  suggested
                    ? 'border-[var(--lc-ink)] ring-4 ring-[var(--lc-gold)]/75 ring-offset-2 ring-offset-[var(--lc-paper)]'
                    : darkMode
                      ? 'border-[#121b2b]/85'
                      : 'border-[#18243a]/85'
                }`}
              >
                {/* Glossy paint highlight sheen */}
                <span
                  aria-hidden="true"
                  className="pointer-events-none absolute top-2.5 left-4 right-4 h-[14px] rounded-full bg-white/30"
                />

                {/* Top right subtle star badge or spacer */}
                <span className="w-full flex justify-end min-h-[24px]">
                  {suggested && (
                    <span
                      aria-hidden="true"
                      className="text-[16px] sm:text-[18px] font-extrabold tracking-wide opacity-95"
                    >
                      Try me!
                    </span>
                  )}
                </span>

                {/* Center focal icon for suggested swatch */}
                <span className="flex-1 flex items-center justify-center">
                  {suggested ? (
                    <span
                      aria-hidden="true"
                      className="lc-star-pulse inline-flex items-center justify-center w-[64px] h-[64px] sm:w-[76px] sm:h-[76px] rounded-full text-[42px] sm:text-[50px] leading-none"
                      style={{
                        backgroundColor: dark ? 'rgba(255,255,255,0.2)' : 'rgba(48,41,64,0.1)',
                      }}
                    >
                      ★
                    </span>
                  ) : (
                    <span
                      aria-hidden="true"
                      className="w-[34px] h-[34px] rounded-full opacity-20"
                      style={{
                        backgroundColor: dark ? '#ffffff' : '#18243a',
                      }}
                    />
                  )}
                </span>

                {/* Crisp high-contrast color name label */}
                <span
                  className="relative z-10 text-[17px] sm:text-[20px] font-extrabold tracking-tight leading-none px-3 py-1 rounded-[12px]"
                  style={{
                    backgroundColor: dark ? 'rgba(0, 0, 0, 0.22)' : 'rgba(255, 255, 255, 0.55)',
                  }}
                >
                  {swatch.name}
                </span>
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );
};
