import * as React from 'react';
/** Drummer's tempo panel: wide beat cells (beat 1 gold), big BPM, tempo name, time/subdivision/count-in chips, start/stop, tap, prev/next song. */
export interface TempoPanelProps {
  /** Song title shown at the top. */
  title?: string;
  /** Groove/feel line, e.g. "Straight 8ths · brushes verse 1". */
  feel?: string;
  bpm?: number;
  /** Team tempo; a different bpm shows gold "Team tempo" chip and reset/save buttons. */
  teamBpm?: number;
  /** Time signature, e.g. "6/8". */
  time?: string;
  /** e.g. "8ths", "16ths", "Triplets". */
  subdivision?: string;
  /** Count-in bars (1 or 2). */
  countIn?: number;
  playing?: boolean;
  /** Current beat, 0-based. */
  beat?: number;
  /** 'md' for practice; 'lg' for stage mode / iPad. */
  size?: 'md' | 'lg';
  /** Hide tempo editing (stage mode safety). */
  locked?: boolean;
  onToggle?: () => void;
  onTempo?: (bpm: number) => void;
  onTap?: () => void;
  /** Pass null to show a disabled button, undefined to hide. */
  onPrev?: (() => void) | null;
  onNext?: (() => void) | null;
  /** "Come Thou Fount · 90 · 3/4". */
  nextLabel?: string;
  /** Leader only: save the personal tempo as the team tempo. */
  onSaveTeam?: () => void;
  /** Node rendered at top right (e.g. icon buttons). */
  accessory?: React.ReactNode;
  style?: React.CSSProperties;
}
export function TempoPanel(props: TempoPanelProps): JSX.Element;
export function tempoName(bpm: number): string;
