'use client';

import { Box, Typography } from '@mui/material';
import { ASSET_BASE } from '@/lib/api';
import { MAX_SPEED } from '@/lib/types';

/**
 * Shared counter icons (poison / energy / XP / tax), lifted from PlayerCard so
 * the standard panel and the 2HG TeamPanel render the SAME glyphs instead of
 * each hand-rolling its own (the 2HG panel used bare ⚡ / ✦ chars before).
 */

// Local copies only — no external image links. Files live in public/symbols/.
export const XP_ICON_SRC = `${ASSET_BASE}/symbols/xp.png`;
// Phyrexian vector (also used by PoisonOverlay); masked so we can tint it green.
export const PHYREXIAN_SRC = `${ASSET_BASE}/symbols/phyrexian.svg`;
// The experience-counter symbol is the Commander emblem. Transparent SVG,
// masked + gold-tinted, so there is no baked-in white background.
export const COMMANDER_SRC = `${ASSET_BASE}/symbols/commander.svg`;
// The energy-counter symbol {E}, masked + cyan-tinted.
export const ENERGY_SRC = `${ASSET_BASE}/symbols/energy.svg`;

// The speedometer dial: open at the bottom, lit one segment per point of speed.
const SPEED_DIAL_START = 150;
const SPEED_DIAL_SWEEP = 240;
const SPEED_DIAL_COLORS = ['#4CD964', '#FFD60A', '#FF9500', '#FF3B30'];

export type CounterKind = 'poison' | 'energy' | 'xp' | 'tax' | 'speed';

export function CounterGlyph({
  kind,
  size,
  poison = 0,
  poisonDanger = 10,
  taxValue = 0,
  speed = 0,
}: {
  kind: CounterKind;
  /** Icon box size (px or css length), e.g. sizes.fsSourceName. */
  size: number | string;
  /** Current poison, for the skull color ramp (poison kind only). */
  poison?: number;
  /** Poison at/above which the skull turns red (poison kind only). */
  poisonDanger?: number;
  /** Current tax, shown in the medallion as +{taxValue*2} (tax kind only). */
  taxValue?: number;
  /** Current speed, shown as the number in the disc (speed kind only). */
  speed?: number;
}) {
  switch (kind) {
    case 'poison': {
      // Green Phyrexian symbol (ramps to red at lethal poison), tinted via a CSS
      // mask. Rendered larger (1.4x) than the other glyphs per design.
      const big = typeof size === 'number' ? size * 1.4 : `calc(${size} * 1.4)`;
      return (
        <Box sx={{
          width: big, height: big, display: 'inline-block', flexShrink: 0,
          bgcolor: poison >= poisonDanger ? '#e53935' : '#66BB6A',
          maskImage: `url(${PHYREXIAN_SRC})`, WebkitMaskImage: `url(${PHYREXIAN_SRC})`,
          maskSize: 'contain', WebkitMaskSize: 'contain',
          maskRepeat: 'no-repeat', WebkitMaskRepeat: 'no-repeat',
          maskPosition: 'center', WebkitMaskPosition: 'center',
        }} />
      );
    }
    case 'energy':
      // Energy {E} symbol, masked + cyan-tinted.
      return (
        <Box sx={{
          width: size, height: size, display: 'inline-block', flexShrink: 0,
          bgcolor: '#4FC8FF',
          maskImage: `url(${ENERGY_SRC})`, WebkitMaskImage: `url(${ENERGY_SRC})`,
          maskSize: 'contain', WebkitMaskSize: 'contain',
          maskRepeat: 'no-repeat', WebkitMaskRepeat: 'no-repeat',
          maskPosition: 'center', WebkitMaskPosition: 'center',
        }} />
      );
    case 'xp':
      // Commander emblem (the experience-counter symbol), masked + gold-tinted.
      return (
        <Box sx={{
          width: size, height: size, display: 'inline-block', flexShrink: 0,
          bgcolor: '#DAA520',
          maskImage: `url(${COMMANDER_SRC})`, WebkitMaskImage: `url(${COMMANDER_SRC})`,
          maskSize: 'contain', WebkitMaskSize: 'contain',
          maskRepeat: 'no-repeat', WebkitMaskRepeat: 'no-repeat',
          maskPosition: 'center', WebkitMaskPosition: 'center',
        }} />
      );
    case 'tax': {
      // Larger containing circle (1.6x) with proportional inner text.
      const big = typeof size === 'number' ? size * 1.6 : `calc(${size} * 1.6)`;
      const inner = typeof size === 'number' ? size * 0.72 : `calc(${size} * 0.72)`;
      return (
        <Box sx={{ width: big, height: big, flexShrink: 0, borderRadius: '50%', background: 'radial-gradient(circle at 38% 35%, #d0d0d0, #7a7a7a)', border: '1px solid #3a3a3a', boxShadow: '0 1px 2px rgba(0,0,0,0.5), inset 0 1px 0 rgba(255,255,255,0.25)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <Typography sx={{ fontSize: inner, fontWeight: 800, color: '#111', lineHeight: 1, userSelect: 'none' }}>+{taxValue * 2}</Typography>
        </Box>
      );
    }
    case 'speed': {
      // Speed has no card symbol of its own, so it is an analog speedometer:
      // four segments of dial that light green, yellow, orange and red as
      // speed climbs, and a needle that swings from the lower left (no speed)
      // to the lower right (max speed, where the dial glows gold).
      const big = typeof size === 'number' ? size * 1.4 : `calc(${size} * 1.4)`;
      const clamped = Math.min(Math.max(speed, 0), MAX_SPEED);
      const isMax = clamped >= MAX_SPEED;
      const point = (deg: number, r: number) => `${(12 + r * Math.cos((deg * Math.PI) / 180)).toFixed(2)} ${(13 + r * Math.sin((deg * Math.PI) / 180)).toFixed(2)}`;
      const at = (step: number) => SPEED_DIAL_START + (step / MAX_SPEED) * SPEED_DIAL_SWEEP;
      const needle = isMax ? '#FFD700' : 'currentColor';
      return (
        <Box component="svg" viewBox="0 0 24 24" data-speed={clamped} sx={{ width: big, height: big, flexShrink: 0, overflow: 'visible', filter: isMax ? 'drop-shadow(0 0 3px rgba(255,215,0,0.8))' : 'none' }}>
          {SPEED_DIAL_COLORS.map((color, i) => (
            <path key={color} d={`M ${point(at(i + 0.08), 9.5)} A 9.5 9.5 0 0 1 ${point(at(i + 0.92), 9.5)}`} fill="none" strokeWidth={3} stroke={i < clamped ? color : 'currentColor'} strokeOpacity={i < clamped ? 1 : 0.3} />
          ))}
          <line data-testid="speed-needle" x1={12} y1={13} x2={19} y2={13} stroke={needle} strokeWidth={1.8} strokeLinecap="round" style={{ transform: `rotate(${at(clamped)}deg)`, transformOrigin: '12px 13px', transition: 'transform 0.45s cubic-bezier(0.34, 1.56, 0.64, 1)' }} />
          <circle cx={12} cy={13} r={2.1} fill={needle} />
        </Box>
      );
    }
  }
}
