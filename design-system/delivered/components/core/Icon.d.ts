import * as React from 'react';
/** Lucide glyph (stand-in for SF Symbols), tinted with currentColor via CSS mask. */
export interface IconProps {
  /** Lucide icon name, kebab-case, e.g. "music", "check", "chevron-right". */
  name: string;
  /** Pixel size. Default 20. */
  size?: number;
  /** Any CSS color or token, default currentColor. */
  color?: string;
  /** Accessible label; omit for decorative icons. */
  label?: string;
  style?: React.CSSProperties;
}
export function Icon(props: IconProps): JSX.Element;
