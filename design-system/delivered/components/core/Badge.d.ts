import * as React from 'react';
/** Small status capsule: Starter, Offline, Not the team key, Draft, Capo 2. */
export interface BadgeProps {
  tone?: 'neutral' | 'accent' | 'solid' | 'starter' | 'warning' | 'danger';
  /** Optional Lucide icon (12px). */
  icon?: string;
  children?: React.ReactNode;
  style?: React.CSSProperties;
}
export function Badge(props: BadgeProps): JSX.Element;
