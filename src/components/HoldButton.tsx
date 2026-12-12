import React, { useEffect, useRef, useState } from 'react';

interface HoldButtonProps {
  idleLabel: string;
  idleContent?: React.ReactNode;
  ariaLabel: string;
  title?: string;
  durationMs: number;
  onComplete: () => void;
  overlayTitle?: string;
  overlayMessage?: string;
  overlayReleaseHint?: string;
  testId?: string;
  overlayTestId?: string;
  variant?: 'soft' | 'primary';
  ariaPressed?: boolean;
  className?: string;
}

/**
 * Tactile press-and-hold button with live fill progress bar and an optional
 * centered overlay card so the countdown and action warning stay visible above the user's finger.
 */
export const HoldButton: React.FC<HoldButtonProps> = ({
  idleLabel,
  idleContent,
  ariaLabel,
  title,
  durationMs,
  onComplete,
  overlayTitle,
  overlayMessage,
  overlayReleaseHint = 'Release to stay and keep playing',
  testId = 'home-hold-btn',
  overlayTestId = 'home-hold-overlay',
  variant = 'soft',
  ariaPressed,
  className = '',
}) => {
  const [countdown, setCountdown] = useState<string | null>(null);
  const [holdFraction, setHoldFraction] = useState<number>(0);
  const startedRef = useRef<number>(-1);
  const timerRef = useRef<number | null>(null);
  const pointerIdRef = useRef<number>(-1);
  const onCompleteRef = useRef(onComplete);
  onCompleteRef.current = onComplete;

  const reset = () => {
    startedRef.current = -1;
    pointerIdRef.current = -1;
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    setCountdown(null);
    setHoldFraction(0);
  };

  useEffect(() => reset, []);

  const tick = () => {
    if (startedRef.current < 0) return;
    const elapsed = performance.now() - startedRef.current;
    const left = durationMs - elapsed;
    if (left <= 0) {
      reset();
      onCompleteRef.current();
      return;
    }
    setCountdown(String(Math.ceil(left / 1000)));
    setHoldFraction(Math.min(1, elapsed / durationMs));
    timerRef.current = window.setTimeout(tick, Math.min(left, 50));
  };

  const handlePointerDown = (e: React.PointerEvent<HTMLButtonElement>) => {
    e.stopPropagation();
    if (pointerIdRef.current !== -1) {
      reset();
      return;
    }
    pointerIdRef.current = e.pointerId;
    try {
      e.currentTarget.setPointerCapture(e.pointerId);
    } catch {
      // Ignore synthetic events without active pointer
    }
    startedRef.current = performance.now();
    tick();
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLButtonElement>) => {
    if (pointerIdRef.current !== e.pointerId || startedRef.current < 0) return;
    const rect = e.currentTarget.getBoundingClientRect();
    const inside =
      e.clientX >= rect.left &&
      e.clientX <= rect.right &&
      e.clientY >= rect.top &&
      e.clientY <= rect.bottom;
    if (!inside) reset();
  };

  const handlePointerUp = (e: React.PointerEvent<HTMLButtonElement>) => {
    if (pointerIdRef.current !== e.pointerId) return;
    const complete =
      startedRef.current >= 0 && performance.now() - startedRef.current >= durationMs;
    reset();
    if (complete) onCompleteRef.current();
  };

  const handleKeyDown = (e: React.KeyboardEvent<HTMLButtonElement>) => {
    if (e.key === 'Enter' || e.key === ' ') {
      e.preventDefault();
      if (startedRef.current < 0) {
        startedRef.current = performance.now();
        tick();
      }
    }
  };

  const handleKeyUp = (e: React.KeyboardEvent<HTMLButtonElement>) => {
    if (e.key === 'Enter' || e.key === ' ') {
      e.preventDefault();
      reset();
    }
  };

  const holding = countdown !== null;
  const ringRadius = 30;
  const ringCircumference = 2 * Math.PI * ringRadius;
  const ringDashOffset = ringCircumference * (1 - holdFraction);
  const variantClass = variant === 'primary' ? 'lc-btn-primary' : 'lc-btn-soft';

  return (
    <>
      <button
        type="button"
        data-testid={testId}
        aria-label={ariaLabel}
        aria-pressed={ariaPressed}
        title={title}
        data-pressed={holding ? 'true' : undefined}
        onPointerDown={handlePointerDown}
        onPointerMove={handlePointerMove}
        onPointerUp={handlePointerUp}
        onPointerCancel={reset}
        onBlur={reset}
        onKeyDown={handleKeyDown}
        onKeyUp={handleKeyUp}
        className={`lc-btn ${variantClass} overflow-hidden w-[54px] h-[48px] rounded-[18px] font-bold flex items-center justify-center select-none cursor-pointer border-0 ${className}`}
      >
        {/* Live hold fill indicator inside button */}
        {holding && (
          <span
            aria-hidden="true"
            className={`absolute inset-x-0 bottom-0 pointer-events-none transition-[height] duration-75 ${
              variant === 'primary' ? 'bg-white/25' : 'bg-[var(--lc-purple)]/30'
            }`}
            style={{ height: `${Math.round(holdFraction * 100)}%` }}
          />
        )}
        <span
          className={`relative z-10 flex items-center justify-center gap-1.5 ${
            holding
              ? variant === 'primary'
                ? 'text-[22px] font-extrabold text-white'
                : 'text-[22px] font-extrabold text-[var(--lc-ink)]'
              : 'text-[24px] leading-none'
          }`}
        >
          {holding ? countdown : (idleContent ?? idleLabel)}
        </span>
      </button>

      {/* Finger-safe centered hold overlay so timer and action warning are never hidden by thumb */}
      {holding && overlayTitle && (
        <div
          data-testid={overlayTestId}
          role="status"
          aria-live="polite"
          className="fixed inset-0 z-40 pointer-events-none bg-black/35 flex items-center justify-center p-4"
        >
          <div className="lc-pop-in bg-[var(--lc-paper)] border-2 border-[var(--lc-border)] rounded-[28px] max-w-[360px] w-full px-6 py-5 shadow-2xl flex flex-col items-center text-center gap-3">
            {/* Circular countdown gauge */}
            <div className="relative w-[76px] h-[76px] flex items-center justify-center">
              <svg className="w-full h-full -rotate-90" viewBox="0 0 76 76" aria-hidden="true">
                <circle
                  cx="38"
                  cy="38"
                  r={ringRadius}
                  fill="none"
                  stroke="var(--lc-purple-soft)"
                  strokeWidth="7"
                />
                <circle
                  cx="38"
                  cy="38"
                  r={ringRadius}
                  fill="none"
                  stroke="var(--lc-purple)"
                  strokeWidth="7"
                  strokeLinecap="round"
                  strokeDasharray={ringCircumference}
                  strokeDashoffset={ringDashOffset}
                />
              </svg>
              <span
                data-testid={`${overlayTestId}-timer`}
                className="absolute text-[30px] font-extrabold text-[var(--lc-ink)] leading-none tabular-nums"
              >
                {countdown}
              </span>
            </div>

            <div className="flex flex-col gap-1">
              <p className="text-[20px] font-extrabold text-[var(--lc-ink)] m-0 leading-tight">
                {overlayTitle}
              </p>
              {overlayMessage && (
                <p className="text-[14px] font-semibold text-[var(--lc-ink-muted)] m-0 leading-snug">
                  {overlayMessage}
                </p>
              )}
            </div>

            {/* Horizontal hold progress bar */}
            <div className="w-full h-[8px] rounded-full bg-[var(--lc-purple-soft)] overflow-hidden">
              <div
                className="h-full rounded-full bg-[var(--lc-purple)] transition-[width] duration-75"
                style={{ width: `${Math.round(holdFraction * 100)}%` }}
              />
            </div>

            <span className="text-[12px] font-bold text-[var(--lc-ink-muted)]">
              {overlayReleaseHint}
            </span>
          </div>
        </div>
      )}
    </>
  );
};
