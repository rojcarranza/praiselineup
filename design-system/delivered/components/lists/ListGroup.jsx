import React from 'react';
export function ListGroup({ header, footer, children, inset = true }) {
  const items = React.Children.toArray(children).filter(Boolean);
  return (
    <section style={{ display: 'flex', flexDirection: 'column', gap: 6, margin: inset ? '0 var(--screen-margin)' : 0 }}>
      {header && <div style={{ padding: '0 16px', font: '600 13px/18px var(--font-sans)', color: 'var(--text-secondary)' }}>{header}</div>}
      <div style={{ background: 'var(--surface-card)', borderRadius: 'var(--radius-lg)', overflow: 'hidden', boxShadow: 'var(--shadow-xs)' }}>
        {items.map((c, i) => React.isValidElement(c) ? React.cloneElement(c, { last: i === items.length - 1 }) : c)}
      </div>
      {footer && <div style={{ padding: '0 16px', font: 'var(--type-footnote)', color: 'var(--text-tertiary)' }}>{footer}</div>}
    </section>
  );
}
