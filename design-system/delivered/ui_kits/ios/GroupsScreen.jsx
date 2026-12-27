(() => {
const { NavBar, ChoiceCard, SegmentedControl, PostCard, ListGroup, ListRow, Avatar, Button, IconButton, DateRow, LeaveSheet } = window.PraiseLineupDesignSystem_3c8864;
function BandScreen({ back, onLeft, initial, startOrJoin }) {
  const [t, setT] = React.useState(initial || 'Feed');
  const [leave, setLeave] = React.useState(false);
  return (
    <div style={{ position: 'relative', height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} eyebrow="Band · 4 people" title="The Wanderers" backLabel={back ? 'Groups' : undefined} onBack={back} trailing={<>{startOrJoin && <StartOrJoin go={startOrJoin} />}{t === 'Feed' && <IconButton icon="square-pen" label="New post" variant="tinted" size={36} />}</>}>
        <div style={{ padding: '0 16px 14px' }}><SegmentedControl options={['Feed', 'Schedule', 'Members']} value={t} onChange={setT} /></div>
      </NavBar>
      <div style={{ padding: '0 16px 120px', display: 'flex', flexDirection: 'column', gap: 12 }}>
        {t === 'Feed' && <>
          <PostCard type="announcement" pinned author="Sam Mulder" role="Leader · Guitar" time="2h" body="Load-in at 19:00 on Friday. Bring the small kit." />
          <PostCard type="note" author="Lotte Smit" role="Vocals" time="Yesterday" body="New intro for Rising Sun: four bars of guitar alone, then all in." />
        </>}
        {t === 'Schedule' && <ListGroup inset={false} header="Coming up">
          <DateRow weekday="Fri" day="6" title="De Kroeg" kind="Gig" subtitle="2 sets · you: drums" group={null} highlight />
          <DateRow weekday="Tue" day="10" title="Rehearsal" kind="Rehearsal" subtitle="Studio 3 · you: drums" group={null} />
          <DateRow weekday="Sat" day="21" title="A wedding" kind="Gig" subtitle="Amersfoort · 1 set" group={null} />
        </ListGroup>}
        {t === 'Members' && <>
          <ListGroup inset={false} header="4 members" footer="Invite with a link or the code K7Q-4MD.">
            {window.PL.bandPeople.map(p => <ListRow key={p.name} title={p.name + (p.name === 'Ruth Jansen' ? ' (you)' : '')} subtitle={p.role} accessory={<Avatar name={p.name} size={32} />} />)}
          </ListGroup>
          <Button variant="plain" full style={{ color: 'var(--danger)' }} onClick={() => setLeave(true)}>Leave The Wanderers</Button>
        </>}
      </div>
      <LeaveSheet open={leave} groupName="The Wanderers" onClose={() => setLeave(false)} onLeave={() => { setLeave(false); onLeft && onLeft('band'); }} />
    </div>
  );
}
function GroupsScreen({ go, open }) {
  const M = window.PL.mode();
  return (
    <div>
      <NavBar safeTop={54} title="Groups" />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 10, padding: '0 16px 120px' }}>
        {M.groups.map(g => { const G = window.PL.GROUPS[g]; return <ChoiceCard key={g} icon={G.icon} title={G.name} subtitle={G.sub} onClick={() => open(g)} />; })}
        {!M.groups.length && <p style={{ margin: '0 4px 4px', font: 'var(--type-callout)', color: 'var(--text-secondary)' }}>You're playing on your own. Start or join a band or church team any time.</p>}
        <PlayWithOthers go={go} />
      </div>
    </div>
  );
}
Object.assign(window, { BandScreen, GroupsScreen });
})();
