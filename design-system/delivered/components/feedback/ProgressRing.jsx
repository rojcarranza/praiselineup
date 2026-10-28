import React from 'react';
export function ProgressRing({ value = 0, total = 1, size = 44, stroke = 4, label, children }) {
  const r = (size - stroke) / 2, c = 2 * Math.PI * r, p = total ? Math.min(1, value / total) : 0;
  return (
    <span style={{ position: 'relative', display: 'inline-flex', width: size, height: size, flexShrink: 0 }}>
      <svg width={size} height={size} style={{ transform: 'rotate(-90deg)' }} aria-label={label || value + ' of ' + total}>
        <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke="var(--border-strong)" strokeWidth={stroke} />
        <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke="var(--ready)" strokeWidth={stroke} strokeLinecap="round" strokeDasharray={c} strokeDashoffset={c * (1 - p)} style={{ transition: 'stroke-dashoffset var(--dur-slow) var(--ease-out)' }} />
      </svg>
      <span style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', font: '700 ' + Math.round(size * 0.27) + 'px/1 var(--font-sans)', fontVariantNumeric: 'tabular-nums', color: 'var(--text-primary)' }}>{children != null ? children : value + '/' + total}</span>
    </span>
  );
}
