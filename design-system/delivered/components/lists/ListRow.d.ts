import * as React from 'react';
/** One row in a ListGroup: optional icon tile, title, subtitle, detail and accessory. */
export interface ListRowProps {
  /** Lucide icon shown in a 30px rounded tile. */
  icon?: string;
  /** Tile background. Default var(--accent). */
  iconBg?: string;
  title: React.ReactNode;
  subtitle?: React.ReactNode;
  /** Right-aligned value text. */
  detail?: React.ReactNode;
  /** 'chevron' | 'check' | any node (e.g. <Switch/>). */
  accessory?: 'chevron' | 'check' | React.ReactNode;
  onClick?: () => void;
  destructive?: boolean;
  /** Set by ListGroup to hide the last separator. */
  last?: boolean;
  children?: React.ReactNode;
}
export function ListRow(props: ListRowProps): JSX.Element;
