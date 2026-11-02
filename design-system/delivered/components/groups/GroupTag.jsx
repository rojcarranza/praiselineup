import React from 'react';
const K = { church: ['var(--group-church)', 'var(--group-church-line)'], band: ['var(--group-band)', 'var(--group-band-line)'], mine: ['var(--group-mine)', 'var(--group-mine-line)'], starter: ['var(--group-mine)', 'var(--group-mine-line)'] };
export function GroupTag({ kind = 'mine', children, style }) {
  const [fg, line] = K[kind] || K.mine;
  return <span style={{ display: 'inline-flex', alignItems: 'center', height: 18, padding: '0 7px', borderRadius: 999, boxShadow: 'inset 0 0 0 1px ' + line, color: fg, font: '700 10px/1 var(--font-sans)', letterSpacing: '.05em', textTransform: 'uppercase', whiteSpace: 'nowrap', ...style }}>{children || { church: 'Church', band: 'Band', mine: 'Mine', starter: 'Starter' }[kind]}</span>;
}
