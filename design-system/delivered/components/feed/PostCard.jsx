import React from 'react';
import { Avatar } from '../core/Avatar.jsx';
import { Icon } from '../core/Icon.jsx';
const KIND = { announcement: { label: 'Announcement', icon: 'megaphone', fg: 'var(--warning-soft-text)' }, devotion: { label: 'Devotion', icon: 'book-open', fg: 'var(--accent)' }, prayer: { label: 'Prayer request', icon: 'hand-heart', fg: 'var(--sky-500)' }, note: { label: 'Note', icon: 'sticky-note', fg: 'var(--text-secondary)' } };
export function PostCard({ type = 'devotion', author, role, time, title, body, verse, praying = 0, prayed, onPray, expires, pinned, onMenu }) {
  const k = KIND[type];
  return (
    <article style={{ background: 'var(--surface-card)', borderRadius: 'var(--radius-card)', boxShadow: pinned ? 'inset 0 0 0 1.5px var(--dawn-300), var(--shadow-card)' : 'var(--shadow-card)', padding: 16, display: 'flex', flexDirection: 'column', gap: 12 }}>
      <header style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        <Avatar name={author} size={36} />
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ font: 'var(--type-headline)', color: 'var(--text-primary)' }}>{author}</div>
          <div style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>{[role, time].filter(Boolean).join(' · ')}</div>
        </div>
        {onMenu !== null && <button type="button" aria-label="More" onClick={onMenu} style={{ border: 0, background: 'none', color: 'var(--text-tertiary)', cursor: 'pointer', padding: 4, display: 'flex' }}><Icon name="ellipsis" size={20} /></button>}
      </header>
      <div style={{ display: 'flex', alignItems: 'center', gap: 6, font: 'var(--type-overline)', letterSpacing: 'var(--tracking-overline)', textTransform: 'uppercase', color: k.fg }}>
        <Icon name={pinned ? 'pin' : k.icon} size={14} />{pinned ? 'Pinned · ' + k.label : k.label}
      </div>
      {title && <div style={{ font: 'var(--type-display-s)', color: 'var(--text-primary)' }}>{title}</div>}
      {verse && <blockquote style={{ margin: 0, font: 'italic 400 18px/1.4 var(--font-serif)', color: 'var(--text-primary)' }}>{verse}</blockquote>}
      {body && <p style={{ margin: 0, font: 'var(--type-body)', color: 'var(--text-primary)', textWrap: 'pretty' }}>{body}</p>}
      {(type === 'prayer' || onPray) && <footer style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        <button type="button" aria-pressed={!!prayed} onClick={onPray} style={{ height: 34, padding: '0 14px', border: 0, borderRadius: 999, cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 6,
          background: prayed ? 'var(--accent-soft)' : 'var(--surface-sunken)', color: prayed ? 'var(--accent-soft-text)' : 'var(--text-primary)', font: '600 14px/1 var(--font-sans)' }}>
          <Icon name="hand-heart" size={16} />{prayed ? 'Praying' : 'Pray'}{praying ? ' · ' + praying : ''}
        </button>
        {expires && <span style={{ font: 'var(--type-footnote)', color: 'var(--text-tertiary)', marginLeft: 'auto' }}>{expires}</span>}
      </footer>}
    </article>
  );
}
