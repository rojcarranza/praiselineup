import React from 'react';
export function TextField({ label, value, placeholder, onChange, helper, error, mono, multiline, rows = 4, style }) {
  const [focus, setFocus] = React.useState(false);
  const Tag = multiline ? 'textarea' : 'input';
  return (
    <label style={{ display: 'flex', flexDirection: 'column', gap: 6, ...style }}>
      {label && <span style={{ font: 'var(--type-footnote)', fontWeight: 500, color: 'var(--text-secondary)' }}>{label}</span>}
      <Tag value={value} placeholder={placeholder} rows={multiline ? rows : undefined} onChange={e => onChange && onChange(e.target.value)}
        onFocus={() => setFocus(true)} onBlur={() => setFocus(false)}
        style={{ minHeight: 44, padding: multiline ? '12px 14px' : '0 14px', borderRadius: 12, border: 0, outline: 'none', resize: 'vertical',
          background: 'var(--surface-card)', color: 'var(--text-primary)', font: mono ? 'var(--type-mono)' : 'var(--type-body)',
          boxShadow: error ? 'inset 0 0 0 1.5px var(--danger)' : focus ? 'inset 0 0 0 1.5px var(--accent), 0 0 0 4px var(--focus-ring)' : 'inset 0 0 0 1px var(--border-subtle)',
          transition: 'box-shadow var(--dur-fast)' }} />
      {(error || helper) && <span style={{ font: 'var(--type-caption)', color: error ? 'var(--danger)' : 'var(--text-tertiary)' }}>{error || helper}</span>}
    </label>
  );
}
