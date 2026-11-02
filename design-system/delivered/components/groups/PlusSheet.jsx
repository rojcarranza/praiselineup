import React from 'react';
import { Sheet } from '../navigation/Sheet.jsx';
import { Button } from '../core/Button.jsx';
import { Icon } from '../core/Icon.jsx';
export function PlusSheet({ open, onClose, state = 'idle', onBuy, onRestore }) {
  const bought = state === 'bought';
  const items = ['Unlimited songs of your own', 'Sync and backup on iPhone and iPad', 'Group songs never count toward the 30'];
  return (
    <Sheet open={open} onClose={onClose} title="Play Skillfully Plus">
      <div style={{ display: 'flex', flexDirection: 'column', gap: 14, padding: '0 4px' }}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>{items.map(t => <span key={t} style={{ display: 'flex', gap: 10, alignItems: 'center', font: 'var(--type-body)' }}><span style={{ color: 'var(--accent)' }}><Icon name="check" size={20} /></span>{t}</span>)}</div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '14px 16px', borderRadius: 16, background: 'var(--accent-soft)', boxShadow: 'inset 0 0 0 1.5px var(--accent)' }}>
          <span style={{ font: '800 26px/1 var(--font-display)', fontStretch: 'var(--display-stretch)', color: 'var(--text-primary)' }}>$14.99</span>
          <span style={{ flex: 1, font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Once. Yours to keep, no renewals.</span>
        </div>
        {bought ? <div style={{ display: 'flex', gap: 8, alignItems: 'center', justifyContent: 'center', height: 56, borderRadius: 999, background: 'var(--surface-sunken)', font: '600 17px/1 var(--font-sans)', color: 'var(--accent)' }}><Icon name="circle-check" size={20} />Plus is yours</div>
          : <Button size="lg" full disabled={state === 'buying'} onClick={onBuy}>{state === 'buying' ? 'Buying…' : 'Buy Plus'}</Button>}
        {!bought && <Button variant="plain" full onClick={onRestore}>Restore purchase</Button>}
        {state === 'restore-none' && <span style={{ textAlign: 'center', font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>No Plus purchase found for this Apple ID.</span>}
        <span style={{ textAlign: 'center', font: 'var(--type-footnote)', color: 'var(--text-tertiary)' }}>Churches stay free. Anyone joins any group free.</span>
      </div>
    </Sheet>
  );
}
