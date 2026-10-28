import React from 'react';
import { Icon } from './Icon.jsx';
const TONES = {
  neutral: { bg: 'var(--surface-sunken)', fg: 'var(--text-secondary)' },
  accent: { bg: 'var(--accent-soft)', fg: 'var(--accent-soft-text)' },
  solid: { bg: 'var(--accent)', fg: 'var(--text-on-accent)' },
  starter: { bg: 'transparent', fg: 'var(--accent)', bd: 'var(--accent)' },
  warning: { bg: 'var(--warning-soft)', fg: 'var(--warning-soft-text)' },
  danger: { bg: 'var(--danger-soft)', fg: 'var(--danger-soft-text)' },
};
export function Badge({ tone = 'neutral', icon, children, style }) {
  const t = TONES[tone] || TONES.neutral;
  return (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, height: 22, padding: '0 8px', borderRadius: 'var(--radius-pill)',
      background: t.bg, color: t.fg, boxShadow: t.bd ? 'inset 0 0 0 1px ' + t.bd : 'none', font: '600 12px/1 var(--font-sans)', whiteSpace: 'nowrap', ...style }}>
      {icon && <Icon name={icon} size={12} />}{children}
    </span>
  );
}
