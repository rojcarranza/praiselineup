import React from 'react';
import { Icon } from '../core/Icon.jsx';
export function NavBar({ title, eyebrow, large = true, backLabel, onBack, leading, trailing, safeTop = 0, children }) {
  const back = onBack && (
    <button type="button" onClick={onBack} style={{ display: 'flex', alignItems: 'center', gap: 2, border: 0, background: 'none', padding: '0 8px 0 0', height: 44, color: 'var(--accent)', font: 'var(--type-body)', cursor: 'pointer' }}>
      <Icon name="chevron-left" size={24} />{backLabel}
    </button>
  );
  return (
    <header style={{ paddingTop: safeTop, display: 'flex', flexDirection: 'column' }}>
      <div style={{ height: 'var(--navbar-height)', display: 'flex', alignItems: 'center', gap: 8, padding: '0 12px' }}>
        <div style={{ flex: 1, display: 'flex', alignItems: 'center', gap: 8 }}>{back}{leading}</div>
        {!large && <div style={{ font: 'var(--type-headline)', color: 'var(--text-primary)', textAlign: 'center', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '55%' }}>{title}</div>}
        <div style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'flex-end', gap: 8 }}>{trailing}</div>
      </div>
      {large && (
        <div style={{ padding: '2px var(--screen-margin) 10px', display: 'flex', flexDirection: 'column', gap: 2 }}>
          {eyebrow && <span style={{ font: 'var(--type-overline)', letterSpacing: 'var(--tracking-overline)', textTransform: 'uppercase', color: 'var(--accent)' }}>{eyebrow}</span>}
          <h1 style={{ margin: 0, font: 'var(--type-display-l)', letterSpacing: 'var(--tracking-display)', color: 'var(--text-primary)' }}>{title}</h1>
        </div>
      )}
      {children}
    </header>
  );
}
