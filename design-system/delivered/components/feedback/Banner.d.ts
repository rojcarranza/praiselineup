import * as React from 'react';
/** Inline message strip: leader announcement, app info, offline notice. Never blocks. */
export interface BannerProps {
  /** scheduled / unscheduled: shown on This Sunday when there is no announcement. */
  tone?: 'announcement' | 'info' | 'offline' | 'scheduled' | 'unscheduled' | 'danger';
  /** Override the default Lucide icon. */
  icon?: string;
  title?: React.ReactNode;
  children?: React.ReactNode;
  onClose?: () => void;
  action?: React.ReactNode;
}
export function Banner(props: BannerProps): JSX.Element;
