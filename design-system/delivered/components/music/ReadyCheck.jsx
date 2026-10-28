import React from 'react';
import { Icon } from '../core/Icon.jsx';
export function ReadyCheck({ ready, onToggle, label = true, size = 'md' }) {
  const h = size === 'lg' ? 56 : 44;
  return (
    <button type="button" aria-pressed={!!ready} onClick={() => onToggle && onToggle(!ready)}
      style={{ height: h, padding: label ? '0 18px 0 8px' : 0, width: label ? undefined : h, borderRadius: 999, border: 0, cursor: 'pointer', display: 'inline-flex', alignItems: 'center', gap: 10,
        background: ready ? 'var(--accent-soft)' : 'var(--surface-sunken)', color: ready ? 'var(--accent-soft-text)' : 'var(--text-primary)', font: '600 16px/1 var(--font-sans)', transition: 'background var(--dur-base)' }}>
      <span style={{ width: h - 16, height: h - 16, borderRadius: '50%', display: 'flex', alignItems: 'center', justifyContent: 'center', margin: label ? 0 : 'auto',
        background: ready ? 'var(--ready)' : 'var(--surface-card)', boxShadow: ready ? 'none' : 'inset 0 0 0 1.5px var(--linen-300)', color: '#fff',
        transform: ready ? 'scale(1)' : 'scale(.92)', transition: 'transform var(--dur-slow) var(--ease-spring), background var(--dur-base)' }}>
        {ready && <Icon name="check" size={(h - 16) * 0.55} />}
      </span>
      {label && (ready ? 'Ready' : 'Mark ready')}
    </button>
  );
}
