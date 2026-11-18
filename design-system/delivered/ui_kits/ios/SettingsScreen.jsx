(() => {
const { NavBar, ListGroup, ListRow, Switch, SegmentedControl, PlusSheet, Icon } = window.PraiseLineupDesignSystem_3c8864;
// My part: seven icon tiles. Each part opens one of the three screens (chords, drums, lyrics). Song leader also names what the leader holds.
const PARTS = [
  { id: 'Guitar', icon: 'guitar', screen: 'Chords' }, { id: 'Piano or keys', icon: 'piano', screen: 'Chords' }, { id: 'Ukulele', icon: 'ukulele', screen: 'Chords' },
  { id: 'Bass', icon: 'bass', screen: 'Chords' }, { id: 'Drums', icon: 'drum', screen: 'Drums' }, { id: 'Vocals', icon: 'mic-vocal', screen: 'Vocals' },
  { id: 'Song leader', icon: 'flag', screen: null }
];
const HOLDS = [['Guitar', 'Chords'], ['Keys', 'Chords'], ['Drums', 'Drums'], ['Voice', 'Vocals']];
const SCREEN_LINE = { Chords: 'Chords over lyrics, with Key, Capo and Click.', Drums: 'Tempo first, lyrics only.', Vocals: 'Lyrics only, bigger text.' };
const TILE_FOR_SCREEN = { Chords: 'Guitar', Drums: 'Drums', Vocals: 'Vocals' };
const screenOf = (pt, h) => pt === 'Song leader' ? HOLDS.find(x => x[0] === h)[1] : PARTS.find(x => x.id === pt).screen;
function PartTiles({ church }) {
  const saved = window.PL.partTile;
  const start = saved && screenOf(saved.part, saved.holds) === plPart() ? saved : { part: TILE_FOR_SCREEN[plPart()], holds: 'Guitar' };
  const [part, setPart] = React.useState(start.part);
  const [holds, setHolds] = React.useState(start.holds);
  const parts = PARTS.filter(p => p.id !== 'Song leader' || church || part === 'Song leader');
  const screen = screenOf(part, holds);
  const apply = (pt, h) => { window.PL.partTile = { part: pt, holds: h }; window.PL.setPart && window.PL.setPart(screenOf(pt, h)); };
  return (
    <div style={{ padding: 12, display: 'flex', flexDirection: 'column', gap: 12 }}>
      <div role="radiogroup" aria-label="My part" style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: 8 }}>
        {parts.map(p => { const on = p.id === part; return (
          <button key={p.id} type="button" role="radio" aria-checked={on} onClick={() => { setPart(p.id); apply(p.id, holds); }}
            style={{ minHeight: 76, padding: '10px 4px 8px', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 6, borderRadius: 'var(--radius-md)', cursor: 'pointer',
              border: on ? '2px solid var(--accent, var(--green-600))' : '1px solid var(--border-subtle, rgba(0,0,0,.12))', background: on ? 'var(--accent-tint, rgba(46,125,50,.10))' : 'transparent', color: 'var(--text-primary)', font: '600 12px/15px var(--font-sans)', textAlign: 'center' }}>
            <Icon name={p.icon} size={26} />
            <span>{p.id}</span>
          </button>); })}
      </div>
      {part === 'Song leader' && (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
          <span style={{ font: 'var(--type-footnote)', fontWeight: 500, color: 'var(--text-secondary)' }}>What do you hold when you lead?</span>
          <SegmentedControl size="sm" options={HOLDS.map(h => h[0])} value={holds} onChange={v => { setHolds(v); apply('Song leader', v); }} />
        </div>)}
      <div style={{ font: 'var(--type-footnote)', color: 'var(--text-tertiary)' }}>{part === 'Song leader' ? 'Song leader with ' + holds.toLowerCase() : part}: {SCREEN_LINE[screen]}</div>
    </div>
  );
}
function SettingsScreen({ back, theme, setTheme, go }) {
  const [plusOpen, setPlusOpen] = React.useState(false);
  const [cal, setCal] = React.useState(true);
  const M = window.PL.mode();
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} title="Settings" backLabel={M.tab} onBack={back} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 22, paddingBottom: 60 }}>
        {M.solo ? <ListGroup footer="Just me works without an account. Sign in to join a group or buy Plus."><ListRow icon="user" iconBg="var(--linen-500)" title="Not signed in" subtitle="Sign in with Apple" accessory="chevron" /></ListGroup> : <ListGroup><ListRow title={M.me || 'Anna Visser'} subtitle={M.groups.map(g => window.PL.GROUPS[g].name).join(' · ')} accessory="chevron" /></ListGroup>}
        <ListGroup header="Plus" footer="One purchase of $14.99. No subscriptions."><ListRow icon="sparkles" iconBg="var(--shout-500)" title="Praise Lineup Plus" detail="8 of 30 songs" accessory="chevron" onClick={() => setPlusOpen(true)} /></ListGroup>
        <ListGroup header="Groups" footer="Add a band or church team any time. Joining is always free.">
          {M.groups.map(g => <ListRow key={g} icon={window.PL.GROUPS[g].icon} iconBg={g === 'band' ? 'var(--dawn-500)' : 'var(--green-600)'} title={window.PL.GROUPS[g].name} subtitle={window.PL.GROUPS[g].sub} accessory="chevron" />)}
          <ListRow icon="plus" iconBg="var(--linen-500)" title="Start or join a group" accessory="chevron" />
        </ListGroup>
        <ListGroup header="My part" footer="Sets what song screens and stage mode show you. Song leader shows only in church groups.">
          <PartTiles church={M.groups.includes('church')} />
        </ListGroup>
        <ListGroup header="Appearance" footer="Stage mode stays dark unless you choose light.">
          <div style={{ padding: '12px 16px' }}><SegmentedControl size="sm" options={['Automatic', 'Light', 'Dark']} value={theme} onChange={setTheme} /></div>
          <ListRow icon="presentation" iconBg="var(--night-600)" title="Stage mode" detail="Dark" accessory="chevron" />
          <ListRow icon="type" title="Smallest text size" detail="14 pt" accessory="chevron" />
        </ListGroup>
        <ListGroup header={M.settingsHead}>
          <ListRow icon="moon-star" iconBg="var(--sky-500)" title="Stage Focus setup" accessory="chevron" />
          <ListRow icon="calendar" iconBg="var(--dawn-500)" title={'Add my ' + M.events + ' to Calendar'} accessory={<Switch checked={cal} onChange={setCal} />} />
          <ListRow icon="bell" iconBg="var(--red-500)" title="Notifications" accessory="chevron" />
        </ListGroup>
        <ListGroup header={M.solo ? 'Account' : M.id}>
          {!M.solo && <ListRow title={'Hand the ' + M.groupWord + ' to another member'} accessory="chevron" />}
          <ListRow title="Contact and privacy" accessory="chevron" />
          <ListRow title="Delete my account" destructive />
        </ListGroup>
      </div>
      <PlusSheet open={plusOpen} onClose={() => setPlusOpen(false)} />
    </div>
  );
}
window.SettingsScreen = SettingsScreen;
})();
