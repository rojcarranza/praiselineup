import React from 'react';
export function ChordDiagram({ name, frets = [], fingers = [], baseFret = 1, barre, width = 120, showName = true }) {
  const strings = 6, rows = 5, pad = 14, top = 22;
  const gw = width - pad * 2, cell = gw / (strings - 1), rowH = cell * 1.15, gh = rowH * rows;
  const H = top + gh + 14;
  const x = i => pad + i * cell, y = f => top + (f - baseFret + 0.5) * rowH;
  return (
    <figure style={{ margin: 0, display: 'inline-flex', flexDirection: 'column', alignItems: 'center', gap: 6 }}>
      {showName && <figcaption style={{ font: '700 20px/1 var(--font-sans)', color: 'var(--chord)' }}>{name}</figcaption>}
      <svg width={width} height={H} viewBox={'0 0 ' + width + ' ' + H} role="img" aria-label={name + ' chord diagram'}>
        {baseFret === 1 ? <rect x={pad - 1} y={top - 4} width={gw + 2} height={4} rx={1} fill="var(--text-primary)" /> : <text x={2} y={top + rowH * 0.62} fontSize={11} fontFamily="var(--font-sans)" fill="var(--text-secondary)">{baseFret}fr</text>}
        {Array.from({ length: rows + 1 }, (_, r) => <line key={'r' + r} x1={pad} x2={pad + gw} y1={top + r * rowH} y2={top + r * rowH} stroke="var(--border-strong)" strokeWidth={1} />)}
        {Array.from({ length: strings }, (_, s) => <line key={'s' + s} x1={x(s)} x2={x(s)} y1={top} y2={top + gh} stroke="var(--text-secondary)" strokeWidth={1.2} />)}
        {barre && <rect x={x(barre.from) - cell * 0.32} y={y(barre.fret) - cell * 0.32} width={x(barre.to) - x(barre.from) + cell * 0.64} height={cell * 0.64} rx={cell * 0.32} fill="var(--accent)" />}
        {frets.map((f, s) => {
          if (f === 'x' || f === -1) return <text key={s} x={x(s)} y={top - 9} textAnchor="middle" fontSize={11} fontWeight={600} fontFamily="var(--font-sans)" fill="var(--text-tertiary)">×</text>;
          if (f === 0) return <circle key={s} cx={x(s)} cy={top - 12} r={3.6} fill="none" stroke="var(--text-secondary)" strokeWidth={1.3} />;
          return <g key={s}><circle cx={x(s)} cy={y(f)} r={cell * 0.36} fill="var(--accent)" />{fingers[s] ? <text x={x(s)} y={y(f) + 4} textAnchor="middle" fontSize={cell * 0.42} fontWeight={700} fontFamily="var(--font-sans)" fill="var(--text-on-accent)">{fingers[s]}</text> : null}</g>;
        })}
      </svg>
    </figure>
  );
}
