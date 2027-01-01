import React from 'react';
import { Icon } from '../core/Icon.jsx';
export function TabBar({ tabs, active, onChange, style }) {
  return (
    <nav style={{ display: 'flex', alignItems: 'center', gap: 2, padding: 4, height: 62, borderRadius: 'var(--radius-pill)', background: 'var(--surface-glass)',
      backdropFilter: 'var(--blur-glass)', WebkitBackdropFilter: 'var(--blur-glass)', boxShadow: 'var(--shadow-raised), inset 0 0 0 0.5px var(--border-subtle)', ...style }}>
      {tabs.map(t => {
        const on = t.id === active;
        return (
          <button key={t.id} type="button" onClick={() => onChange && onChange(t.id)} aria-current={on ? 'page' : undefined}
            style={{ flex: 1, height: 54, border: 0, borderRadius: 'var(--radius-pill)', cursor: 'pointer', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 3,
              background: on ? 'var(--accent-soft)' : 'transparent', color: on ? 'var(--accent)' : 'var(--text-primary)', transition: 'background var(--dur-base) var(--ease-out)', position: 'relative' }}>
            <Icon name={t.icon} size={23} />
            <span style={{ font: '600 10px/1 var(--font-sans)' }}>{t.label}</span>
            {t.badge ? <span style={{ position: 'absolute', top: 5, left: '56%', minWidth: 16, height: 16, padding: '0 4px', borderRadius: 8, background: 'var(--red-500)', color: '#fff', font: '700 10px/16px var(--font-sans)' }}>{t.badge}</span> : null}
          </button>
        );
      })}
    </nav>
  );
}
