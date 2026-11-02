import * as React from 'react';
/**
 * Large tappable choice on How will you play? (screen 2) and Groups (32): icon tile, display-type title, one-line subtitle.
 */
export interface ChoiceCardProps {
  /** Lucide icon name */
  icon: string;
  title: React.ReactNode;
  subtitle?: React.ReactNode;
  selected?: boolean;
  onClick?: () => void;
  /** 'chevron' navigates, 'radio' picks; or any node */
  accessory?: 'chevron' | 'radio' | React.ReactNode;
}
export function ChoiceCard(props: ChoiceCardProps): JSX.Element;
