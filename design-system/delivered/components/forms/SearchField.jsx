import React from 'react';
import { Icon } from '../core/Icon.jsx';
export function SearchField({ value, onChange, placeholder = 'Search' }) {
  return (
    <label style={{ display: 'flex', alignItems: 'center', gap: 6, height: 36, padding: '0 10px', borderRadius: 10, background: 'var(--surface-sunken)', color: 'var(--text-tertiary)' }}>
      <Icon name="search" size={17} />
      <input value={value} placeholder={placeholder} onChange={e => onChange && onChange(e.target.value)}
        style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', font: 'var(--type-body)', color: 'var(--text-primary)' }} />
      {value ? <button type="button" aria-label="Clear" onClick={() => onChange && onChange('')} style={{ border: 0, background: 'none', padding: 0, cursor: 'pointer', color: 'var(--text-tertiary)', display: 'flex' }}><Icon name="circle-x" size={17} /></button> : null}
    </label>
  );
}
