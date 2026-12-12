import React, { useEffect, useRef, useState } from 'react';

export interface ConfettiBurstEvent {
  id: number;
  big: boolean;
}

interface ConfettiOverlayProps {
  burst: ConfettiBurstEvent | null;
}

const FESTIVE_COLORS = [
  '#ff5d8f',
  '#ffbe0b',
  '#38b000',
  '#00bbf9',
  '#9b5de5',
  '#ff8500',
  '#f15bb5',
  '#00f5d4',
];

type ParticleShape = 'rect' | 'circle' | 'star' | 'ribbon' | 'triangle';

interface ConfettiParticle {
  x: number;
  y: number;
  vx: number;
  vy: number;
  gravity: number;
  drag: number;
  size: number;
  color: string;
  shape: ParticleShape;
  rotation: number;
  vRot: number;
  flutterPhase: number;
  flutterSpeed: number;
  flutterAmp: number;
  delayMs: number;
  lifeMs: number;
}

function drawFiveStar(ctx: CanvasRenderingContext2D, r: number): void {
  const inner = r * 0.46;
  ctx.beginPath();
  for (let i = 0; i < 10; i++) {
    const radius = i % 2 === 0 ? r : inner;
    const angle = (i * Math.PI) / 5 - Math.PI / 2;
    const px = Math.cos(angle) * radius;
    const py = Math.sin(angle) * radius;
    if (i === 0) ctx.moveTo(px, py);
    else ctx.lineTo(px, py);
  }
  ctx.closePath();
  ctx.fill();
}

function createBirthdayParticles(width: number, height: number, finale: boolean): ConfettiParticle[] {
  const shapes: ParticleShape[] = ['rect', 'ribbon', 'star', 'circle', 'triangle'];
  const particles: ConfettiParticle[] = [];

  // Deterministic pseudo-random helper so bursts look full & evenly distributed
  let seed = finale ? 1337 : 421;
  const rand = () => {
    seed = (seed * 16807) % 2147483647;
    return (seed - 1) / 2147483646;
  };

  // 1. Multi-point birthday popper explosions across the whole screen
  const popCenters = finale
    ? [
        { x: width * 0.22, y: height * 0.34, delay: 0, count: 32 },
        { x: width * 0.78, y: height * 0.32, delay: 90, count: 32 },
        { x: width * 0.5, y: height * 0.28, delay: 180, count: 38 },
        { x: width * 0.16, y: height * 0.62, delay: 260, count: 22 },
        { x: width * 0.84, y: height * 0.62, delay: 320, count: 22 },
      ]
    : [
        { x: width * 0.32, y: height * 0.38, delay: 0, count: 16 },
        { x: width * 0.68, y: height * 0.38, delay: 60, count: 16 },
      ];

  for (const pop of popCenters) {
    for (let i = 0; i < pop.count; i++) {
      const angle = (Math.PI * 2 * i) / pop.count + (rand() - 0.5) * 0.32;
      const speed = (finale ? 280 : 180) + rand() * (finale ? 440 : 220);
      particles.push({
        x: pop.x + (rand() - 0.5) * 14,
        y: pop.y + (rand() - 0.5) * 14,
        vx: Math.cos(angle) * speed,
        vy: Math.sin(angle) * speed - (finale ? 170 : 100),
        gravity: 460 + rand() * 200,
        drag: 0.965 + rand() * 0.015,
        size: (finale ? 6 : 5) + rand() * (finale ? 7 : 4.5),
        color: FESTIVE_COLORS[Math.floor(rand() * FESTIVE_COLORS.length)],
        shape: shapes[Math.floor(rand() * shapes.length)],
        rotation: rand() * Math.PI * 2,
        vRot: (rand() - 0.5) * 11,
        flutterPhase: rand() * Math.PI * 2,
        flutterSpeed: 5 + rand() * 5,
        flutterAmp: 24 + rand() * 32,
        delayMs: pop.delay + rand() * 60,
        lifeMs: finale ? 2600 + rand() * 700 : 1050 + rand() * 250,
      });
    }
  }

  // 2. Whole-screen birthday confetti shower raining across full viewport width
  const showerCount = finale ? 95 : 22;
  for (let i = 0; i < showerCount; i++) {
    const x = (i / showerCount + (rand() - 0.5) * (1 / showerCount)) * width;
    particles.push({
      x: Math.max(8, Math.min(width - 8, x)),
      y: -14 - rand() * height * 0.25,
      vx: (rand() - 0.5) * 75,
      vy: 140 + rand() * 240,
      gravity: 190 + rand() * 140,
      drag: 0.992,
      size: 6 + rand() * 7,
      color: FESTIVE_COLORS[Math.floor(rand() * FESTIVE_COLORS.length)],
      shape: shapes[Math.floor(rand() * shapes.length)],
      rotation: rand() * Math.PI * 2,
      vRot: (rand() - 0.5) * 8,
      flutterPhase: rand() * Math.PI * 2,
      flutterSpeed: 4 + rand() * 5,
      flutterAmp: 38 + rand() * 44,
      delayMs: rand() * (finale ? 650 : 180),
      lifeMs: finale ? 2600 + rand() * 800 : 1000 + rand() * 300,
    });
  }

  return particles;
}

