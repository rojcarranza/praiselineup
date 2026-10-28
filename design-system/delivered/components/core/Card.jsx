import React from 'react';
export function Card({ variant = 'elevated', padding = 16, onClick, children, style }) {
  const [pressed, setPressed] = React.useState(false);
  const v = { elevated: { bg: 'var(--surface-card)', sh: 'var(--shadow-card)', bd: 'none' }, tint: { bg: 'var(--surface-tint)', sh: 'none', bd: 'none' }, outline: { bg: 'transparent', sh: 'none', bd: 'inset 0 0 0 1px var(--border-strong)' } }[variant];
  return (
    <div onClick={onClick} onPointerDown={onClick ? () => setPressed(true) : undefined} onPointerUp={() => setPressed(false)} onPointerLeave={() => setPressed(false)}
      style={{ background: v.bg, borderRadius: 'var(--radius-card)', boxShadow: v.bd !== 'none' ? v.bd : v.sh, padding, cursor: onClick ? 'pointer' : undefined,
        transform: pressed ? 'scale(.985)' : 'none', transition: 'transform var(--dur-fast) var(--ease-out)', ...style }}>
      {children}
    </div>
  );
}
