import * as React from 'react';
/**
 * Team-only feed post: announcement, devotion or prayer request, with a "praying" reaction.
 */
export interface PostCardProps {
  type?: 'announcement' | 'devotion' | 'prayer' | 'note';
  author: string;
  /** e.g. "Leader", "Vocals". */
  role?: string;
  /** Relative time, e.g. "2h". */
  time?: string;
  title?: string;
  /** Scripture or quote, set in italic Newsreader. */
  verse?: string;
  body?: string;
  /** Count of teammates praying. */
  praying?: number;
  /** Current user tapped Pray. */
  prayed?: boolean;
  onPray?: () => void;
  /** Expiry line for prayer requests, e.g. "Expires 26 Nov". */
  expires?: string;
  /** Pinned announcement (gold outline). */
  pinned?: boolean;
  /** Report / block menu; pass null to hide. */
  onMenu?: (() => void) | null;
}
export function PostCard(props: PostCardProps): JSX.Element;
