import React from 'react';
import { Icon } from '../core/Icon.jsx';
export function GroupChips({ options = [], value, onChange, label }) {
  return (
    <div role="radiogroup" aria-label={label} style={{ display: 'flex', gap: 6, overflowX: 'auto', scrollbarWidth: 'none', padding: '1px 1px 2px' }}>
      {options.map(o => { const v = typeof o === 'string' ? o : o.value, l = typeof o === 'string' ? o : o.label, ic = typeof o === 'string' ? null : o.icon, on = v === value; return (
        <button key={v} type="button" role="radio" aria-checked={on} onClick={() => onChange && onChange(v)}
          style={{ flex: '0 0 auto', height: 32, padding: '0 14px', borderRadius: 999, border: 0, cursor: 'pointer', font: (on ? '600' : '500') + ' 14px/1 var(--font-sans)',
            background: on ? 'var(--accent)' : 'var(--surface-card)', color: on ? 'var(--text-on-accent)' : 'var(--text-primary)', boxShadow: on ? 'none' : 'inset 0 0 0 1px var(--border-strong)' }}>{ic && <Icon name={ic} size={12} style={{ marginRight: 6, verticalAlign: '-1px' }} />}{l}</button>); })}
    </div>
  );
}
