import * as React from 'react';
/** Horizontal, scrolling pick-one chips: Library filter (All, Mine, each group, Starter) and the Add to chooser in Add song. */
export interface GroupChipsProps {
  options: Array<string | { value: string; label: React.ReactNode }>;
  value?: string;
  onChange?: (value: string) => void;
  /** Accessible name, e.g. "Add to" */
  label?: string;
}
export function GroupChips(props: GroupChipsProps): JSX.Element;
