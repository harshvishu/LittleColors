import React, { useEffect, useRef } from 'react';
import { Picture } from '../data/catalog';
import { drawPictureIllustration } from '../canvas/drawArtwork';

interface VectorThumbnailProps {
  picture: Picture;
  darkMode?: boolean;
  className?: string;
}

export const VectorThumbnail: React.FC<VectorThumbnailProps> = React.memo(
  ({ picture, darkMode = false, className }) => {
    const canvasRef = useRef<HTMLCanvasElement | null>(null);

    useEffect(() => {
      const canvas = canvasRef.current;
      if (!canvas) return;
      const ctx = canvas.getContext('2d');
      if (!ctx) return;

      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const cssW = canvas.clientWidth || 96;
      const cssH = canvas.clientHeight || 84;
      canvas.width = Math.round(cssW * dpr);
      canvas.height = Math.round(cssH * dpr);

      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, cssW, cssH);

      const s = Math.min(cssW / 320, cssH / 300);
      ctx.save();
      ctx.translate((cssW - 320 * s) / 2, (cssH - 300 * s) / 2);
      ctx.scale(s, s);
      drawPictureIllustration(ctx, picture, picture.previewColors, darkMode);
      ctx.restore();
    }, [picture, darkMode]);

    return (
      <canvas
        ref={canvasRef}
        className={className}
        aria-hidden="true"
      />
    );
  },
);
VectorThumbnail.displayName = 'VectorThumbnail';
