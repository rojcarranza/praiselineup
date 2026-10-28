import React from 'react';
export function Switch({ checked, onChange, disabled, label }) {
  return (
    <button type="button" role="switch" aria-checked={!!checked} aria-label={label} disabled={disabled} onClick={() => onChange && onChange(!checked)}
      style={{ width: 51, height: 31, borderRadius: 999, border: 0, padding: 2, flexShrink: 0, cursor: 'pointer', opacity: disabled ? 0.4 : 1,
        background: checked ? 'var(--accent)' : 'var(--border-strong)', transition: 'background var(--dur-base) var(--ease-out)', display: 'flex' }}>
      <span style={{ width: 27, height: 27, borderRadius: '50%', background: '#fff', boxShadow: '0 2px 6px rgba(0,0,0,.18)',
        transform: checked ? 'translateX(20px)' : 'none', transition: 'transform var(--dur-base) var(--ease-spring)' }} />
    </button>
  );
}
