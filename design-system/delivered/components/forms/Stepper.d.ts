/** Minus / value / plus control for tempo, capo, semitones, text size. */
export interface StepperProps {
  value: number | string;
  /** Small unit after the value, e.g. "BPM". */
  unit?: string;
  /** Caption below the value. */
  caption?: string;
  onDecrement?: () => void;
  onIncrement?: () => void;
  min?: number;
  max?: number;
  /** Button diameter. Default 36. */
  size?: number;
}
export function Stepper(props: StepperProps): JSX.Element;
