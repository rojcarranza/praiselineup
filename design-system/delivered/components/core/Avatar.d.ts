import * as React from 'react';
/** Initials avatar for team members; tint is derived from the name. */
export interface AvatarProps {
  name: string;
  /** Diameter px. Default 32. */
  size?: number;
  /** Shows a green check (song marked ready). */
  ready?: boolean;
  /** White ring, for overlapping stacks. */
  ring?: boolean;
  style?: React.CSSProperties;
}
export function Avatar(props: AvatarProps): JSX.Element;
