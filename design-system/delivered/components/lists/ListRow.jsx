import React from 'react';
import { Icon } from '../core/Icon.jsx';
export function ListRow({ icon, iconBg = 'var(--accent)', title, subtitle, detail, accessory, onClick, destructive, last, children }) {
  const [pressed, setPressed] = React.useState(false);
  let acc = accessory;
  if (accessory === 'chevron') acc = <Icon name="chevron-right" size={18} color="var(--text-tertiary)" />;
  if (accessory === 'check') acc = <Icon name="check" size={20} color="var(--accent)" />;
  return (
    <div onClick={onClick} onPointerDown={onClick ? () => setPressed(true) : undefined} onPointerUp={() => setPressed(false)} onPointerLeave={() => setPressed(false)}
      style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 12, minHeight: 'var(--row-height)', padding: '8px 16px', cursor: onClick ? 'pointer' : undefined,
        background: pressed ? 'var(--surface-sunken)' : 'transparent', transition: 'background var(--dur-fast)' }}>
      {icon && <span style={{ width: 30, height: 30, borderRadius: 8, background: iconBg, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name={icon} size={17} /></span>}
      <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
        <span style={{ font: 'var(--type-body)', color: destructive ? 'var(--danger)' : 'var(--text-primary)' }}>{title}</span>
        {subtitle && <span style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>{subtitle}</span>}
        {children}
      </div>
      {detail && <span style={{ font: 'var(--type-body)', color: 'var(--text-secondary)', whiteSpace: 'nowrap' }}>{detail}</span>}
      {acc}
      {!last && <span style={{ position: 'absolute', right: 0, bottom: 0, left: icon ? 58 : 16, height: 0.5, background: 'var(--separator)' }} />}
    </div>
  );
}
