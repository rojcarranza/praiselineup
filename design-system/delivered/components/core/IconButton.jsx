import React from 'react';
import { Icon } from './Icon.jsx';
export function IconButton({ icon, variant = 'plain', size = 44, label, active, onClick, disabled, style }) {
  const [pressed, setPressed] = React.useState(false);
  const v = active ? { bg: 'var(--accent)', fg: 'var(--text-on-accent)', bd: 'transparent' } : {
    plain: { bg: 'transparent', fg: 'var(--accent)', bd: 'transparent' },
    tinted: { bg: 'var(--accent-soft)', fg: 'var(--accent-soft-text)', bd: 'transparent' },
    filled: { bg: 'var(--accent)', fg: 'var(--text-on-accent)', bd: 'transparent' },
    secondary: { bg: 'var(--surface-sunken)', fg: 'var(--text-primary)', bd: 'transparent' },
    glass: { bg: 'var(--surface-glass)', fg: 'var(--text-primary)', bd: 'var(--border-subtle)' },
  }[variant];
  return (
    <button type="button" aria-label={label} title={label} onClick={onClick} disabled={disabled}
      onPointerDown={() => setPressed(true)} onPointerUp={() => setPressed(false)} onPointerLeave={() => setPressed(false)}
      style={{ width: size, height: size, flexShrink: 0, borderRadius: '50%', display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
        background: v.bg, color: v.fg, border: '0.5px solid ' + v.bd, backdropFilter: variant === 'glass' ? 'var(--blur-glass)' : undefined,
        WebkitBackdropFilter: variant === 'glass' ? 'var(--blur-glass)' : undefined, boxShadow: variant === 'glass' ? 'var(--shadow-xs)' : 'none',
        cursor: 'pointer', padding: 0, opacity: disabled ? 0.35 : pressed ? 0.7 : 1, transform: pressed ? 'scale(.94)' : 'none',
        transition: 'transform var(--dur-fast) var(--ease-out), background var(--dur-fast)', ...style }}>
      <Icon name={icon} size={Math.round(size * 0.45)} />
    </button>
  );
}
