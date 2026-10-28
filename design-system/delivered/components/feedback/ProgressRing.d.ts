import * as React from 'react';
/** Ring showing how many songs (or members) are ready. */
export interface ProgressRingProps {
  value: number;
  total: number;
  /** Diameter px. Default 44. */
  size?: number;
  stroke?: number;
  label?: string;
  /** Center content; defaults to "value/total". */
  children?: React.ReactNode;
}
export function ProgressRing(props: ProgressRingProps): JSX.Element;
