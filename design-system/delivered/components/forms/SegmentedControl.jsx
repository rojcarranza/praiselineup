import React from 'react';
export function SegmentedControl({ options, value, onChange, size = 'md', full = true }) {
  const h = size === 'sm' ? 28 : 34;
  return (
    <div role="tablist" style={{ display: full ? 'flex' : 'inline-flex', padding: 2, gap: 2, borderRadius: 10, background: 'var(--surface-sunken)', width: full ? '100%' : undefined }}>
      {options.map(o => {
        const opt = typeof o === 'string' ? { value: o, label: o } : o;
        const on = opt.value === value;
        return (
          <button key={opt.value} type="button" role="tab" aria-selected={on} onClick={() => onChange && onChange(opt.value)}
            style={{ flex: full ? 1 : undefined, height: h, padding: '0 12px', border: 0, borderRadius: 8, cursor: 'pointer',
              background: on ? 'var(--surface-raised)' : 'transparent', boxShadow: on ? '0 1px 3px rgba(0,0,0,.12)' : 'none',
              color: 'var(--text-primary)', font: (on ? 600 : 500) + ' ' + (size === 'sm' ? 13 : 14) + 'px/1 var(--font-sans)', transition: 'background var(--dur-fast)' }}>
            {opt.label}
          </button>
        );
      })}
    </div>
  );
}
