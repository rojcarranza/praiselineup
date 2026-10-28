import * as React from 'react';
/**
 * Song in a lineup or library list: title, artist · time · tempo, key chip, ready mark.
 */
export interface SongRowProps {
  /** Position in the lineup (1-based). Omit in the library. */
  index?: number;
  title: string;
  artist?: string;
  /** Display key, e.g. "D", "B♭". */
  keyName?: string;
  tempo?: number;
  /** Time signature, e.g. "3/4". */
  time?: string;
  /** Public-domain starter hymn. */
  starter?: boolean;
  /** true/false shows a ready circle; undefined hides it. */
  ready?: boolean;
  /** Personal key differs from the team key (gold chip). */
  notTeamKey?: boolean;
  onClick?: () => void;
  last?: boolean;
  trailing?: React.ReactNode;
}
export function SongRow(props: SongRowProps): JSX.Element;
