/** Personal "I'm ready" toggle for a lineup song. A check, not a score. */
export interface ReadyCheckProps {
  ready?: boolean;
  onToggle?: (next: boolean) => void;
  /** Show "Mark ready" / "Ready" text. Default true. */
  label?: boolean;
  size?: 'md' | 'lg';
}
export function ReadyCheck(props: ReadyCheckProps): JSX.Element;
