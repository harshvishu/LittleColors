import { slugifyName } from '../utils/pathMath';

const BASE_URL =
  (typeof import.meta !== 'undefined' &&
    (import.meta as unknown as { env?: { BASE_URL?: string } }).env?.BASE_URL) ||
  '/';

export function assetUrl(relativePath: string): string {
  const normalizedBase = BASE_URL.endsWith('/') ? BASE_URL : `${BASE_URL}/`;
  return `${normalizedBase}${relativePath.replace(/^\/+/, '')}`;
}

export enum Cue {
  TOUCH = 'touch',
  SWATCH = 'swatch',
  READY = 'ready',
  FINISH = 'finish',
}

const CUE_URLS: Record<Cue, string> = {
  [Cue.TOUCH]: assetUrl('audio/raw/touch.wav'),
  [Cue.SWATCH]: assetUrl('audio/raw/swatch.wav'),
  [Cue.READY]: assetUrl('audio/raw/ready.wav'),
  [Cue.FINISH]: assetUrl('audio/raw/finish.wav'),
};

const PENCIL_URL = assetUrl('audio/raw/pencil.wav');

export const MUSIC_TRACK_URLS: readonly string[] = [
  assetUrl('audio/raw/lullaby.wav'),
  assetUrl('audio/raw/lullaby_starlight.wav'),
  assetUrl('audio/raw/lullaby_cradle.wav'),
  assetUrl('audio/raw/lullaby_kalimba.wav'),
  assetUrl('audio/raw/lullaby_meadow.wav'),
];

// Volume balance: sound cues and narration are 50% lower than background music
export const MUSIC_VOLUME = 0.5;
export const MUSIC_DUCKED_VOLUME = 0.34;
export const SOUND_CUE_VOLUME = 0.25;
export const PENCIL_VOLUME = 0.18;
export const NARRATION_VOLUME = 0.25;

const MUSIC_FADE_OUT_MS = 650;
const MUSIC_QUICK_FADE_OUT_MS = 220;
const MUSIC_FADE_IN_MS = 850;
const MUSIC_FADE_STEP_MS = 30;

/**
 * Picks a random track index different from currentIndex whenever more than one track exists.
 */
export function pickRandomMusicTrackIndex(
  totalTracks: number,
  currentIndex: number,
  rng: () => number = Math.random,
): number {
  if (totalTracks <= 1) return 0;
  const normalizedCurrent =
    currentIndex >= 0 && currentIndex < totalTracks ? currentIndex : -1;
  if (normalizedCurrent === -1) {
    return Math.min(totalTracks - 1, Math.floor(rng() * totalTracks));
  }
  const offset = 1 + Math.min(totalTracks - 2, Math.floor(rng() * (totalTracks - 1)));
  return (normalizedCurrent + offset) % totalTracks;
}

/**
 * Music and Sound effects are independent toggles: turning off Sound must NOT stop Music.
 * Music is active in all play modes unless the user turned Music off or it is temporarily
 * suspended for learning completion narration.
 */
export function shouldPlayMusic(
  playing: boolean,
  musicEnabled: boolean,
  musicSuspended = false,
): boolean {
  return playing && musicEnabled && !musicSuspended;
}

/**
 * Computes lullaby volume based on whether voice narration is currently speaking.
 */
export function targetMusicVolume(speaking: boolean): number {
  return speaking ? MUSIC_DUCKED_VOLUME : MUSIC_VOLUME;
}

/**
 * Web Audio + HTMLAudio sound engine replicating PlaySounds.kt, LessonNarration.kt,
 * and PlayActivity.syncMusic() with independent Music/Sound toggles and balanced mixing.
 */
export class SoundEngine {
  private ctx: AudioContext | null = null;
  private buffers = new Map<string, AudioBuffer>();
  private loading = new Map<string, Promise<AudioBuffer | null>>();

  private pencilSource: AudioBufferSourceNode | null = null;
  private pencilGain: GainNode | null = null;
  private pencilWanted = false;
  private pencilStopTimer: number | null = null;

  private activeCueSource: AudioBufferSourceNode | null = null;
  private lastTouchMs = -1000;

