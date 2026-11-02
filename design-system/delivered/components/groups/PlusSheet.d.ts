import * as React from 'react';
/** Plus purchase sheet (34): what Plus adds, the one-time price, Buy and Restore. */
export interface PlusSheetProps {
  open: boolean;
  onClose?: () => void;
  state?: 'idle' | 'buying' | 'bought' | 'restore-none';
  onBuy?: () => void;
  onRestore?: () => void;
}
export function PlusSheet(props: PlusSheetProps): JSX.Element | null;