/**
 * Full-screen celebratory birthday pop & confetti shower.
 * Only mounts the overlay canvas while a burst is actively animating.
 */
export const ConfettiOverlay: React.FC<ConfettiOverlayProps> = ({ burst }) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const [activeId, setActiveId] = useState<number | null>(null);

  useEffect(() => {
    if (!burst) return;
    setActiveId(burst.id);
  }, [burst]);

  useEffect(() => {
    if (!burst || activeId !== burst.id) return;
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const width = canvas.clientWidth || window.innerWidth;
    const height = canvas.clientHeight || window.innerHeight;
    const particles = createBirthdayParticles(width, height, burst.big);
    const totalDuration = burst.big ? 3300 : 1300;

    const start = performance.now();
    let lastTime = start;
    let rafId = 0;

    const draw = () => {
      const now = performance.now();
      const elapsed = now - start;
      const dt = Math.min(0.05, Math.max(0.001, (now - lastTime) / 1000));
      lastTime = now;

      if (elapsed >= totalDuration) {
        setActiveId((cur) => (cur === burst.id ? null : cur));
        return;
      }

      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const curW = canvas.clientWidth || width;
      const curH = canvas.clientHeight || height;
      const tw = Math.round(curW * dpr);
      const th = Math.round(curH * dpr);
      if (canvas.width !== tw || canvas.height !== th) {
        canvas.width = tw;
        canvas.height = th;
      }

      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, curW, curH);

      for (const p of particles) {
        const localMs = elapsed - p.delayMs;
        if (localMs < 0 || localMs > p.lifeMs) continue;

        const progress = localMs / p.lifeMs;
        // Apply physics step
        const dragFactor = Math.pow(p.drag, dt * 60);
        p.vx *= dragFactor;
        p.vy = p.vy * dragFactor + p.gravity * dt;
        p.x += (p.vx + Math.sin(p.flutterPhase + (localMs / 1000) * p.flutterSpeed) * p.flutterAmp) * dt;
        p.y += p.vy * dt;
        p.rotation += p.vRot * dt;

        // Crisp pop-in and smooth fade-out at tail
        const fadeIn = Math.min(1, localMs / 70);
        const fadeOut = progress > 0.72 ? Math.max(0, 1 - (progress - 0.72) / 0.28) : 1;
        const alpha = fadeIn * fadeOut;
        if (alpha <= 0.01) continue;

        const tiltScale = 0.45 + 0.55 * Math.abs(Math.cos(p.flutterPhase + (localMs / 1000) * p.flutterSpeed * 1.3));

        ctx.save();
        ctx.globalAlpha = alpha;
        ctx.fillStyle = p.color;
        ctx.translate(p.x, p.y);
        ctx.rotate(p.rotation);
        ctx.scale(1, tiltScale);

        if (p.shape === 'star') {
          drawFiveStar(ctx, p.size * 0.78);
        } else if (p.shape === 'circle') {
          ctx.beginPath();
          ctx.arc(0, 0, p.size * 0.48, 0, Math.PI * 2);
          ctx.fill();
        } else if (p.shape === 'triangle') {
          const s = p.size * 0.65;
          ctx.beginPath();
          ctx.moveTo(0, -s);
          ctx.lineTo(s * 0.9, s * 0.75);
          ctx.lineTo(-s * 0.9, s * 0.75);
          ctx.closePath();
          ctx.fill();
        } else if (p.shape === 'ribbon') {
          ctx.fillRect(-p.size * 0.25, -p.size * 0.9, p.size * 0.5, p.size * 1.8);
        } else {
          ctx.fillRect(-p.size * 0.55, -p.size * 0.35, p.size * 1.1, p.size * 0.7);
        }

        ctx.restore();
      }

      rafId = window.requestAnimationFrame(draw);
    };

    rafId = window.requestAnimationFrame(draw);
    return () => {
      window.cancelAnimationFrame(rafId);
    };
  }, [burst, activeId]);

  if (!burst || activeId !== burst.id) return null;

  return (
    <canvas
      ref={canvasRef}
      data-testid="confetti-overlay"
      aria-hidden="true"
      className="pointer-events-none absolute inset-0 w-full h-full z-40"
    />
  );
};
