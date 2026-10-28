import React from 'react';
export function BeatLights({ beats = 4, current = -1, size = 10 }) {
  return (
    <div aria-hidden="true" style={{ display: 'flex', alignItems: 'center', gap: size * 0.6 }}>
      {Array.from({ length: beats }, (_, i) => {
        const on = i === current, first = i === 0;
        return <span key={i} style={{ width: first ? size * 2 : size, height: size, borderRadius: size, background: on ? (first ? 'var(--dawn-400)' : 'var(--accent)') : 'var(--border-strong)',
          boxShadow: on ? '0 0 0 3px ' + (first ? 'rgba(227,174,63,.25)' : 'var(--focus-ring)') : 'none', transition: on ? 'none' : 'background 160ms ease-out, box-shadow 160ms' }} />;
      })}
    </div>
  );
}
