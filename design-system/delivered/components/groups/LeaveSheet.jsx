import React from 'react';
import { Sheet } from '../navigation/Sheet.jsx';
import { Button } from '../core/Button.jsx';
import { Icon } from '../core/Icon.jsx';
export function LeaveSheet({ open, onClose, groupName = 'the group', onlyLeader, onLeave, onHandOver }) {
  const items = onlyLeader ? ['You are the only leader.', 'Hand the group to another member first, then leave.'] : ['Your own songs stay yours.', 'Songs you added stay with the group, as its copies.', "Its songs, dates and feed leave this phone."];
  return (
    <Sheet open={open} onClose={onClose} title={'Leave ' + groupName + '?'}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 14, padding: '0 4px' }}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>{items.map(t => <span key={t} style={{ display: 'flex', gap: 10, alignItems: 'flex-start', font: 'var(--type-body)' }}><span style={{ color: 'var(--text-tertiary)', paddingTop: 1 }}><Icon name="dot" size={20} /></span>{t}</span>)}</div>
        {onlyLeader ? <Button size="lg" full onClick={onHandOver}>Hand over first</Button> : <Button size="lg" variant="destructive" full onClick={onLeave}>Leave</Button>}
        <span style={{ textAlign: 'center', font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Join again any time with a new code.</span>
      </div>
    </Sheet>
  );
}
