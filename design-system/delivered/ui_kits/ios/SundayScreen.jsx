(() => {
const { NavBar, Avatar, Banner, Card, Button, ListGroup, SongRow, ProgressRing, Badge, Icon } = window.PraiseEverywhereDesignSystem_881344;
function SundayScreen({ go, ready, offline, announce, myRoles, nextMine, leader, me, back }) {
  const songs = window.PE.songs;
  const mine = songs.filter(s => ready[s.id]).length;
  const teamReady = [true, true, false, true, false];
  const M = window.PE.MODES.Church;
  return (
    <div>
      <NavBar safeTop={54} eyebrow={window.PE.MODES.Church.eyebrow} title="This Sunday" backLabel={back ? "Lineup" : undefined} onBack={back}
        trailing={<button onClick={() => go('settings')} style={{ border: 0, background: 'none', padding: 0, cursor: 'pointer' }}><Avatar name={me} size={34} /></button>} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16, padding: '0 16px 120px' }}>
        {offline && <Banner tone="offline" title="Offline">Showing the lineup saved on this iPhone.</Banner>}
        {M.solo ? null : announce ? <Banner tone="announcement" title="From Anna">{M.ann}</Banner>
          : myRoles.length ? <Banner tone="scheduled" title={"You're playing " + (M.id === 'Band' ? 'this ' : 'this ') + M.when} action={<button onClick={() => go('team', 'Schedule')} style={{ alignSelf: 'flex-start', border: 0, background: 'none', padding: '4px 0 0', color: 'var(--accent)', font: '600 14px/1 var(--font-sans)', cursor: 'pointer' }}>See schedule</button>}>{myRoles.join(' and ')} · {M.id === 'Band' ? 'soundcheck 18:30, on stage 20:30.' : 'run-through 9:15, service 10:00.'}</Banner>
          : <Banner tone="unscheduled" title={"You're not playing this " + M.when} action={<button onClick={() => go('team', 'Schedule')} style={{ alignSelf: 'flex-start', border: 0, background: 'none', padding: '4px 0 0', color: 'var(--accent)', font: '600 14px/1 var(--font-sans)', cursor: 'pointer' }}>See schedule</button>}>{nextMine ? 'Next: ' + nextMine + '. ' : ''}You can still practise the {M.id === 'Band' ? 'setlist' : 'lineup'}.</Banner>}
        <Card padding={18} style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
            <ProgressRing value={mine} total={songs.length} size={56} />
            <div style={{ flex: 1 }}>
              <div style={{ font: 'var(--type-headline)' }}>{mine === songs.length ? "You're ready for " + M.when : (songs.length - mine) + ' songs left to practise'}</div>
              <div style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>{M.solo ? 'Your practice set' : myRoles.length ? M.team + ' · you\'re on ' + myRoles.filter(r => r !== 'Leader').join(', ').toLowerCase() : M.team + ' · not playing this time'}</div>
            </div>
          </div>
          {!M.solo && <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <div style={{ display: 'flex' }}>{window.PE.people.map((p, i) => <Avatar key={p.name} name={p.name} size={30} ring ready={teamReady[i]} style={{ marginLeft: i ? -6 : 0 }} />)}</div>
            <span style={{ flex: 1, font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>3 of 5 teammates ready</span>
            {leader && <button onClick={() => go('team', 'Schedule')} style={{ border: 0, background: 'none', padding: 0, color: 'var(--accent)', font: '600 14px/1 var(--font-sans)', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 4 }}><Icon name="pencil" size={14} />Edit team</button>}
          </div>}
          <Button size="lg" icon="play" full onClick={() => { window.PE.stageSet = null; go('stage'); }}>Start stage mode</Button>
        </Card>
        <ListGroup inset={false} header="Setlist · 5 songs">
          {songs.map((s, i) => <SongRow key={s.id} index={i + 1} title={s.title} artist={s.artist} keyName={pePart() === 'Drums' ? String(s.bpm) : s.key} time={s.time} tempo={pePart() === 'Drums' ? null : s.bpm} artist={pePart() === 'Drums' ? s.feel : s.artist} ready={!!ready[s.id]} onClick={() => go('song', s.id)} />)}
        </ListGroup>
        <Card variant="tint" padding={16} style={{ display: 'flex', gap: 12 }}>
          <span style={{ color: 'var(--accent)' }}><Icon name="scroll-text" size={20} /></span>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ font: '600 15px/20px var(--font-sans)', color: 'var(--accent-soft-text)' }}>{M.noteTitle}</span>
            <span style={{ font: 'var(--type-subhead)', color: 'var(--text-primary)' }}>{M.note}</span>
          </div>
        </Card>
      </div>
    </div>
  );
}
window.SundayScreen = SundayScreen;
})();
