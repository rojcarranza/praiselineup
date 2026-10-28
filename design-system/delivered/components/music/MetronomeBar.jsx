import React from 'react';
import { Icon } from '../core/Icon.jsx';
import { BeatLights } from './BeatLights.jsx';
export function MetronomeBar({ bpm = 72, teamBpm, time = '4/4', playing, beat = -1, onToggle, onTempo, onTap, autoScroll, onAutoScroll, countIn }) {
  const beats = parseInt(time, 10) || 4;
  const sm = { width: 32, height: 32, borderRadius: '50%', border: 0, background: 'var(--surface-sunken)', color: 'var(--text-primary)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', padding: 0 };
  const personal = teamBpm != null && teamBpm !== bpm;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8, padding: 10, borderRadius: 26, background: 'var(--surface-glass)', backdropFilter: 'var(--blur-glass)', WebkitBackdropFilter: 'var(--blur-glass)', boxShadow: 'var(--shadow-raised), inset 0 0 0 0.5px var(--border-subtle)' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        <button type="button" aria-label={playing ? 'Stop click' : 'Start click'} onClick={onToggle}
          style={{ width: 48, height: 48, borderRadius: '50%', border: 0, background: 'var(--accent)', color: 'var(--text-on-accent)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', boxShadow: 'var(--shadow-accent)', flexShrink: 0 }}>
          <Icon name={playing ? 'pause' : 'play'} size={22} />
        </button>
        <div style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 6, minWidth: 0 }}>
          <BeatLights beats={beats} current={playing ? beat : -1} size={9} />
          <span style={{ font: 'var(--type-caption)', color: personal ? 'var(--warning-soft-text)' : 'var(--text-secondary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
            {countIn ? 'Count-in…' : personal ? 'Practising at ' + bpm + ', team tempo ' + teamBpm : time + ' · team tempo'}
          </span>
        </div>
        <button type="button" aria-label="Slower" style={sm} onClick={() => onTempo && onTempo(bpm - 1)}><Icon name="minus" size={15} /></button>
        <span style={{ minWidth: 38, textAlign: 'center', font: '700 20px/1 var(--font-sans)', fontVariantNumeric: 'tabular-nums', color: 'var(--text-primary)' }}>{bpm}<span style={{ display: 'block', font: '600 9px/1.4 var(--font-sans)', color: 'var(--text-tertiary)', letterSpacing: '.06em' }}>BPM</span></span>
        <button type="button" aria-label="Faster" style={sm} onClick={() => onTempo && onTempo(bpm + 1)}><Icon name="plus" size={15} /></button>
      </div>
      {(onTap || onAutoScroll) && <div style={{ display: 'flex', gap: 6 }}>
        {onTap && <button type="button" onClick={onTap} style={{ flex: 1, height: 32, border: 0, borderRadius: 999, background: 'var(--surface-sunken)', color: 'var(--text-primary)', font: '600 13px/1 var(--font-sans)', cursor: 'pointer' }}>Tap tempo</button>}
        {onAutoScroll && <button type="button" onClick={onAutoScroll} aria-pressed={!!autoScroll} style={{ flex: 1, height: 32, border: 0, borderRadius: 999, background: autoScroll ? 'var(--accent-soft)' : 'var(--surface-sunken)', color: autoScroll ? 'var(--accent-soft-text)' : 'var(--text-primary)', font: '600 13px/1 var(--font-sans)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6 }}><Icon name="arrow-down-to-line" size={14} />Auto-scroll</button>}
        {personal && <button type="button" onClick={() => onTempo && onTempo(teamBpm)} style={{ flex: 1, height: 32, border: 0, borderRadius: 999, background: 'var(--warning-soft)', color: 'var(--warning-soft-text)', font: '600 13px/1 var(--font-sans)', cursor: 'pointer' }}>Team tempo</button>}
      </div>}
    </div>
  );
}
