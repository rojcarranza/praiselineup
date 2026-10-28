/** Guitar chord diagram: 6 strings low→high, open/muted markers, finger numbers, barre. */
export interface ChordDiagramProps {
  /** Chord name shown above, e.g. "C". */
  name: string;
  /** Fret per string, low E → high E; 'x' = muted, 0 = open. */
  frets: Array<number | 'x'>;
  /** Finger number per string (0 = none). */
  fingers?: number[];
  /** First fret shown. Default 1 (draws the nut). */
  baseFret?: number;
  barre?: { fret: number; from: number; to: number };
  /** Width px. Default 120. */
  width?: number;
  showName?: boolean;
}
export function ChordDiagram(props: ChordDiagramProps): JSX.Element;
