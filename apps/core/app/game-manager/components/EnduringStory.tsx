'use client';

import StoryBookIcon from '@mui/icons-material/AutoStories';
import styles from './EnduringStory.module.scss';

// Fixed lines of script, so they do not jump between renders.
const LINES = (() => {
  let seed = 0x57041e5;
  const next = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 0x100000000;
  };
  return Array.from({ length: 14 }, () => ({
    left: `${(6 + next() * 78).toFixed(1)}%`,
    width: `${(8 + next() * 14).toFixed(1)}%`,
    duration: `${(10 + next() * 9).toFixed(1)}s`,
    delay: `${(-next() * 18).toFixed(1)}s`,
  }));
})();

/**
 * Enduring Story overlay, shared by PlayerCard and TeamPanel: parchment
 * lamplight at the seat's edges, script rising off the page, and a book that
 * opens once as the status arrives. Gated on `visible`.
 */
export function EnduringStory({ visible }: { visible: boolean }) {
  if (!visible) return null;
  return (
    <div className={styles.scene} aria-hidden="true" data-testid="enduring-story">
      {LINES.map((l, i) => (
        <span key={i} className={styles.line} style={{ left: l.left, width: l.width, animationDuration: l.duration, animationDelay: l.delay }} />
      ))}
      <StoryBookIcon className={styles.book} fontSize="inherit" />
    </div>
  );
}
