import React from 'react';
import { Icon } from './Icon.jsx';
const SIZES = { sm: { h: 32, px: 14, f: 15, i: 16, g: 6 }, md: { h: 44, px: 20, f: 17, i: 18, g: 8 }, lg: { h: 56, px: 26, f: 17, i: 20, g: 10 } };
export function Button({ variant = 'filled', size = 'md', icon, iconRight, full, disabled, onClick, children, style }) {
  const [pressed, setPressed] = React.useState(false);
  const s = SIZES[size] || SIZES.md;
  const v = {
    filled: { bg: pressed ? 'var(--accent-pressed)' : 'var(--accent)', fg: 'var(--text-on-accent)', sh: 'var(--shadow-accent)' },
    tinted: { bg: 'var(--accent-soft)', fg: 'var(--accent-soft-text)' },
    secondary: { bg: 'var(--surface-sunken)', fg: 'var(--text-primary)' },
    plain: { bg: 'transparent', fg: 'var(--accent)' },
    destructive: { bg: 'var(--danger-soft)', fg: 'var(--danger)' },
  }[variant];
  return (
    <button type="button" disabled={disabled} onClick={onClick}
      onPointerDown={() => setPressed(true)} onPointerUp={() => setPressed(false)} onPointerLeave={() => setPressed(false)}
      style={{ display: full ? 'flex' : 'inline-flex', width: full ? '100%' : undefined, alignItems: 'center', justifyContent: 'center', gap: s.g,
        height: s.h, padding: '0 ' + s.px + 'px', borderRadius: 'var(--radius-pill)', border: 0, background: v.bg, color: v.fg,
        boxShadow: variant === 'filled' && !disabled ? v.sh : 'none', font: '600 ' + s.f + 'px/1 var(--font-sans)', letterSpacing: '-.01em',
        cursor: disabled ? 'default' : 'pointer', opacity: disabled ? 0.4 : pressed && variant !== 'filled' ? 0.7 : 1,
        transform: pressed && !disabled ? 'scale(var(--press-scale))' : 'none', transition: 'transform var(--dur-fast) var(--ease-out), background var(--dur-fast)', whiteSpace: 'nowrap', ...style }}>
      {icon && <Icon name={icon} size={s.i} />}
      {children}
      {iconRight && <Icon name={iconRight} size={s.i} />}
    </button>
  );
}
