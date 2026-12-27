(() => {
const { NavBar, SegmentedControl, PostCard, IconButton, ListGroup, ListRow, Avatar, Badge, Sheet, TextField, Switch, Button, LeaveSheet } = window.PraiseLineupDesignSystem_3c8864;
function TeamScreen({ initial, schedule, setSchedule, me, leader, back, onLeft, startOrJoin }) {
  const [leave, setLeave] = React.useState(false);
  const [t, setT] = React.useState(initial || 'Feed');
  const [prayed, setPrayed] = React.useState(false);
  const [compose, setCompose] = React.useState(false);
  const [kind, setKind] = React.useState('Prayer');
  return (
    <div style={{ position: 'relative', height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} eyebrow="Riverside Church" title="Sunday band" backLabel={back ? 'Groups' : undefined} onBack={back} trailing={<>{startOrJoin && <StartOrJoin go={startOrJoin} />}{t === 'Feed' && <IconButton icon="square-pen" label="New post" variant="tinted" size={36} onClick={() => setCompose(true)} />}</>}>
        <div style={{ padding: '0 16px 14px' }}><SegmentedControl options={['Feed', 'Schedule', 'Members']} value={t} onChange={setT} /></div>
      </NavBar>
      <div style={{ padding: '0 16px 120px', display: 'flex', flexDirection: 'column', gap: 12 }}>
        {t === 'Feed' && <>
          <PostCard type="announcement" pinned author="Anna Visser" role="Leader" time="1h" body="Run-through at 9:15 on Sunday. Ruth, the click is on in-ears this week." />
          <PostCard type="prayer" author="Esther de Vries" role="Vocals" time="3h" body="Please pray for my mum's surgery on Thursday." praying={prayed ? 6 : 5} prayed={prayed} onPray={() => setPrayed(!prayed)} expires="Expires 26 Nov" />
          <PostCard type="devotion" author="Daniel Bakker" role="Keys" time="Yesterday" verse="“Behold, I am making all things new.” Revelation 21:5" body="A thought for this week as we learn Be Thou My Vision together." onMenu={() => {}} />
          {window.PL.modeName === 'Church' && <p style={{ margin: '8px 16px 0', textAlign: 'center', font: 'var(--type-scripture)', fontSize: 16, color: 'var(--text-secondary)' }}>“Sing to him a new song; play skillfully, and shout for joy.” Psalm 33:3</p>}
        </>}
        {t === 'Schedule' && <ScheduleView schedule={schedule} setSchedule={setSchedule} me={me} leader={leader} />}
        {t === 'Members' && <ListGroup inset={false} header="5 members" footer="Invite with a link or the code RVS-4K2.">
          {window.PL.people.map(p => <ListRow key={p.name} title={p.name} subtitle={p.role} accessory={<Avatar name={p.name} size={32} />} />)}
        </ListGroup>}
        {t === 'Members' && <Button variant="plain" full style={{ color: 'var(--danger)' }} onClick={() => setLeave(true)}>Leave Riverside Church</Button>}
      </div>
      <Sheet open={compose} title="New post" onClose={() => setCompose(false)} footer={<Button full onClick={() => setCompose(false)}>Post to Sunday band</Button>}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
          <SegmentedControl options={leader ? ['Prayer', 'Devotion', 'Announcement'] : ['Prayer', 'Devotion']} value={kind} onChange={setKind} />
          <TextField multiline rows={4} placeholder={kind === 'Prayer' ? 'What can the team pray for?' : 'Share with your team'} />
          {kind === 'Prayer' && <ListGroup inset={false}><ListRow title="Keep after 30 days" subtitle="Prayer requests expire by default" accessory={<Switch checked={false} />} /></ListGroup>}
        </div>
      </Sheet>
      <LeaveSheet open={leave} groupName="Riverside Church" onlyLeader={leader} onClose={() => setLeave(false)} onLeave={() => { setLeave(false); onLeft && onLeft('church'); }} onHandOver={() => setLeave(false)} />
    </div>
  );
}
window.TeamScreen = TeamScreen;
})();
