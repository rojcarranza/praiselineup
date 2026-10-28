import * as React from 'react';
/** Top bar: back button, leading/trailing actions, and a large Newsreader title. */
export interface NavBarProps {
  title: React.ReactNode;
  /** Small green overline above the large title, e.g. "Sunday 1 November". */
  eyebrow?: React.ReactNode;
  /** Large title (default) or compact centered title. */
  large?: boolean;
  backLabel?: string;
  onBack?: () => void;
  leading?: React.ReactNode;
  trailing?: React.ReactNode;
  /** Top padding for the status bar (54 on iPhone). */
  safeTop?: number;
  /** Rendered under the title (e.g. SearchField). */
  children?: React.ReactNode;
}
export function NavBar(props: NavBarProps): JSX.Element;
