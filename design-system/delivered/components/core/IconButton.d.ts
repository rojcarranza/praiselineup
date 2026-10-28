import * as React from 'react';
/** Circular icon-only button for nav bars, toolbars and stage controls. */
export interface IconButtonProps {
  /** Lucide icon name. */
  icon: string;
  variant?: 'plain' | 'tinted' | 'filled' | 'secondary' | 'glass';
  /** Diameter in px. 32, 44 (default) or 64 for stage mode. */
  size?: number;
  /** Required accessible label (VoiceOver). */
  label: string;
  /** Toggle-on state, renders filled accent. */
  active?: boolean;
  disabled?: boolean;
  onClick?: () => void;
  style?: React.CSSProperties;
}
export function IconButton(props: IconButtonProps): JSX.Element;
