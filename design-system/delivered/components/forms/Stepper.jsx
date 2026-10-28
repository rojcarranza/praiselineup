import React from 'react';
import { Icon } from '../core/Icon.jsx';
function Btn({ icon, onClick, disabled, label, size }) {
  return <button type="button" aria-label={label} onClick={onClick} disabled={disabled}
    style={{ width: size, height: size, borderRadius: '50%', border: 0, background: 'var(--surface-sunken)', color: 'var(--text-primary)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', opacity: disabled ? 0.35 : 1, padding: 0 }}>
    <Icon name={icon} size={size * 0.45} /></button>;
}
export function Stepper({ value, unit, caption, onDecrement, onIncrement, min, max, size = 36 }) {
  return (
    <div style={{ display: 'inline-flex', alignItems: 'center', gap: 10 }}>
      <Btn icon="minus" label="Decrease" size={size} onClick={onDecrement} disabled={min != null && value <= min} />
      <div style={{ minWidth: 56, textAlign: 'center', display: 'flex', flexDirection: 'column', gap: 2 }}>
        <span style={{ font: '600 22px/1 var(--font-sans)', fontVariantNumeric: 'tabular-nums', color: 'var(--text-primary)' }}>{value}{unit && <span style={{ font: '500 12px/1 var(--font-sans)', color: 'var(--text-secondary)', marginLeft: 3 }}>{unit}</span>}</span>
        {caption && <span style={{ font: 'var(--type-caption2)', color: 'var(--text-tertiary)' }}>{caption}</span>}
      </div>
      <Btn icon="plus" label="Increase" size={size} onClick={onIncrement} disabled={max != null && value >= max} />
    </div>
  );
}
