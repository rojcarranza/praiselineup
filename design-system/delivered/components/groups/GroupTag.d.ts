import * as React from 'react';
/** Outlined capsule naming whose a song or date is: Church (green), Band (gold), Mine / Starter (neutral). */
export interface GroupTagProps {
  kind?: 'church' | 'band' | 'mine' | 'starter';
  /** Defaults to the kind's word; pass a group name ("The Wanderers") to override */
  children?: React.ReactNode;
  style?: React.CSSProperties;
}
export function GroupTag(props: GroupTagProps): JSX.Element;
