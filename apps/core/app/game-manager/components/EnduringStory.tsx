'use client';

import type { CSSProperties } from 'react';
import { ASSET_BASE } from '@/lib/api';
import { useProxiedArtUrl } from './CommanderArt';
import styles from './EnduringStory.module.scss';

// Each sheet's turn and its nudge off centre.
const LAYS = [
  { turn: '-9deg', dx: '0%', dy: '0%' },
  { turn: '7deg', dx: '16%', dy: '8%' },
  { turn: '-17deg', dx: '-16%', dy: '7%' },
];

// The script is drawn in a 100 x 75 box; the portrait takes its top-left corner.
const SCRIPT = { width: 100, height: 75, indent: 44, indentDepth: 26, lineGap: 6.8 };

/**
 * Lines of handwriting that say nothing: jittering strokes broken into words,
 * the first lines indented to leave room for the portrait. The same name
 * always writes the same page.
 */
export function scriptPath(name: string): string {
  let seed = [...name].reduce((h, c) => (Math.imul(h, 31) + c.charCodeAt(0)) >>> 0, 7);
  const next = () => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return seed / 0x100000000;
  };
  const amp = SCRIPT.lineGap * 0.22;
  const parts: string[] = [];
  for (let y = SCRIPT.lineGap * 0.6; y < SCRIPT.height; y += SCRIPT.lineGap) {
    let x = y < SCRIPT.indentDepth ? SCRIPT.indent : 0;
    // The last line of a paragraph stops short.
    const end = SCRIPT.width * (next() < 0.2 ? 0.35 + next() * 0.4 : 1);
    while (x < end - 5) {
      const wordEnd = Math.min(end, x + SCRIPT.width * (0.05 + next() * 0.13));
      parts.push(`M${x.toFixed(1)} ${y.toFixed(1)}`);
      while (x < wordEnd) {
        x += amp * (0.5 + next() * 0.7);
        parts.push(`L${x.toFixed(1)} ${(y + (next() - 0.5) * 2 * amp).toFixed(1)}`);
      }
      x += 2.5;
    }
  }
  return parts.join(' ');
}

function StoryParchment({ commander, lay }: { commander: string; lay: (typeof LAYS)[number] }) {
  const art = useProxiedArtUrl(commander);
  return (
    <div className={styles.lay} data-testid="story-parchment" style={{ '--turn': lay.turn, '--dx': lay.dx, '--dy': lay.dy } as CSSProperties}>
      <div className={styles.sheet} style={{ backgroundImage: `url(${ASSET_BASE}/parchment.png)` }}>
        <svg className={styles.script} viewBox={`0 0 ${SCRIPT.width} ${SCRIPT.height}`} preserveAspectRatio="none">
          <path d={scriptPath(commander)} />
        </svg>
        {/* A data URI from the card proxy: nothing for next/image to optimise. */}
        {/* eslint-disable-next-line @next/next/no-img-element */}
        {art && <img className={styles.portrait} src={art} alt="" />}
      </div>
    </div>
  );
}

/**
 * Enduring Story as the rest of the table sees it, shared by PlayerCard and
 * TeamPanel: one sheet of parchment per other player who holds a story, with
 * that player's commander on it. The holder's own seat shows nothing.
 *
 * The parchment is "Old Parchment Paper" by cron
 * (opengameart.org/content/old-parchment-paper), released CC0.
 */
export function StoryParchments({ commanders }: { commanders: string[] }) {
  if (commanders.length === 0) return null;
  return (
    <div className={styles.seat} aria-hidden="true">
      {commanders.slice(0, LAYS.length).map((name, i) => (
        <StoryParchment key={name} commander={name} lay={LAYS[i]} />
      ))}
    </div>
  );
}
