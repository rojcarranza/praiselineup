/** iOS segmented control for 2–4 mutually exclusive choices. */
export interface SegmentedOption { value: string; label: string; }
export interface SegmentedControlProps {
  options: Array<string | SegmentedOption>;
  value: string;
  onChange?: (value: string) => void;
  size?: 'sm' | 'md';
  /** Stretch segments to fill width. Default true. */
  full?: boolean;
}
export function SegmentedControl(props: SegmentedControlProps): JSX.Element;
