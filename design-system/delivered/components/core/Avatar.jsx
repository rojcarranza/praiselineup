import React from 'react';
import { Icon } from './Icon.jsx';
const HUES = [['var(--green-100)', 'var(--green-800)'], ['var(--dawn-100)', 'var(--dawn-600)'], ['var(--sky-50)', 'var(--sky-500)'], ['var(--linen-100)', 'var(--linen-700)'], ['var(--red-50)', 'var(--red-600)']];
export function Avatar({ name = '', size = 32, ready, ring, style }) {
  const initials = name.split(' ').map(w => w[0]).join('').slice(0, 2).toUpperCase();
  let h = 0; for (let i = 0; i < name.length; i++) h = (h + name.charCodeAt(i)) % HUES.length;
  const [bg, fg] = HUES[h];
  return (
    <span title={name} style={{ position: 'relative', display: 'inline-flex', width: size, height: size, flexShrink: 0, ...style }}>
      <span style={{ width: size, height: size, borderRadius: '50%', background: bg, color: fg, display: 'flex', alignItems: 'center', justifyContent: 'center',
        font: '600 ' + Math.round(size * 0.4) + 'px/1 var(--font-sans)', boxShadow: ring ? '0 0 0 2px var(--surface-card)' : 'none' }}>{initials}</span>
      {ready && <span style={{ position: 'absolute', right: -2, bottom: -2, width: Math.max(14, size * 0.42), height: Math.max(14, size * 0.42), borderRadius: '50%', background: 'var(--ready)', color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 0 2px var(--surface-card)' }}><Icon name="check" size={Math.max(9, size * 0.26)} /></span>}
    </span>
  );
}
