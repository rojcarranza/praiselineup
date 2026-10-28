import * as React from 'react';
/** Bottom sheet that slides over its positioned parent (key picker, chord diagram, display options). */
export interface SheetProps {
  open: boolean;
  title?: React.ReactNode;
  onClose?: () => void;
  /** 'auto' fits content; 'medium' 55%; 'large' 92%. */
  detent?: 'auto' | 'medium' | 'large';
  footer?: React.ReactNode;
  children?: React.ReactNode;
}
export function Sheet(props: SheetProps): JSX.Element | null;