  private lullabyAudio: HTMLAudioElement | null = null;
  private fadingOutAudios = new Set<{ audio: HTMLAudioElement; timer: number }>();
  private fadeInTimer: number | null = null;
  private fadeInProgress = 1;
  private currentTrackIndex = -1;
  private narrationAudio: HTMLAudioElement | null = null;
  private speaking = false;

  private _soundsEnabled = true;
  private _musicEnabled = true;
  private _playing = false;
  private _musicSuspended = false;

  getCurrentTrackIndex(): number {
    return this.currentTrackIndex;
  }

  getTrackCount(): number {
    return MUSIC_TRACK_URLS.length;
  }

  get soundsEnabled(): boolean {
    return this._soundsEnabled;
  }

  get musicEnabled(): boolean {
    return this._musicEnabled;
  }

  get musicSuspended(): boolean {
    return this._musicSuspended;
  }

  isMusicActive(): boolean {
    return this.lullabyAudio !== null && shouldPlayMusic(this._playing, this._musicEnabled, this._musicSuspended);
  }

  setSoundsEnabled(enabled: boolean): void {
    this._soundsEnabled = enabled;
    if (!enabled) {
      this.stopEffects();
      this.stopNarration();
    }
    this.syncMusic();
  }

  setMusicEnabled(enabled: boolean): void {
    this._musicEnabled = enabled;
    this.syncMusic();
  }

  setPlaying(playing: boolean, options?: { deferMusicSync?: boolean }): void {
    this._playing = playing;
    if (!playing) {
      this._musicSuspended = false;
      this.stopEffects();
      this.stopNarration();
    }
    if (!options?.deferMusicSync) {
      this.syncMusic();
    }
  }

  unlock(): void {
    const ctx = this.ensureContext();
    if (ctx && ctx.state === 'suspended') {
      ctx.resume().catch(() => {});
    }
    // Preload short sound cues lazily on first user gesture
    for (const url of Object.values(CUE_URLS)) {
      void this.loadBuffer(url);
    }
    void this.loadBuffer(PENCIL_URL);
    this.syncMusic();
  }

  private ensureContext(): AudioContext | null {
    if (typeof window === 'undefined') return null;
    if (!this.ctx) {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (AudioCtx) {
        this.ctx = new AudioCtx();
      }
    }
    return this.ctx;
  }

  private async loadBuffer(url: string): Promise<AudioBuffer | null> {
    const existing = this.buffers.get(url);
    if (existing) return existing;
    const inflight = this.loading.get(url);
    if (inflight) return inflight;

    const promise = (async () => {
      try {
        const ctx = this.ensureContext();
        if (!ctx) return null;
        const res = await fetch(url);
        if (!res.ok) return null;
        const arr = await res.arrayBuffer();
        const decoded = await ctx.decodeAudioData(arr);
        this.buffers.set(url, decoded);
        if (url === PENCIL_URL && this.pencilWanted) {
          this.setPencil(true);
        }
        return decoded;
      } catch {
        return null;
      } finally {
        this.loading.delete(url);
      }
    })();

    this.loading.set(url, promise);
    return promise;
  }

  playCue(cue: Cue): void {
    if (!this._soundsEnabled) return;
    const now = performance.now();
    if (cue === Cue.TOUCH && now - this.lastTouchMs < 450) return;
    if (cue === Cue.TOUCH) this.lastTouchMs = now;

    const ctx = this.ensureContext();
    if (!ctx) return;
    if (ctx.state === 'suspended') {
      ctx.resume().catch(() => {});
    }

    const url = CUE_URLS[cue];
    const buffer = this.buffers.get(url);
    if (!buffer) {
      void this.loadBuffer(url);
      return;
    }

    try {
      this.activeCueSource?.stop();
    } catch {
      // Ignore already stopped source
    }
    const source = ctx.createBufferSource();
    const gain = ctx.createGain();
    source.buffer = buffer;
    gain.gain.value = SOUND_CUE_VOLUME;
    source.connect(gain);
    gain.connect(ctx.destination);
    source.start();
    this.activeCueSource = source;
  }

