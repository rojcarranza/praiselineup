/** Labelled text input; multiline + mono for the ChordPro editor. */
export interface TextFieldProps {
  label?: string;
  value?: string;
  placeholder?: string;
  onChange?: (value: string) => void;
  helper?: string;
  error?: string;
  /** Monospace text (ChordPro, codes). */
  mono?: boolean;
  multiline?: boolean;
  rows?: number;
  style?: React.CSSProperties;
}
export function TextField(props: TextFieldProps): JSX.Element;
