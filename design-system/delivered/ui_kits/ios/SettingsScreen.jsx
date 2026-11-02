(() => {
const { NavBar, ListGroup, ListRow, Switch, SegmentedControl, PlusSheet } = window.PraiseEverywhereDesignSystem_881344;
function SettingsScreen({ back, theme, setTheme, go }) {
  const [plusOpen, setPlusOpen] = React.useState(false);
  const [cal, setCal] = React.useState(true);
  const M = window.PE.mode();
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} title="Settings" backLabel={M.tab} onBack={back} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 22, paddingBottom: 60 }}>
        {M.solo ? <ListGroup footer="Just me works without an account. Sign in to join a group or buy Plus."><ListRow icon="user" iconBg="var(--linen-500)" title="Not signed in" subtitle="Sign in with Apple" accessory="chevron" /></ListGroup> : <ListGroup><ListRow title={M.me || 'Anna Visser'} subtitle={M.groups.map(g => window.PE.GROUPS[g].name).join(' · ')} accessory="chevron" /></ListGroup>}
        <ListGroup header="Plus" footer="One purchase of $14.99. No subscriptions."><ListRow icon="sparkles" iconBg="var(--shout-500)" title="Play Skillfully Plus" detail="8 of 30 songs" accessory="chevron" onClick={() => setPlusOpen(true)} /></ListGroup>
        <ListGroup header="Groups" footer="Add a band or church team any time. Joining is always free.">
          {M.groups.map(g => <ListRow key={g} icon={window.PE.GROUPS[g].icon} iconBg={g === 'band' ? 'var(--dawn-500)' : 'var(--green-600)'} title={window.PE.GROUPS[g].name} subtitle={window.PE.GROUPS[g].sub} accessory="chevron" />)}
          <ListRow icon="plus" iconBg="var(--linen-500)" title="Start or join a group" accessory="chevron" />
        </ListGroup>
        <ListGroup header="My part" footer="Sets what song screens and stage mode show you. Drums: tempo first, lyrics only. Vocals: lyrics only, bigger text.">
          <div style={{ padding: '12px 16px' }}><SegmentedControl size="sm" options={['Chords', 'Drums', 'Vocals']} value={pePart()} onChange={v => window.PE.setPart && window.PE.setPart(v)} /></div>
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
