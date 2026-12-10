import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { act, fireEvent, render, renderHook, screen } from '@testing-library/react';
import { DayNightButton, HOLD_MS } from '@/game-manager/components/DayNightButton';
import { DayNightSky, TRANSIT_MS } from '@/game-manager/components/DayNightSky';
import { StoryParchments, scriptPath } from '@/game-manager/components/EnduringStory';

vi.mock('@commander/shared/lib/cardImageCache', () => ({
  getArtCropByName: (name: string) => Promise.resolve(`data:art/${name}`),
  getCardImageByName: () => Promise.resolve(undefined),
}));
import { CounterGlyph } from '@/game-manager/components/CounterGlyph';
import { speedLabel, speedValueText } from '@/game-manager/components/counterEffects';
import { isControlGlassActive } from '@/game-manager/components/controlGlass';
import { useSpeedRevSound } from '@/game-manager/hooks/useSpeedRevSound';

describe('DayNightButton', () => {
  beforeEach(() => { vi.useFakeTimers(); });
  afterEach(() => { vi.useRealTimers(); });

  it('click makes it day from neither, then trades day and night', () => {
    const onSet = vi.fn();
    const { rerender } = render(<DayNightButton phase={null} onSet={onSet} />);
    fireEvent.click(screen.getByRole('button', { name: /neither day nor night/i }));
    expect(onSet).toHaveBeenLastCalledWith('day');
    rerender(<DayNightButton phase="day" onSet={onSet} />);
    fireEvent.click(screen.getByRole('button', { name: /it is day/i }));
    expect(onSet).toHaveBeenLastCalledWith('night');
    rerender(<DayNightButton phase="night" onSet={onSet} />);
    fireEvent.click(screen.getByRole('button', { name: /it is night/i }));
    expect(onSet).toHaveBeenLastCalledWith('day');
  });

  it('a hold clears it and swallows the click that follows', () => {
    const onSet = vi.fn();
    render(<DayNightButton phase="night" onSet={onSet} />);
    const button = screen.getByRole('button');
    fireEvent.pointerDown(button);
    act(() => { vi.advanceTimersByTime(HOLD_MS); });
    expect(onSet).toHaveBeenCalledTimes(1);
    expect(onSet).toHaveBeenLastCalledWith(null);
    fireEvent.click(button);
    expect(onSet).toHaveBeenCalledTimes(1);
  });

  it('a press that leaves early is not a hold', () => {
    const onSet = vi.fn();
    render(<DayNightButton phase="day" onSet={onSet} />);
    const button = screen.getByRole('button');
    fireEvent.pointerDown(button);
    fireEvent.pointerLeave(button);
    act(() => { vi.advanceTimersByTime(HOLD_MS * 2); });
    expect(onSet).not.toHaveBeenCalled();
  });
});

describe('DayNightSky', () => {
  beforeEach(() => { vi.useFakeTimers(); });
  afterEach(() => { vi.useRealTimers(); });

  it('shows no crossing until the phase changes, then one that ends', () => {
    const { rerender } = render(<DayNightSky phase={null} />);
    expect(screen.getByTestId('day-night-sky').dataset.phase).toBe('neither');
    expect(screen.queryByTestId('sky-transit')).toBeNull();
    rerender(<DayNightSky phase="night" />);
    expect(screen.getByTestId('day-night-sky').dataset.phase).toBe('night');
    expect(screen.getByTestId('sky-transit')).toBeTruthy();
    act(() => { vi.advanceTimersByTime(TRANSIT_MS); });
    expect(screen.queryByTestId('sky-transit')).toBeNull();
    rerender(<DayNightSky phase="day" />);
    expect(screen.getByTestId('sky-transit')).toBeTruthy();
    rerender(<DayNightSky phase={null} />);
    expect(screen.queryByTestId('sky-transit')).toBeNull();
  });
});

