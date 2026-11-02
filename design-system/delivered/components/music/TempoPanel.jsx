import React from 'react';
import { Icon } from '../core/Icon.jsx';
const NAMES = [[40, 'Grave'], [60, 'Largo'], [66, 'Larghetto'], [76, 'Adagio'], [108, 'Andante'], [120, 'Moderato'], [156, 'Allegro'], [176, 'Vivace'], [200, 'Presto'], [999, 'Prestissimo']];
export function tempoName(bpm) { for (const [m, n] of NAMES) if (bpm < m) return n; return 'Prestissimo'; }
function Chip({ children, tone }) {
  return <span style={{ height: 26, padding: '0 10px', borderRadius: 999, display: 'inline-flex', alignItems: 'center', gap: 5, background: tone === 'warn' ? 'var(--warning-soft)' : 'var(--surface-sunken)', color: tone === 'warn' ? 'var(--warning-soft-text)' : 'var(--text-secondary)', font: '600 12px/1 var(--font-sans)', whiteSpace: 'nowrap' }}>{children}</span>;
}
function Round({ icon, label, onClick, size, filled, disabled }) {
  return <button type="button" aria-label={label} title={label} onClick={onClick} disabled={disabled}
    style={{ width: size, height: size, borderRadius: '50%', border: 0, padding: 0, flexShrink: 0, cursor: disabled ? 'default' : 'pointer', opacity: disabled ? 0.3 : 1, display: 'flex', alignItems: 'center', justifyContent: 'center',
      background: filled ? 'var(--accent)' : 'var(--surface-sunken)', color: filled ? 'var(--text-on-accent)' : 'var(--text-primary)', boxShadow: filled ? 'var(--shadow-accent)' : 'none' }}>
    <Icon name={icon} size={Math.round(size * 0.42)} /></button>;
}
export function TempoPanel({ title, feel, bpm = 72, teamBpm, time = '4/4', subdivision, countIn, playing, beat = -1, size = 'md', locked, onToggle, onTempo, onTap, onPrev, onNext, nextLabel, onSaveTeam, accessory, style }) {
  const beats = parseInt(time, 10) || 4;
  const lg = size === 'lg';
  const personal = teamBpm != null && teamBpm !== bpm;
  const cellH = lg ? 34 : 22;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: lg ? 16 : 10, padding: lg ? 20 : 14, borderRadius: lg ? 28 : 24, background: 'var(--surface-raised)', boxShadow: 'var(--shadow-raised), inset 0 0 0 0.5px var(--border-subtle)', ...style }}>
      {(title || accessory) && <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          {title && <div style={{ font: (lg ? '800 24px/1.15 ' : '700 18px/1.2 ') + 'var(--font-display)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{title}</div>}
          {feel && <div style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)', marginTop: 2 }}>{feel}</div>}
        </div>
        {accessory}
      </div>}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(' + beats + ', minmax(0,1fr))', gap: 6 }} aria-hidden="true">
        {Array.from({ length: beats }, (_, i) => {
          const on = playing && i === beat, first = i === 0;
          return <span key={i} style={{ height: cellH, borderRadius: lg ? 12 : 9, background: on ? (first ? 'var(--dawn-400)' : 'var(--accent)') : 'var(--surface-sunken)', boxShadow: first && !on ? 'inset 0 3px 0 var(--dawn-400)' : 'none', transition: on ? 'none' : 'background 160ms ease-out' }} />;
        })}
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
        {!locked && <Round icon="minus" label="Slower" size={lg ? 52 : 40} onClick={() => onTempo && onTempo(bpm - 1)} />}
        <div style={{ flex: 1, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 4 }}>
          <span style={{ font: '700 ' + (lg ? 72 : 48) + 'px/0.95 var(--font-sans)', letterSpacing: '-.03em', fontVariantNumeric: 'tabular-nums', color: personal ? 'var(--warning-soft-text)' : 'var(--text-primary)' }}>{bpm}</span>
          <span style={{ font: '600 11px/1 var(--font-sans)', letterSpacing: '.1em', textTransform: 'uppercase', color: 'var(--text-tertiary)' }}>BPM · {tempoName(bpm)}</span>
        </div>
        {!locked && <Round icon="plus" label="Faster" size={lg ? 52 : 40} onClick={() => onTempo && onTempo(bpm + 1)} />}
      </div>
      <div style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'center', gap: 6 }}>
        <Chip>{time}</Chip>
        {subdivision && <Chip>{subdivision}</Chip>}
        {countIn ? <Chip>{countIn}-bar count-in</Chip> : null}
        {personal && <Chip tone="warn">Team tempo {teamBpm}</Chip>}
      </div>
      {personal && !locked && <div style={{ display: 'flex', gap: 6 }}>
        <button type="button" onClick={() => onTempo && onTempo(teamBpm)} style={{ flex: 1, height: 32, border: 0, borderRadius: 999, background: 'var(--surface-sunken)', color: 'var(--text-primary)', font: '600 13px/1 var(--font-sans)', cursor: 'pointer' }}>Back to {teamBpm}</button>
        {onSaveTeam && <button type="button" onClick={onSaveTeam} style={{ flex: 1, height: 32, border: 0, borderRadius: 999, background: 'var(--accent-soft)', color: 'var(--accent-soft-text)', font: '600 13px/1 var(--font-sans)', cursor: 'pointer' }}>Save {bpm} for team</button>}
      </div>}
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: lg ? 18 : 12 }}>
        {onPrev !== undefined && <Round icon="skip-back" label="Previous song" size={lg ? 52 : 40} onClick={onPrev} disabled={!onPrev} />}
        {onTap && !locked && <button type="button" onClick={onTap} style={{ height: lg ? 52 : 40, padding: '0 18px', borderRadius: 999, border: 0, background: 'var(--surface-sunken)', color: 'var(--text-primary)', font: '600 15px/1 var(--font-sans)', cursor: 'pointer' }}>Tap</button>}
        <Round icon={playing ? 'square' : 'play'} label={playing ? 'Stop click' : 'Start click'} size={lg ? 76 : 56} filled onClick={onToggle} />
        {onNext !== undefined && <Round icon="skip-forward" label="Next song" size={lg ? 52 : 40} onClick={onNext} disabled={!onNext} />}
      </div>
      {nextLabel && <div style={{ textAlign: 'center', font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Next: {nextLabel}</div>}
    </div>
  );
}
