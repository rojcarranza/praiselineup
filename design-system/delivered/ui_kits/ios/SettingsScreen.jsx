(() => {
const { NavBar, ListGroup, ListRow, Switch, SegmentedControl } = window.PraiseEverywhereDesignSystem_881344;
function SettingsScreen({ back, theme, setTheme }) {
  const [cal, setCal] = React.useState(true);
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} title="Settings" backLabel="Sunday" onBack={back} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 22, paddingBottom: 60 }}>
        <ListGroup><ListRow title="Anna Visser" subtitle="Riverside Church · Leader" accessory="chevron" /></ListGroup>
        <ListGroup header="My part" footer="Sets what song screens and stage mode show you. Drums: tempo first, lyrics only. Vocals: lyrics only, bigger text.">
          <div style={{ padding: '12px 16px' }}><SegmentedControl size="sm" options={['Chords', 'Drums', 'Vocals']} value={pePart()} onChange={v => window.PE.setPart && window.PE.setPart(v)} /></div>
        </ListGroup>
        <ListGroup header="Appearance" footer="Stage mode stays dark unless you choose light.">
          <div style={{ padding: '12px 16px' }}><SegmentedControl size="sm" options={['Automatic', 'Light', 'Dark']} value={theme} onChange={setTheme} /></div>
          <ListRow icon="presentation" iconBg="var(--night-600)" title="Stage mode" detail="Dark" accessory="chevron" />
          <ListRow icon="type" title="Smallest text size" detail="14 pt" accessory="chevron" />
        </ListGroup>
        <ListGroup header="Sunday">
          <ListRow icon="moon-star" iconBg="var(--sky-500)" title="Worship Focus setup" accessory="chevron" />
          <ListRow icon="calendar" iconBg="var(--dawn-500)" title="Add my services to Calendar" accessory={<Switch checked={cal} onChange={setCal} />} />
          <ListRow icon="bell" iconBg="var(--red-500)" title="Notifications" accessory="chevron" />
        </ListGroup>
        <ListGroup header="Church">
          <ListRow title="Hand the church to another member" accessory="chevron" />
          <ListRow title="Contact and privacy" accessory="chevron" />
          <ListRow title="Delete my account" destructive />
        </ListGroup>
      </div>
    </div>
  );
}
window.SettingsScreen = SettingsScreen;
})();
