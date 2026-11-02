(() => {
const { NavBar, Avatar, Banner, Card, Button, ListGroup, SongRow, ProgressRing, Icon, SetHeader, DateRow, FreeSongsMeter, PlusSheet, GroupTag } = window.PraiseEverywhereDesignSystem_881344;
const avatar = go => <button onClick={() => go('settings')} style={{ border: 0, background: 'none', padding: 0, cursor: 'pointer' }}><Avatar name="Ruth Jansen" size={34} /></button>;
const songRow = (go, ready) => (id, i) => { const s = window.PE.findSong(id); return <SongRow key={id + i} index={i + 1} title={s.title} artist={s.artist} keyName={s.key} time={s.time} tempo={s.bpm} ready={!!ready[id]} onClick={() => go('song', id)} />; };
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
      <span style={{ font: '800 19px/1.2 var(--font-display)', fontStretch: 'var(--display-stretch)', color: 'var(--accent-soft-text)' }}>Play with others</span>
      <span style={{ font: 'var(--type-subhead)', color: 'var(--text-primary)' }}>Start a band or a church team, or join one with a code. Joining is always free.</span>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
        <Button size="sm" variant="secondary" icon="music-2" onClick={() => go('welcome', 'band-new')}>Start a band</Button>
        <Button size="sm" variant="secondary" icon="church" onClick={() => go('welcome', 'church-new')}>Create a church team</Button>
        <Button size="sm" variant="secondary" icon="ticket" onClick={() => go('welcome', 'join')}>Join with a code</Button>
      </div>
    </Card>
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
        <ListGroup inset={false} header="Setlists">
          <div style={{ padding: 16, display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ font: 'var(--type-headline)' }}>Open mic, Friday</span>
            <span style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>5 songs · about 20 minutes</span>
            <Button size="md" icon="play" full style={{ marginTop: 10 }} onClick={() => { window.PE.stageSet = { ids: window.PE.openMic }; go('stage'); }}>Start stage mode</Button>
          </div>
        </ListGroup>
        <PlayWithOthers go={go} />
      </div>
      <PlusSheet open={plus} onClose={() => setPlus(false)} />
    </div>
  );
}
function NextGigScreen({ go, ready, announce = true }) {
  const g = window.PE.gig, all = g.sets.flat(), left = all.filter(id => !ready[id]).length;
  const stage = () => { window.PE.stageSet = { sets: g.sets }; go('stage'); };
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
  const g = window.PE.gig, left = g.sets.flat().filter(id => !ready[id]).length;
  return (
    <div>
      <NavBar safeTop={54} eyebrow="This week" title="Lineup" trailing={avatar(go)} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16, padding: '0 16px 120px' }}>
        <ReadyCard eyebrow="Friday 6 November · 20:30 · Gig" title="The Wanderers at De Kroeg" sub={left + " songs left · you're on drums"} left={left} total={g.sets.flat().length} onStage={() => { window.PE.stageSet = { sets: g.sets }; go('stage'); }} />
        <ListGroup inset={false} header="Coming up">
          {window.PE.lineup.map((d, i) => <DateRow key={i} weekday={d.weekday} day={d.day} title={d.title} kind={d.kind} subtitle={d.sub} group={d.group} groupName={d.groupName} highlight={i === 0} onClick={() => go(d.group === 'church' ? 'church-home' : 'team', d.group)} />)}
        </ListGroup>
      </div>
    </div>
  );
}
Object.assign(window, { PracticeScreen, NextGigScreen, LineupScreen, PlayWithOthers });
})();
