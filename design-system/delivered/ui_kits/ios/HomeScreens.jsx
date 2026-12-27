(() => {
const { NavBar, Avatar, Banner, Card, Button, ListGroup, SongRow, ProgressRing, Icon, SetHeader, DateRow, FreeSongsMeter, PlusSheet, GroupTag, IconButton, Sheet, ChoiceCard } = window.PraiseLineupDesignSystem_3c8864;
const avatar = go => <button onClick={() => go('settings')} style={{ border: 0, background: 'none', padding: 0, cursor: 'pointer' }}><Avatar name="Ruth Jansen" size={34} /></button>;
const songRow = (go, ready) => (id, i) => { const s = window.PL.findSong(id); return <SongRow key={id + i} index={i + 1} title={s.title} artist={s.artist} keyName={s.key} time={s.time} tempo={s.bpm} ready={!!ready[id]} onClick={() => go('song', id)} />; };
function ReadyCard({ title, sub, left, total, people, peopleLine, onStage, eyebrow }) {
  return (
    <Card padding={18} style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
      {eyebrow && <span style={{ font: 'var(--type-overline)', letterSpacing: 'var(--tracking-overline)', textTransform: 'uppercase', color: 'var(--accent)' }}>{eyebrow}</span>}
      <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
        <ProgressRing value={total - left} total={total} size={56} />
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ font: 'var(--type-headline)' }}>{title}</div>
          <div style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>{sub}</div>
        </div>
      </div>
      {people && <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        <div style={{ display: 'flex' }}>{people.map(([n, r], i) => <Avatar key={n} name={n} size={30} ring ready={r} style={{ marginLeft: i ? -6 : 0 }} />)}</div>
        <span style={{ flex: 1, font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>{peopleLine}</span>
      </div>}
      <Button size="lg" icon="play" full onClick={onStage}>Start stage mode</Button>
    </Card>
  );
}
function PlayWithOthers({ go }) {
  return (
    <Card variant="tint" padding={16} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
      <span style={{ font: '700 19px/1.2 var(--font-sans)', color: 'var(--accent-soft-text)' }}>Play with others</span>
      <span style={{ font: 'var(--type-subhead)', color: 'var(--text-primary)' }}>Start a band or a church team, or join one with a code. Joining is always free.</span>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
        <Button size="sm" variant="secondary" icon="music-2" onClick={() => go('welcome', 'band-new')}>Start a band</Button>
        <Button size="sm" variant="secondary" icon="church" onClick={() => go('welcome', 'church-new')}>Create a church team</Button>
        <Button size="sm" variant="secondary" icon="ticket" onClick={() => go('welcome', 'join')}>Join with a code</Button>
      </div>
    </Card>
  );
}
// A person in one group has no Groups list to hold PlayWithOthers, so the group's page carries this button in its title bar, on Feed, Schedule and Members.
function StartOrJoin({ go }) {
  const [open, setOpen] = React.useState(false);
  const [kind, setKind] = React.useState(false);
  const row = { display: 'flex', alignItems: 'center', gap: 12, width: '100%', minHeight: 44, padding: '0 16px', border: 0, background: 'none', cursor: 'pointer', textAlign: 'left', whiteSpace: 'nowrap', font: 'var(--type-body)', color: 'var(--text-primary)' };
  return (
    <span style={{ position: 'relative', display: 'inline-flex' }}>
      <IconButton icon="plus" label="Start or join a group" variant="tinted" size={36} onClick={() => setOpen(!open)} />
      {open && <div role="menu" style={{ position: 'absolute', top: 44, right: 0, zIndex: 60, padding: '6px 0', borderRadius: 'var(--radius-card)', background: 'var(--surface-card)', boxShadow: 'var(--shadow-raised)' }}>
        <button type="button" role="menuitem" style={row} onClick={() => { setOpen(false); setKind(true); }}><Icon name="users" size={18} />Start a group</button>
        <button type="button" role="menuitem" style={row} onClick={() => go('welcome', 'join')}><Icon name="ticket" size={18} />Join with a code</button>
      </div>}
      {kind && ReactDOM.createPortal(<Sheet open title="Start a group" onClose={() => setKind(false)}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          <ChoiceCard icon="users" title="With my band" subtitle="Shared songs, setlists and a feed for notes." onClick={() => go('welcome', 'band-new')} />
          <ChoiceCard icon="church" title="With my church team" subtitle="Sunday setlists, the rota and the team feed." onClick={() => go('welcome', 'church-new')} />
        </div>
      </Sheet>, document.querySelector('[data-kit-screen]') || document.body)}
    </span>
  );
}
function PracticeScreen({ go, ready }) {
  const [plus, setPlus] = React.useState(false);
  return (
    <div style={{ position: 'relative', minHeight: '100%' }}>
      <NavBar safeTop={54} eyebrow="Your songs" title="Practice" trailing={avatar(go)} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16, padding: '0 16px 120px' }}>
        <Card padding={16}><FreeSongsMeter used={8} onPlus={() => setPlus(true)} /></Card>
        <ListGroup inset={false} header="Keep practising">{['wayfaring', 'scarborough', 'grace'].map(songRow(go, ready))}</ListGroup>
        <ListGroup inset={false} header="Lineups">
          <div style={{ padding: 16, display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ font: 'var(--type-headline)' }}>Open mic, Friday</span>
            <span style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>5 songs · about 20 minutes</span>
            <Button size="md" icon="play" full style={{ marginTop: 10 }} onClick={() => { window.PL.stageSet = { ids: window.PL.openMic }; go('stage'); }}>Start stage mode</Button>
          </div>
        </ListGroup>
        <PlayWithOthers go={go} />
      </div>
      <PlusSheet open={plus} onClose={() => setPlus(false)} />
    </div>
  );
}
function NextGigScreen({ go, ready, announce = true }) {
  const g = window.PL.gig, all = g.sets.flat(), left = all.filter(id => !ready[id]).length;
  const stage = () => { window.PL.stageSet = { sets: g.sets }; go('stage'); };
  return (
    <div>
      <NavBar safeTop={54} eyebrow={g.eyebrow} title="Next gig" trailing={avatar(go)} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16, padding: '0 16px 120px' }}>
        {announce && <Banner tone="announcement" title="From Sam">{g.ann}</Banner>}
        <ReadyCard title={left + ' songs left to practise'} sub="The Wanderers · you're on drums" left={left} total={all.length} people={[['Sam Mulder', true], ['Lotte Smit', true], ['Bram de Wit', false], ['Ruth Jansen', false]]} peopleLine="2 of 4 ready" onStage={stage} />
        {g.sets.map((set, si) => <div key={si} style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
          <SetHeader set={si + 1} count={set.length} duration={si ? 'about 20 min' : 'about 25 min'} />
          <ListGroup inset={false}>{set.map(songRow(go, ready))}</ListGroup>
        </div>)}
      </div>
    </div>
  );
}
function LineupScreen({ go, ready }) {
  const g = window.PL.gig, left = g.sets.flat().filter(id => !ready[id]).length;
  return (
    <div>
      <NavBar safeTop={54} eyebrow="This week" title="Home" trailing={avatar(go)} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16, padding: '0 16px 120px' }}>
        <ReadyCard eyebrow="Friday 6 November · 20:30 · Gig" title="The Wanderers at De Kroeg" sub={left + " songs left · you're on drums"} left={left} total={g.sets.flat().length} onStage={() => { window.PL.stageSet = { sets: g.sets }; go('stage'); }} />
        <ListGroup inset={false} header="Coming up">
          {window.PL.lineup.map((d, i) => <DateRow key={i} weekday={d.weekday} day={d.day} title={d.title} kind={d.kind} subtitle={d.sub} group={d.group} groupName={d.groupName} highlight={i === 0} onClick={() => go(d.group === 'church' ? 'church-home' : 'team', d.group)} />)}
        </ListGroup>
      </div>
    </div>
  );
}
Object.assign(window, { PracticeScreen, NextGigScreen, LineupScreen, PlayWithOthers, StartOrJoin });
})();
