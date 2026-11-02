import * as React from 'react';
/** Leave a group sheet (33): what stays and what leaves, then a destructive Leave. An only leader is asked to hand over first. */
export interface LeaveSheetProps {
  open: boolean;
  onClose?: () => void;
  groupName?: string;
  onlyLeader?: boolean;
  onLeave?: () => void;
  onHandOver?: () => void;
}
export function LeaveSheet(props: LeaveSheetProps): JSX.Element | null;
