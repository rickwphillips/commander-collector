'use client';

import { useRef } from 'react';
import { IconButton } from '@mui/material';
import type { SxProps, Theme } from '@mui/material/styles';
import WbSunnyIcon from '@mui/icons-material/WbSunny';
import NightlightRoundIcon from '@mui/icons-material/NightlightRound';
import WbTwilightIcon from '@mui/icons-material/WbTwilight';
import type { DayNight } from '@/lib/types';

/** How long a press must be held to clear day/night. */
export const HOLD_MS = 500;

const LOOK: Record<DayNight | 'neither', { Icon: typeof WbSunnyIcon; color: string; label: string }> = {
  day: { Icon: WbSunnyIcon, color: '#FFC83D', label: 'It is day' },
  night: { Icon: NightlightRoundIcon, color: '#B9C8FF', label: 'It is night' },
  neither: { Icon: WbTwilightIcon, color: 'text.secondary', label: 'Neither day nor night' },
};

/**
 * The centre zone's day/night control. Click: neither becomes day, then day
 * and night trade places. Hold: back to neither.
 */
export function DayNightButton({ phase, onSet, sx }: {
  phase: DayNight | null;
  onSet: (value: DayNight | null) => void;
  sx?: SxProps<Theme>;
}) {
  const hold = useRef<ReturnType<typeof setTimeout> | null>(null);
  const held = useRef(false);
  const { Icon, color, label } = LOOK[phase ?? 'neither'];

  const cancel = () => {
    if (hold.current) clearTimeout(hold.current);
    hold.current = null;
  };
  const press = () => {
    held.current = false;
    cancel();
    hold.current = setTimeout(() => {
      held.current = true;
      onSet(null);
    }, HOLD_MS);
  };
  const click = () => {
    cancel();
    // A completed hold already cleared it; swallow the click that follows.
    if (held.current) { held.current = false; return; }
    onSet(phase === 'day' ? 'night' : 'day');
  };

  return (
    <IconButton
      aria-label={`${label}. Click to change, hold to clear.`}
      title={`${label} (click to change, hold to clear)`}
      onPointerDown={press}
      onPointerLeave={cancel}
      onPointerCancel={cancel}
      onClick={click}
      sx={[{ color }, ...(Array.isArray(sx) ? sx : [sx])]}
    >
      <Icon sx={{ fontSize: 22 }} />
    </IconButton>
  );
}
