'use client';

import { useEffect, useRef, useState } from 'react';
import WbSunnyIcon from '@mui/icons-material/WbSunny';
import NightlightRoundIcon from '@mui/icons-material/NightlightRound';
import type { DayNight } from '@/lib/types';
import styles from './DayNightSky.module.scss';

/** How long the sun or moon takes to cross the board (matches the CSS). */
export const TRANSIT_MS = 3200;

// Fixed stars, so they do not jump between renders: a small deterministic
// generator scatters them over the board.
const STARS = (() => {
  let seed = 0x5eedcafe;
  const next = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 0x100000000;
  };
  return Array.from({ length: 90 }, () => ({
    left: `${(next() * 100).toFixed(2)}%`,
    top: `${(next() * 100).toFixed(2)}%`,
    size: 1 + next() * 2.2,
    delay: `${(next() * 3).toFixed(2)}s`,
  }));
})();

/**
 * The board's sky: a warm light by day, a dim blue with twinkling stars by
 * night, nothing while it is neither. Each change sends the sun or moon across
 * the board once.
 */
export function DayNightSky({ phase }: { phase: DayNight | null }) {
  const [transit, setTransit] = useState<DayNight | null>(null);
  const previous = useRef(phase);

  useEffect(() => {
    if (previous.current === phase) return;
    previous.current = phase;
    setTransit(phase);
    if (!phase) return;
    const id = setTimeout(() => setTransit(null), TRANSIT_MS);
    return () => clearTimeout(id);
  }, [phase]);

  return (
    <div className={styles.sky} aria-hidden="true" data-testid="day-night-sky" data-phase={phase ?? 'neither'}>
      <div className={`${styles.tint} ${styles.day} ${phase === 'day' ? styles.on : ''}`} />
      <div className={`${styles.tint} ${styles.night} ${phase === 'night' ? styles.on : ''}`}>
        {STARS.map((s, i) => (
          <span key={i} className={styles.star} style={{ left: s.left, top: s.top, width: s.size, height: s.size, animationDelay: s.delay }} />
        ))}
      </div>
      {transit === 'day' && <WbSunnyIcon key="sun" data-testid="sky-transit" className={`${styles.transit} ${styles.sun}`} fontSize="inherit" />}
      {transit === 'night' && <NightlightRoundIcon key="moon" data-testid="sky-transit" className={`${styles.transit} ${styles.moon}`} fontSize="inherit" />}
    </div>
  );
}
