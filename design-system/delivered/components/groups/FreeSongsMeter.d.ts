import * as React from 'react';
/** "8 of 30 free songs" bar for Practice (25), Library and Add song. Turns gold at 30 of 30; `plus` shows the Plus capsule instead. */
export interface FreeSongsMeterProps {
  used?: number;
  total?: number;
  plus?: boolean;
  onPlus?: () => void;
}
export function FreeSongsMeter(props: FreeSongsMeterProps): JSX.Element;
