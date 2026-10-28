import React from 'react';
import { Icon } from '../core/Icon.jsx';
const T = { announcement: { bg: 'var(--warning-soft)', fg: 'var(--warning-soft-text)', icon: 'megaphone' }, info: { bg: 'var(--accent-soft)', fg: 'var(--accent-soft-text)', icon: 'info' }, offline: { bg: 'var(--surface-sunken)', fg: 'var(--text-secondary)', icon: 'cloud-off' }, scheduled: { bg: 'var(--accent-soft)', fg: 'var(--accent-soft-text)', icon: 'calendar-check' }, unscheduled: { bg: 'var(--surface-sunken)', fg: 'var(--text-secondary)', icon: 'calendar-x' }, danger: { bg: 'var(--danger-soft)', fg: 'var(--danger-soft-text)', icon: 'circle-alert' } };
export function Banner({ tone = 'announcement', icon, title, children, onClose, action }) {
  const t = T[tone] || T.info;
  return (
    <div role="status" style={{ display: 'flex', gap: 12, alignItems: 'flex-start', padding: '12px 14px', borderRadius: 16, background: t.bg }}>
      <span style={{ color: t.fg, paddingTop: 1 }}><Icon name={icon || t.icon} size={20} /></span>
      <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
        {title && <span style={{ font: '600 15px/20px var(--font-sans)', color: tone === 'offline' || tone === 'unscheduled' ? 'var(--text-primary)' : t.fg }}>{title}</span>}
        {children && <span style={{ font: 'var(--type-subhead)', color: 'var(--text-primary)' }}>{children}</span>}
        {action}
      </div>
      {onClose && <button type="button" aria-label="Dismiss" onClick={onClose} style={{ border: 0, background: 'none', padding: 0, cursor: 'pointer', color: t.fg, display: 'flex' }}><Icon name="x" size={18} /></button>}
    </div>
  );
}
