import React from 'react';
export function SetHeader({ set, count, duration, song, of, stage, style }) {
  if (stage) return (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8, font: '700 12px/1 var(--font-sans)', letterSpacing: '.08em', textTransform: 'uppercase', color: 'var(--accent)', ...style }}>
      {set != null && <span style={{ padding: '4px 8px', borderRadius: 999, background: 'var(--accent-soft)', color: 'var(--accent-soft-text)' }}>Set {set}</span>}
      <span>Song {song} of {of}</span>
    </span>
  );
  return (
    <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, padding: '0 4px', ...style }}>
      <span style={{ font: '800 17px/22px var(--font-display)', fontStretch: 'var(--display-stretch)', color: 'var(--text-primary)' }}>{set != null ? 'Set ' + set : 'Setlist'}</span>
      <span style={{ font: '600 13px/18px var(--font-sans)', color: 'var(--text-secondary)' }}>{count} songs{duration ? ' · ' + duration : ''}</span>
    </div>
  );
}
