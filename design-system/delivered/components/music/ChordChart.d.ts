import * as React from 'react';
/** A ChordPro line: "A[G]mazing [G7]grace", optionally with a note. */
export type ChartLine = string | { text: string; note?: string };
export interface ChartSection {
  /** "Verse 1", "Chorus". */
  label?: string;
  lines?: ChartLine[];
  /** Section-level note shown beside the label. */
  note?: string;
  /** Render as a one-line "Chorus again" reference instead of lines. */
  repeat?: string;
}
/**
 * Chords-over-lyrics chart. Chords transpose/capo on the fly, sit above their syllable in evergreen bold.
 */
export interface ChordChartProps {
  sections: ChartSection[];
  /** Semitones from the written key. */
  transpose?: number;
  /** Capo fret 0–11; chords show the shapes to play. */
  capo?: number;
  /** Spell with flats (true for F, B♭, E♭, A♭, D♭ keys). */
  flats?: boolean;
  /** Hide every chord (vocalists). */
  lyricsOnly?: boolean;
  /** Show gold notes. Default true. */
  showNotes?: boolean;
  /** Lyric font size px. Default 18; stage 26. */
  size?: number;
  /** 1 or 2 columns; sections never split. */
  columns?: number;
  onChordTap?: (chord: string) => void;
  onLineTap?: (section: number, line: number) => void;
  /** Credit lines printed at the end (writers, copyright, CCLI). */
  credits?: string[];
  style?: React.CSSProperties;
}
export function ChordChart(props: ChordChartProps): JSX.Element;
