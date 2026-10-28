import React from 'react';
import { Icon } from '../core/Icon.jsx';
const KEYS = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];
export function KeyPicker({ value, original, onChange }) {
  const i = KEYS.indexOf(value);
  const step = d => onChange && onChange(KEYS[((i + d) % 12 + 12) % 12]);
  const small = { height: 40, border: 0, borderRadius: 12, background: 'var(--surface-sunken)', color: 'var(--text-primary)', font: '600 15px/1 var(--font-sans)', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6, cursor: 'pointer', flex: 1 };
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(6, minmax(0,1fr))', gap: 8 }}>
        {KEYS.map(k => {
          const on = k === value, orig = k === original;
          return (
            <button key={k} type="button" onClick={() => onChange && onChange(k)} aria-pressed={on}
              style={{ height: 52, borderRadius: 14, border: 0, cursor: 'pointer', position: 'relative', background: on ? 'var(--accent)' : 'var(--surface-card)',
                color: on ? 'var(--text-on-accent)' : 'var(--text-primary)', boxShadow: on ? 'var(--shadow-accent)' : orig ? 'inset 0 0 0 1.5px var(--accent)' : 'inset 0 0 0 1px var(--border-subtle)',
                font: '700 19px/1 var(--font-sans)', transition: 'background var(--dur-fast)' }}>
              {k}
              {orig && <span style={{ position: 'absolute', left: 0, right: 0, bottom: 5, font: '600 8.5px/1 var(--font-sans)', letterSpacing: '.04em', textTransform: 'uppercase', color: on ? 'var(--text-on-accent)' : 'var(--accent)' }}>Orig</span>}
            </button>
          );
        })}
      </div>
      <div style={{ display: 'flex', gap: 8 }}>
        <button type="button" style={small} onClick={() => step(-1)}><Icon name="minus" size={16} />½ step</button>
        <button type="button" style={{ ...small, color: 'var(--accent)' }} onClick={() => onChange && onChange(original)} disabled={value === original}><Icon name="rotate-ccw" size={16} />Original</button>
        <button type="button" style={small} onClick={() => step(1)}><Icon name="plus" size={16} />½ step</button>
      </div>
    </div>
  );
}
