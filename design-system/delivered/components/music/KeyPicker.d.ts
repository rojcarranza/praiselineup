/** 12-key grid with the original key marked, semitone steps and Back to original. */
export interface KeyPickerProps {
  /** Current key, one of C D♭ D E♭ E F F♯ G A♭ A B♭ B. */
  value: string;
  /** The song's written key. */
  original: string;
  onChange?: (key: string) => void;
}
export function KeyPicker(props: KeyPickerProps): JSX.Element;