  setPencil(active: boolean): void {
    const wanted = active && this._soundsEnabled;
    const changed = wanted !== this.pencilWanted;
    this.pencilWanted = wanted;

    const ctx = this.ensureContext();
    if (!ctx) return;

    if (this.pencilStopTimer !== null) {
      window.clearTimeout(this.pencilStopTimer);
      this.pencilStopTimer = null;
    }

    if (wanted && !this.pencilSource) {
      const buffer = this.buffers.get(PENCIL_URL);
      if (!buffer) {
        void this.loadBuffer(PENCIL_URL);
        return;
      }
      if (ctx.state === 'suspended') {
        ctx.resume().catch(() => {});
      }
      const source = ctx.createBufferSource();
      const gain = ctx.createGain();
      source.buffer = buffer;
      source.loop = true;
      gain.gain.setValueAtTime(0.0001, ctx.currentTime);
      gain.gain.linearRampToValueAtTime(PENCIL_VOLUME, ctx.currentTime + 0.085);
      source.connect(gain);
      gain.connect(ctx.destination);
      source.start();
      this.pencilSource = source;
      this.pencilGain = gain;
    } else if (changed && this.pencilSource && this.pencilGain) {
      const now = ctx.currentTime;
      this.pencilGain.gain.cancelScheduledValues(now);
      this.pencilGain.gain.setValueAtTime(this.pencilGain.gain.value, now);
      if (wanted) {
        this.pencilGain.gain.linearRampToValueAtTime(PENCIL_VOLUME, now + 0.085);
      } else {
        this.pencilGain.gain.linearRampToValueAtTime(0.0001, now + 0.115);
        this.pencilStopTimer = window.setTimeout(() => {
          this.stopPencilImmediate();
        }, 125);
      }
    }
  }

  private stopPencilImmediate(): void {
    if (this.pencilStopTimer !== null) {
      window.clearTimeout(this.pencilStopTimer);
      this.pencilStopTimer = null;
    }
    if (this.pencilSource) {
      try {
        this.pencilSource.stop();
      } catch {
        // Ignore
      }
      this.pencilSource.disconnect();
      this.pencilSource = null;
    }
    if (this.pencilGain) {
      this.pencilGain.disconnect();
      this.pencilGain = null;
    }
  }

  stopEffects(): void {
    this.pencilWanted = false;
    this.stopPencilImmediate();
    if (this.activeCueSource) {
      try {
        this.activeCueSource.stop();
      } catch {
        // Ignore
      }
      this.activeCueSource = null;
    }
  }

  playNarration(url: string): void {
    if (!this._soundsEnabled) return;
    this.stopNarration();

    const audio = new Audio(url);
    audio.volume = NARRATION_VOLUME;
    this.narrationAudio = audio;
    const finish = () => {
      if (this.narrationAudio === audio) {
        this.narrationAudio = null;
        this.setSpeaking(false);
      }
    };
    audio.addEventListener('ended', finish);
    audio.addEventListener('error', finish);
    this.setSpeaking(true);
    audio.play().catch(finish);
  }

  speakPictureName(pictureName: string): void {
    this.playNarration(assetUrl(`audio/coloring/speech/${slugifyName(pictureName)}.wav`));
  }

  speakSwatchName(swatchName: string): void {
    this.playNarration(assetUrl(`audio/coloring/colors/${slugifyName(swatchName)}.wav`));
  }

  speakCount(n: number): void {
    this.playNarration(assetUrl(`audio/learning/speech/count_${n}.wav`));
  }

  stopNarration(): void {
    const prev = this.narrationAudio;
    if (!prev) return;
    this.narrationAudio = null;
    prev.pause();
    prev.src = '';
    this.setSpeaking(false);
  }

  private setSpeaking(speaking: boolean): void {
    this.speaking = speaking;
    if (this.lullabyAudio) {
      this.lullabyAudio.volume = targetMusicVolume(speaking) * this.fadeInProgress;
    }
  }

  private clearFadeInTimer(): void {
    if (this.fadeInTimer !== null) {
      window.clearInterval(this.fadeInTimer);
      this.fadeInTimer = null;
    }
  }

  private fadeOutAndStop(audio: HTMLAudioElement, durationMs = MUSIC_FADE_OUT_MS): void {
    if (audio.paused || audio.volume <= 0.005) {
      audio.pause();
      audio.src = '';
      return;
    }
    const startVol = audio.volume;
    const startTime = performance.now();
    const entry = { audio, timer: 0 };
    entry.timer = window.setInterval(() => {
      const progress = Math.min(1, (performance.now() - startTime) / durationMs);
      audio.volume = Math.max(0, startVol * (1 - progress));
      if (progress >= 1) {
        window.clearInterval(entry.timer);
        this.fadingOutAudios.delete(entry);
        audio.pause();
        audio.src = '';
      }
    }, MUSIC_FADE_STEP_MS);
    this.fadingOutAudios.add(entry);
  }

