/**
 * Floating metronome bar shown over a chart while the click plays.
 */
export interface MetronomeBarProps {
  bpm?: number;
  /** Team tempo; when different from bpm the bar says "Practising at 60, team tempo 72". */
  teamBpm?: number;
  /** Time signature, e.g. "3/4". */
  time?: string;
  playing?: boolean;
  /** Current beat, 0-based. */
  beat?: number;
  countIn?: boolean;
  onToggle?: () => void;
  onTempo?: (bpm: number) => void;
  onTap?: () => void;
  autoScroll?: boolean;
  onAutoScroll?: () => void;
}
export function MetronomeBar(props: MetronomeBarProps): JSX.Element;
