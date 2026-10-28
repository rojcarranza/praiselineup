import * as React from 'react';
/**
 * Capsule button. One filled button per screen; tinted/secondary for the rest.
 */
export interface ButtonProps {
  variant?: 'filled' | 'tinted' | 'secondary' | 'plain' | 'destructive';
  size?: 'sm' | 'md' | 'lg';
  /** Leading Lucide icon name. */
  icon?: string;
  iconRight?: string;
  /** Stretch to container width. */
  full?: boolean;
  disabled?: boolean;
  onClick?: () => void;
  children?: React.ReactNode;
  style?: React.CSSProperties;
}
export function Button(props: ButtonProps): JSX.Element;
