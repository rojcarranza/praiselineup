import * as React from 'react';
/** "Set 1 · 5 songs" above a set's songs (7, 26), or with `stage` the stage mode marker "Set 1 · Song 1 of 5" (9). Without `set` it reads "Setlist · 5 songs". */
export interface SetHeaderProps {
  set?: number | null;
  count?: number;
  /** "about 45 min" */
  duration?: string;
  stage?: boolean;
  song?: number;
  of?: number;
  style?: React.CSSProperties;
}
export function SetHeader(props: SetHeaderProps): JSX.Element;
