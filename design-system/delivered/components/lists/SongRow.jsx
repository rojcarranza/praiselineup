import React from 'react';
import { Badge } from '../core/Badge.jsx';
import { Icon } from '../core/Icon.jsx';
export function SongRow({ index, title, artist, keyName, tempo, time, starter, ready, notTeamKey, onClick, last, trailing }) {
  const [pressed, setPressed] = React.useState(false);
  return (
    <div onClick={onClick} onPointerDown={onClick ? () => setPressed(true) : undefined} onPointerUp={() => setPressed(false)} onPointerLeave={() => setPressed(false)}
      style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 12, padding: '12px 16px', minHeight: 64, cursor: onClick ? 'pointer' : undefined,
        background: pressed ? 'var(--surface-sunken)' : 'transparent', transition: 'background var(--dur-fast)' }}>
      {index != null && <span style={{ width: 20, font: '500 15px/1 var(--font-mono)', color: 'var(--text-tertiary)', textAlign: 'center' }}>{index}</span>}
      <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3 }}>
        <span style={{ display: 'flex', alignItems: 'center', gap: 6, font: 'var(--type-headline)', color: 'var(--text-primary)' }}>
          <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{title}</span>
          {starter && <Badge tone="starter" icon="file-music" style={{ height: 18, fontSize: 11 }}>Songbook</Badge>}
        </span>
        <span style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{[artist, time, tempo && tempo + ' BPM'].filter(Boolean).join(' · ')}</span>
      </div>
      {keyName && <span style={{ minWidth: 34, height: 28, padding: '0 8px', borderRadius: 8, display: 'flex', alignItems: 'center', justifyContent: 'center',
        background: notTeamKey ? 'var(--warning-soft)' : 'var(--accent-soft)', color: notTeamKey ? 'var(--warning-soft-text)' : 'var(--accent-soft-text)', font: '700 15px/1 var(--font-sans)' }}>{keyName}</span>}
      {ready != null && <span aria-label={ready ? 'Ready' : 'Not ready'} style={{ width: 22, height: 22, borderRadius: '50%', display: 'flex', alignItems: 'center', justifyContent: 'center',
        background: ready ? 'var(--ready)' : 'transparent', boxShadow: ready ? 'none' : 'inset 0 0 0 1.5px var(--linen-300)', color: '#fff' }}>{ready && <Icon name="check" size={13} />}</span>}
      {trailing}
      {!last && <span style={{ position: 'absolute', right: 0, bottom: 0, left: index != null ? 48 : 16, height: 0.5, background: 'var(--separator)' }} />}
    </div>
  );
}
