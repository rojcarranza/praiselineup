import React from 'react';
export function FreeSongsMeter({ used = 0, total = 30, plus, onPlus }) {
  const full = used >= total, p = Math.min(1, used / total);
  if (plus) return <div style={{ display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}><span style={{ font: '700 11px/1 var(--font-sans)', letterSpacing: '.06em', padding: '4px 8px', borderRadius: 999, background: 'var(--accent)', color: 'var(--text-on-accent)' }}>PLUS</span>Unlimited songs of your own</div>;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
      <div style={{ display: 'flex', alignItems: 'baseline', gap: 8 }}>
        <span style={{ flex: 1, font: 'var(--type-headline)', color: 'var(--text-primary)' }}>{used} of {total} free songs</span>
        {onPlus && <button type="button" onClick={onPlus} style={{ border: 0, background: 'none', padding: 0, cursor: 'pointer', color: 'var(--accent)', font: '600 15px/1 var(--font-sans)' }}>More with Plus</button>}
      </div>
      <div role="progressbar" aria-valuemin={0} aria-valuemax={total} aria-valuenow={used} style={{ height: 6, borderRadius: 3, background: 'var(--surface-sunken)', overflow: 'hidden' }}>
        <div style={{ width: (p * 100) + '%', height: '100%', borderRadius: 3, background: full ? 'var(--warning)' : 'var(--accent-bright)' }} />
      </div>
      {full && <span style={{ font: 'var(--type-footnote)', color: 'var(--warning-soft-text)' }}>All 30 used. Group songs never count.</span>}
    </div>
  );
}