describe('StoryParchments', () => {
  it('lays one sheet per other story holder, at most three, each with a portrait', async () => {
    const { rerender } = render(<StoryParchments commanders={[]} />);
    expect(screen.queryByTestId('story-parchment')).toBeNull();
    rerender(<StoryParchments commanders={['Atraxa']} />);
    expect(screen.getAllByTestId('story-parchment')).toHaveLength(1);
    expect((await screen.findByRole('presentation', { hidden: true })).getAttribute('src')).toBe('data:art/Atraxa');
    rerender(<StoryParchments commanders={['A', 'B', 'C', 'D']} />);
    expect(screen.getAllByTestId('story-parchment')).toHaveLength(3);
  });

  it('writes the same unreadable page for the same name, and a different one for another', () => {
    expect(scriptPath('Atraxa')).toBe(scriptPath('Atraxa'));
    expect(scriptPath('Atraxa')).not.toBe(scriptPath('Kaalia'));
    expect(scriptPath('Atraxa')).toMatch(/^M44\.0 /);
  });
});

describe('isControlGlassActive', () => {
  const quiet = { cityBlessingVisible: false, hasInitiative: false, poisonProgress: 0 };
  it('backs the controls with glass from two story parchments', () => {
    expect(isControlGlassActive(quiet)).toBe(false);
    expect(isControlGlassActive({ ...quiet, storyParchments: 1 })).toBe(false);
    expect(isControlGlassActive({ ...quiet, storyParchments: 2 })).toBe(true);
  });
});

describe('CounterGlyph speedometer', () => {
  const lit = (c: HTMLElement) => c.querySelectorAll('path[stroke-opacity="1"]').length;
  const needle = () => screen.getByTestId('speed-needle').style.transform;

  it('lights a segment and swings the needle for each point of speed', () => {
    const { container, rerender } = render(<CounterGlyph kind="speed" size={16} />);
    expect(lit(container)).toBe(0);
    expect(needle()).toBe('rotate(150deg)');
    rerender(<CounterGlyph kind="speed" size={16} speed={3} />);
    expect(lit(container)).toBe(3);
    expect(needle()).toBe('rotate(330deg)');
    rerender(<CounterGlyph kind="speed" size="1rem" speed={9} />);
    expect(lit(container)).toBe(4);
    expect(needle()).toBe('rotate(390deg)');
  });

  it('names the counter in the game\'s words at each end', () => {
    expect(speedLabel(0)).toBe('Start Your Engines!');
    expect(speedLabel(2)).toBe('Speed');
    expect(speedLabel(4)).toBe('Max Speed!');
    expect(speedValueText(3)).toBeUndefined();
    expect(speedValueText(4)).toBe('MAX');
  });
});

describe('useSpeedRevSound', () => {
  const play = vi.fn(() => Promise.resolve());
  const created: string[] = [];
  beforeEach(() => {
    play.mockClear();
    created.length = 0;
    vi.stubGlobal('Audio', class { volume = 1; play = play; constructor(src: string) { created.push(src); } });
  });
  afterEach(() => { vi.unstubAllGlobals(); });

  it('revs for the fastest player who sped up, and only on an increase', () => {
    const { rerender } = renderHook(({ speeds, on }) => useSpeedRevSound(speeds, on), { initialProps: { speeds: [0, 0, 0, 0], on: true } });
    expect(play).not.toHaveBeenCalled();
    rerender({ speeds: [1, 0, 3, 0], on: true });
    expect(created.at(-1)).toMatch(/audio\/rev-3\.mp3$/);
    rerender({ speeds: [1, 0, 9, 0], on: true });
    expect(created.at(-1)).toMatch(/audio\/rev-4\.mp3$/);
    rerender({ speeds: [0, 0, 9, 0], on: true });
    expect(play).toHaveBeenCalledTimes(2);
  });

  it('stays silent with sound off or when the table changes size', () => {
    const { rerender } = renderHook(({ speeds, on }) => useSpeedRevSound(speeds, on), { initialProps: { speeds: [0, 0], on: false } });
    rerender({ speeds: [2, 0], on: false });
    rerender({ speeds: [2, 0, 4], on: true });
    expect(play).not.toHaveBeenCalled();
  });
});
