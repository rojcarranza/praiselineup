import * as React from 'react';
/** One coming date in Lineup (27) and Schedule (20): weekday + day tile, title, kind (Gig, Rehearsal, Service), subtitle and a group tag. Use inside ListGroup. */
export interface DateRowProps {
  /** "Fri" */
  weekday: string;
  /** "6" */
  day: string | number;
  title: React.ReactNode;
  subtitle?: React.ReactNode;
  /** "Gig", "Rehearsal", "Service" */
  kind?: string;
  group?: 'church' | 'band' | 'mine' | null;
  groupName?: React.ReactNode;
  /** Fills the date tile: the next date */
  highlight?: boolean;
  onClick?: () => void;
  last?: boolean;
}
export function DateRow(props: DateRowProps): JSX.Element;