  private startFadeIn(audio: HTMLAudioElement, durationMs = MUSIC_FADE_IN_MS): void {
    this.clearFadeInTimer();
    this.fadeInProgress = 0;
    audio.volume = 0;
    const startTime = performance.now();
    this.fadeInTimer = window.setInterval(() => {
      if (this.lullabyAudio !== audio) {
        this.clearFadeInTimer();
        return;
      }
      const p = Math.min(1, (performance.now() - startTime) / durationMs);
      this.fadeInProgress = p;
      audio.volume = targetMusicVolume(this.speaking) * p;
      if (p >= 1) {
        this.clearFadeInTimer();
      }
    }, MUSIC_FADE_STEP_MS);
  }

  /**
   * Quickly fades out and stops background music (e.g. when a learning lesson completes
   * so the spoken reveal & counting audio is completely clear) until the next drawing starts.
   */
  fadeOutAndSuspendMusic(durationMs = MUSIC_QUICK_FADE_OUT_MS): void {
    this._musicSuspended = true;
    this.clearFadeInTimer();
    const outgoing = this.lullabyAudio;
    this.lullabyAudio = null;
    if (outgoing) {
      this.fadeOutAndStop(outgoing, durationMs);
    }
  }

  /**
   * Picks a different random lullaby track, clears any learning-reveal suspension,
   * and smoothly fades in (crossfading out any previous track) when starting a new drawing.
   */
  switchToRandomMusicTrack(): void {
    this._musicSuspended = false;
    const nextIdx = pickRandomMusicTrackIndex(MUSIC_TRACK_URLS.length, this.currentTrackIndex);
    this.currentTrackIndex = nextIdx;
    const nextUrl = MUSIC_TRACK_URLS[nextIdx];

    const outgoing = this.lullabyAudio;
    this.lullabyAudio = null;
    this.clearFadeInTimer();

    if (outgoing) {
      this.fadeOutAndStop(outgoing, MUSIC_FADE_OUT_MS);
    }

    if (shouldPlayMusic(this._playing, this._musicEnabled, this._musicSuspended)) {
      const nextAudio = new Audio(nextUrl);
      nextAudio.loop = true;
      nextAudio.volume = 0;
      this.lullabyAudio = nextAudio;
      this.startFadeIn(nextAudio, MUSIC_FADE_IN_MS);
      nextAudio.play().catch(() => {});
    }
  }

  syncMusic(): void {
    const shouldPlay = shouldPlayMusic(this._playing, this._musicEnabled, this._musicSuspended);
    if (shouldPlay) {
      if (this.currentTrackIndex < 0) {
        this.currentTrackIndex = pickRandomMusicTrackIndex(MUSIC_TRACK_URLS.length, -1);
      }
      if (!this.lullabyAudio) {
        const audio = new Audio(MUSIC_TRACK_URLS[this.currentTrackIndex]);
        audio.loop = true;
        audio.volume = 0;
        this.lullabyAudio = audio;
        this.startFadeIn(audio, 480);
      } else {
        this.lullabyAudio.volume = targetMusicVolume(this.speaking) * this.fadeInProgress;
      }
      if (this.lullabyAudio.paused) {
        this.lullabyAudio.play().catch(() => {});
      }
    } else if (this.lullabyAudio) {
      this.clearFadeInTimer();
      const outgoing = this.lullabyAudio;
      this.lullabyAudio = null;
      this.fadeOutAndStop(outgoing, 320);
    }
  }

  dispose(): void {
    this.stopEffects();
    this.stopNarration();
    this.clearFadeInTimer();
    for (const entry of this.fadingOutAudios) {
      window.clearInterval(entry.timer);
      entry.audio.pause();
      entry.audio.src = '';
    }
    this.fadingOutAudios.clear();
    if (this.lullabyAudio) {
      this.lullabyAudio.pause();
      this.lullabyAudio.src = '';
      this.lullabyAudio = null;
    }
    if (this.ctx) {
      void this.ctx.close().catch(() => {});
      this.ctx = null;
    }
  }
}
