import React from 'react';
import { GroupTag } from './GroupTag.jsx';
import { Icon } from '../core/Icon.jsx';
export function DateRow({ weekday, day, title, subtitle, kind, group = 'church', groupName, onClick, last, highlight }) {
  const [pressed, setPressed] = React.useState(false);
  return (
    <div role={onClick ? 'button' : undefined} onClick={onClick} onPointerDown={() => setPressed(true)} onPointerUp={() => setPressed(false)} onPointerLeave={() => setPressed(false)}
      style={{ display: 'flex', alignItems: 'center', gap: 12, minHeight: 60, padding: '8px 14px 8px 12px', cursor: onClick ? 'pointer' : 'default', background: pressed && onClick ? 'var(--surface-sunken)' : 'transparent', boxShadow: last ? 'none' : 'inset 0 -0.5px 0 var(--separator)' }}>
      <div style={{ flex: '0 0 42px', height: 46, borderRadius: 12, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', background: highlight ? 'var(--accent)' : 'var(--surface-sunken)', color: highlight ? 'var(--text-on-accent)' : 'var(--text-primary)' }}>
        <span style={{ font: '700 10px/1 var(--font-sans)', letterSpacing: '.06em', textTransform: 'uppercase', opacity: highlight ? .9 : .65 }}>{weekday}</span>
        <span style={{ font: '800 20px/1.05 var(--font-display)', fontStretch: 'var(--display-stretch)' }}>{day}</span>
      </div>
      <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3 }}>
        <span style={{ display: 'flex', alignItems: 'center', gap: 6, minWidth: 0 }}>
          <span style={{ font: 'var(--type-headline)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{title}</span>
          {kind && <span style={{ flex: '0 0 auto', font: '600 11px/1 var(--font-sans)', color: 'var(--text-secondary)', padding: '3px 6px', borderRadius: 6, background: 'var(--surface-sunken)' }}>{kind}</span>}
        </span>
        {subtitle && <span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{subtitle}</span>}
      </div>
      {group && <GroupTag kind={group}>{groupName}</GroupTag>}
      {onClick && <span style={{ color: 'var(--text-tertiary)' }}><Icon name="chevron-right" size={18} /></span>}
    </div>
  );
}
