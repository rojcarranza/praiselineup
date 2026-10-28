import * as React from 'react';
/** Rounded 20px surface for grouping content on grouped backgrounds. */
export interface CardProps {
  variant?: 'elevated' | 'tint' | 'outline';
  /** Inner padding in px. Default 16. */
  padding?: number | string;
  /** Makes the whole card pressable. */
  onClick?: () => void;
  children?: React.ReactNode;
  style?: React.CSSProperties;
}
export function Card(props: CardProps): JSX.Element;
