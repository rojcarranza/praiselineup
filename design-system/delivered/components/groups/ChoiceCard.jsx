import React from 'react';
import { Icon } from '../core/Icon.jsx';
export function ChoiceCard({ icon, title, subtitle, selected, onClick, accessory = 'chevron' }) {
  const [pressed, setPressed] = React.useState(false);
  return (
    <button type="button" onClick={onClick} aria-pressed={selected}
      onPointerDown={() => setPressed(true)} onPointerUp={() => setPressed(false)} onPointerLeave={() => setPressed(false)}
      style={{ width: '100%', display: 'flex', alignItems: 'center', gap: 14, padding: 16, border: 0, borderRadius: 20, cursor: 'pointer', textAlign: 'left', color: 'var(--text-primary)',
        background: selected ? 'var(--accent-soft)' : 'var(--surface-card)', boxShadow: selected ? 'inset 0 0 0 2px var(--accent)' : 'var(--shadow-card)', transform: pressed ? 'scale(.985)' : 'none', transition: 'transform 120ms var(--ease-out)' }}>
      <span style={{ flex: '0 0 48px', height: 48, borderRadius: 14, display: 'flex', alignItems: 'center', justifyContent: 'center', background: selected ? 'var(--accent)' : 'var(--accent-soft)', color: selected ? 'var(--text-on-accent)' : 'var(--accent)' }}><Icon name={icon} size={24} /></span>
      <span style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3 }}>
        <span style={{ font: '700 19px/1.2 var(--font-display)', fontStretch: 'var(--display-stretch)', letterSpacing: '-.01em' }}>{title}</span>
        {subtitle && <span style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{subtitle}</span>}
      </span>
      {accessory === 'chevron' ? <span style={{ color: 'var(--text-tertiary)' }}><Icon name="chevron-right" size={20} /></span> : accessory === 'radio' ? <span style={{ color: selected ? 'var(--accent)' : 'var(--border-strong)' }}><Icon name={selected ? 'circle-check' : 'circle'} size={24} /></span> : accessory}
    </button>
  );
}
