/** Visual click: one light per beat, beat 1 is a wider gold capsule. */
export interface BeatLightsProps {
  /** Beats per bar (3 for 3/4). */
  beats?: number;
  /** Lit beat, 0-based; -1 = stopped. */
  current?: number;
  /** Dot size px. Default 10. */
  size?: number;
}
export function BeatLights(props: BeatLightsProps): JSX.Element;
