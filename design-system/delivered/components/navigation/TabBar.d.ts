import * as React from 'react';
/** Floating glass capsule tab bar (iPhone). */
export interface TabItem { id: string; label: string; /** Lucide icon */ icon: string; badge?: number; }
export interface TabBarProps {
  tabs: TabItem[];
  active: string;
  onChange?: (id: string) => void;
  style?: React.CSSProperties;
}
export function TabBar(props: TabBarProps): JSX.Element;
