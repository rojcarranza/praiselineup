import * as React from 'react';
/** Inset grouped list container (iOS Settings style). Children are ListRow / SongRow. */
export interface ListGroupProps {
  header?: React.ReactNode;
  footer?: React.ReactNode;
  /** Apply screen margins. Default true. */
  inset?: boolean;
  children?: React.ReactNode;
}
export function ListGroup(props: ListGroupProps): JSX.Element;
