'use client';

import { useEffect, useRef } from 'react';
import { ASSET_BASE } from '@/lib/api';
import { MAX_SPEED } from '@/lib/types';

/**
 * An engine rev when a player's speed goes up: pitched higher at each step,
 * and a double rev on reaching max speed. If several players speed up at once
 * the fastest is the one heard. The clips are cut from "racing car engine
 * sound loops" by domasx2 (opengameart.org/content/racing-car-engine-sound-loops),
 * released CC0.
 */
export function useSpeedRevSound(speeds: number[], soundEnabled: boolean) {
  const previous = useRef(speeds);
  const key = speeds.join(',');

  useEffect(() => {
    const before = previous.current;
    previous.current = speeds;
    if (!soundEnabled || before.length !== speeds.length) return;
    const top = Math.max(0, ...speeds.filter((s, i) => s > before[i]));
    if (top <= 0) return;
    const audio = new Audio(`${ASSET_BASE}/audio/rev-${Math.min(top, MAX_SPEED)}.mp3`);
    audio.volume = 0.3;
    audio.play().catch(() => { /* autoplay blocked */ });
    // `key` stands in for the array's contents.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, soundEnabled]);
}
