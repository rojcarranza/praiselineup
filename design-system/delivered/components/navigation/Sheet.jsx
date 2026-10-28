import React from 'react';
import { IconButton } from '../core/IconButton.jsx';
export function Sheet({ open, title, onClose, detent = 'auto', children, footer }) {
  const [shown, setShown] = React.useState(false);
  React.useEffect(() => { if (open) { const r = requestAnimationFrame(() => setShown(true)); return () => cancelAnimationFrame(r); } setShown(false); }, [open]);
  if (!open) return null;
  const h = detent === 'large' ? '92%' : detent === 'medium' ? '55%' : undefined;
  return (
    <div style={{ position: 'absolute', inset: 0, zIndex: 40, display: 'flex', flexDirection: 'column', justifyContent: 'flex-end' }}>
      <div onClick={onClose} style={{ position: 'absolute', inset: 0, background: 'var(--overlay-scrim)', opacity: shown ? 1 : 0, transition: 'opacity var(--dur-base)' }} />
      <div role="dialog" aria-label={typeof title === 'string' ? title : undefined} style={{ position: 'relative', height: h, maxHeight: '92%', display: 'flex', flexDirection: 'column', background: 'var(--surface-raised)',
        borderRadius: 'var(--radius-sheet) var(--radius-sheet) 0 0', boxShadow: 'var(--shadow-sheet)', transform: shown ? 'none' : 'translateY(100%)', transition: 'transform var(--dur-slow) var(--ease-out)', paddingBottom: 34 }}>
        <div style={{ width: 36, height: 5, borderRadius: 3, background: 'var(--border-strong)', margin: '6px auto 0' }} />
        <div style={{ display: 'flex', alignItems: 'center', padding: '6px 12px 8px 20px', gap: 8 }}>
          <div style={{ flex: 1, font: 'var(--type-title3)', color: 'var(--text-primary)' }}>{title}</div>
          {onClose && <IconButton icon="x" label="Close" variant="secondary" size={32} onClick={onClose} />}
        </div>
        <div style={{ flex: 1, overflow: 'auto', padding: '4px 20px 8px' }}>{children}</div>
        {footer && <div style={{ padding: '8px 20px 0' }}>{footer}</div>}
      </div>
    </div>
  );
}
