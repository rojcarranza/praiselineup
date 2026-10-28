(() => {
const { Card, Avatar, Badge, Button, Icon, Sheet } = window.PraiseEverywhereDesignSystem_881344;
function RoleRow({ role, person, me, onClick, last }) {
  const mine = person && person === me;
  return (
    <div onClick={onClick} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '9px 12px', borderRadius: 12, background: mine ? 'var(--accent-soft)' : 'transparent', cursor: onClick ? 'pointer' : undefined }}>
      <span style={{ width: 28, height: 28, borderRadius: 8, background: mine ? 'var(--accent)' : 'var(--surface-sunken)', color: mine ? 'var(--text-on-accent)' : 'var(--text-secondary)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name={role.icon} size={15} /></span>
      <span style={{ flex: 1, font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>{role.id}</span>
      {person ? <span style={{ display: 'flex', alignItems: 'center', gap: 8, font: '600 15px/20px var(--font-sans)', color: mine ? 'var(--accent-soft-text)' : 'var(--text-primary)' }}>{mine ? 'You' : person.split(' ')[0]}<Avatar name={person} size={24} /></span>
        : <span style={{ font: '600 14px/20px var(--font-sans)', color: 'var(--warning-soft-text)' }}>Unassigned</span>}
      {onClick && <Icon name="chevron-down" size={16} color="var(--text-tertiary)" />}
    </div>
  );
}
function EditSheet({ service, onClose, onSave }) {
  const PE = window.PE;
  const [assign, setAssign] = React.useState(service ? service.assign : {});
  const [open, setOpen] = React.useState(null);
  React.useEffect(() => { if (service) { setAssign(service.assign); setOpen(null); } }, [service && service.id]);
  const people = PE.people.map(p => p.name).concat(PE.extra);
  return (
    <Sheet open={!!service} detent="large" title={service ? service.long : ''} onClose={onClose}
      footer={<div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}><Button full onClick={() => onSave(assign)}>Save and notify team</Button><span style={{ font: 'var(--type-caption)', color: 'var(--text-tertiary)', textAlign: 'center' }}>Changes show in each member's calendar the next time their app syncs.</span></div>}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
        {PE.roles.map(r => (
          <div key={r.id}>
            <RoleRow role={r} person={assign[r.id]} onClick={() => setOpen(open === r.id ? null : r.id)} />
            {open === r.id && <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, padding: '6px 12px 12px 52px' }}>
              {people.concat([null]).map(p => {
                const on = assign[r.id] === p;
                return <button key={p || 'none'} type="button" onClick={() => { setAssign({ ...assign, [r.id]: p }); setOpen(null); }}
                  style={{ height: 32, padding: p ? '0 12px 0 4px' : '0 12px', border: 0, borderRadius: 999, cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 6, font: '600 13px/1 var(--font-sans)',
                    background: on ? 'var(--accent)' : 'var(--surface-sunken)', color: on ? 'var(--text-on-accent)' : 'var(--text-primary)' }}>
                  {p && <Avatar name={p} size={24} />}{p ? p.split(' ')[0] : 'Unassigned'}</button>;
              })}
            </div>}
          </div>
        ))}
      </div>
    </Sheet>
  );
}
function ScheduleView({ schedule, setSchedule, me, leader }) {
  const PE = window.PE;
  const [editing, setEditing] = React.useState(null);
  const mineCount = schedule.filter(s => Object.values(s.assign).includes(me)).length;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '0 4px' }}>
        <span style={{ flex: 1, font: '600 13px/18px var(--font-sans)', color: 'var(--text-secondary)' }}>November · you serve {mineCount} of {schedule.length}</span>
        {leader && <Button size="sm" variant="tinted" icon="plus">Add service</Button>}
      </div>
      {schedule.map(s => {
        const mine = Object.entries(s.assign).filter(([, p]) => p === me).map(([r]) => r);
        const gaps = PE.roles.filter(r => !s.assign[r.id]).length;
        return (
          <Card key={s.id} padding={14} style={{ display: 'flex', flexDirection: 'column', gap: 8, boxShadow: mine.length ? 'inset 0 0 0 1.5px var(--accent), var(--shadow-card)' : undefined }}>
            <div style={{ display: 'flex', alignItems: 'flex-start', gap: 10, padding: '2px 4px 4px' }}>
              <div style={{ flex: 1 }}>
                <div style={{ font: 'var(--type-display-s)', color: 'var(--text-primary)' }}>{s.date}</div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 6 }}>
                  <Badge icon="clock">{s.time}</Badge>
                  {s.lineup === 'Published' && <Badge tone="accent" icon="list-music">Lineup published</Badge>}
                  {s.lineup === 'Draft' && <Badge tone="warning">Lineup draft</Badge>}
                  {!s.lineup && <Badge>No lineup yet</Badge>}
                  {gaps > 0 && <Badge tone="warning" icon="user-round-x">{gaps} open</Badge>}
                </div>
              </div>
              {leader ? <Button size="sm" variant="secondary" icon="pencil" onClick={() => setEditing(s)}>Edit</Button>
                : mine.length ? <Badge tone="solid" icon="check">You're on</Badge> : null}
            </div>
            <div style={{ display: 'flex', flexDirection: 'column' }}>{PE.roles.map(r => <RoleRow key={r.id} role={r} person={s.assign[r.id]} me={me} />)}</div>
            {!leader && mine.length > 0 && <Button size="sm" variant="plain" style={{ alignSelf: 'center' }}>Can't make it? Tell Anna</Button>}
          </Card>
        );
      })}
      <EditSheet service={editing} onClose={() => setEditing(null)} onSave={a => { setSchedule(schedule.map(x => x.id === editing.id ? { ...x, assign: a } : x)); setEditing(null); }} />
    </div>
  );
}
window.ScheduleView = ScheduleView;
})();
