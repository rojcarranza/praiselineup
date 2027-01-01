(() => {
const { Icon, Avatar } = window.PraiseLineupDesignSystem_3c8864;
function IPadDevice({ children, dark }) {
  return (
    <div style={{ width: 1194, height: 834, borderRadius: 46, background: '#111', padding: 14, boxShadow: '0 40px 90px rgba(16,48,28,.28), inset 0 0 0 1.5px #333', flexShrink: 0 }}>
      <div style={{ position: 'relative', width: '100%', height: '100%', borderRadius: 33, overflow: 'hidden', background: 'var(--bg-app)' }}>
        <div style={{ position: 'absolute', top: 0, left: 0, right: 0, height: 26, zIndex: 80, display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '0 24px', font: '600 13px/1 -apple-system, var(--font-sans)', color: dark ? '#fff' : '#000', pointerEvents: 'none' }}>
          <span>9:41 &nbsp;Wed 28 Oct</span><span style={{ display: 'flex', gap: 6, alignItems: 'center' }}><Icon name="wifi" size={15} /><Icon name="battery-full" size={22} /></span>
        </div>
        {children}
      </div>
    </div>
  );
}
// The app lists the libraries on Library's home in the songs column, as on iPhone. The left panel's iPad libraries switch on Sidebar draws
// the layout the app does not build: each library (each group, Mine, the catalog, the Songbook) under Library in the sidebar.
const libsInSidebar = () => (window.PL.ipadLibs || 'Songs column') === 'Sidebar';
const navFor = M => [['sunday', M.tab, M.tabIcon], ['library', 'Library', 'library-big']]
  .concat(libsInSidebar() ? window.PLLibraries().map(l => ['lib:' + l.id, l.name, l.icon, l]) : [])
  .concat([['tools', 'Tools', 'audio-lines']], M.groups.map(g => ['group:' + g, window.PL.GROUPS[g].name, window.PL.GROUPS[g].icon]));
function LibNavRow({ l, on, onClick }) {
  return <button type="button" onClick={onClick} style={{ height: 38, display: 'flex', alignItems: 'center', gap: 10, padding: '0 12px 0 22px', border: 0, borderRadius: 10, cursor: 'pointer', textAlign: 'left',
    background: on ? 'var(--accent)' : 'transparent', color: on ? 'var(--text-on-accent)' : 'var(--text-primary)', font: (on ? 600 : 500) + ' 15px/1 var(--font-sans)' }}>
    <span style={{ width: 24, height: 24, borderRadius: 7, background: l.tile, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name={l.icon} size={14} /></span>
    <span style={{ flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{l.name}</span>
    <span style={{ font: '500 13px/1 var(--font-sans)', color: on ? 'var(--text-on-accent)' : 'var(--text-tertiary)' }}>{l.songs.length}</span>
  </button>;
}
function IPadApp({ viewAs = 'Leader', announce = true, scheduled = true }) {
  const st = usePraiseState(viewAs, scheduled);
  const [nav, setNav] = React.useState('sunday');
  const [teamTab, setTeamTab] = React.useState(null);
  const [detail, setDetail] = React.useState({ screen: 'song', id: window.PL.mode().groups.includes('church') && window.PL.mode().groups.length === 1 ? 'well' : 'river' });
  const [stage, setStage] = React.useState(false);
  const [focus, setFocus] = React.useState(false);
  const [, force] = React.useState(0);
  const go = (screen, arg) => {
    if (screen === 'song') setDetail({ screen: 'song', id: arg });
    else if (screen === 'merge') setDetail({ screen: 'merge' });
    else if (screen === 'stage') setStage(true);
    else if (screen === 'team') { const M = window.PL.mode(); setTeamTab(null); setNav(arg === 'band' || arg === 'church' ? 'group:' + arg : M.groups.length === 1 ? 'group:' + M.groups[0] : 'groups'); }
    else if (screen === 'church-home') setNav('group:church');
    else if (screen === 'welcome') setNav('welcome:' + (arg || ''));
    else setNav(screen);
  };
  const dark = st.theme === 'Dark';
  const left = k => { const rest = window.PL.mode().groups.filter(x => x !== k); window.PL.setMode(rest.length === 2 ? 'Band + church' : rest[0] === 'band' ? 'Band' : rest[0] === 'church' ? 'Church' : 'Just me'); };
  const startOrJoin = window.PL.mode().groups.length === 1 ? go : undefined;
  const split = nav === 'sunday' || nav === 'library' || nav.startsWith('lib:');
  const hideCols = split && focus && detail.screen === 'song';
  const col = { width: 372, flexShrink: 0, height: '100%', overflow: 'auto', position: 'relative', borderRight: '0.5px solid var(--separator)', background: 'var(--bg-app)' };
  return (
    <div data-kit-screen data-theme={dark ? 'dark' : undefined} style={{ position: 'relative', display: 'flex', height: '100%', background: 'var(--bg-app)', color: 'var(--text-primary)', fontFamily: 'var(--font-sans)' }}>
      <aside style={{ width: 236, flexShrink: 0, display: hideCols ? 'none' : 'flex', flexDirection: 'column', gap: 4, padding: '44px 12px 18px', background: 'var(--surface-sunken)', borderRight: '0.5px solid var(--separator)' }}>
        <img className="jb-lockup-light" src="../../assets/logos/praise-lineup-lockup.svg" alt="Praise Lineup" style={{ width: 160, margin: '0 0 18px 6px' }} />
        <img className="jb-lockup-dark" src="../../assets/logos/praise-lineup-lockup-reversed.svg" alt="Praise Lineup" style={{ width: 160, margin: '0 0 18px 6px' }} />
        {window.PL.mode().groups.length > 0 && null}{navFor(window.PL.mode()).map(([id, l, ic, lib]) => {
          const on = nav === id;
          if (lib) return <LibNavRow key={id} l={lib} on={on} onClick={() => { setNav(id); setTeamTab(null); }} />;
          return <button key={id} type="button" onClick={() => { setNav(id); setTeamTab(null); }} style={{ height: 44, display: 'flex', alignItems: 'center', gap: 12, padding: '0 12px', border: 0, borderRadius: 12, cursor: 'pointer', textAlign: 'left',
            background: on ? 'var(--accent)' : 'transparent', color: on ? 'var(--text-on-accent)' : 'var(--text-primary)', font: (on ? 600 : 500) + ' 16px/1 var(--font-sans)' }}><Icon name={ic} size={20} />{l}{id.startsWith('group:') && <span style={{ marginLeft: 'auto', minWidth: 20, height: 20, borderRadius: 10, background: on ? 'rgba(255,255,255,.25)' : 'var(--red-500)', color: '#fff', font: '700 11px/20px var(--font-sans)', textAlign: 'center' }}>2</span>}</button>;
        })}
        <div style={{ flex: 1 }} />
        {!window.PL.mode().groups.length && <button type="button" onClick={() => setNav('groups')} style={{ height: 44, display: 'flex', alignItems: 'center', gap: 12, padding: '0 12px', border: 0, borderRadius: 12, cursor: 'pointer', background: nav === 'groups' ? 'var(--accent)' : 'transparent', color: nav === 'groups' ? 'var(--text-on-accent)' : 'var(--accent)', font: '600 16px/1 var(--font-sans)' }}><Icon name="plus" size={20} />Start or join a group</button>}
        <button type="button" aria-label="Settings" onClick={() => setNav('settings')} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '10px 10px', borderRadius: 14, border: 0, cursor: 'pointer', textAlign: 'left', color: 'var(--text-primary)', background: nav === 'settings' ? 'var(--accent-soft)' : 'var(--surface-card)' }}>
          <Avatar name={window.PL.mode().me || st.me} size={34} />
          <div style={{ minWidth: 0 }}><div style={{ font: '600 14px/18px var(--font-sans)' }}>{window.PL.mode().me || st.me}</div><div style={{ font: 'var(--type-caption)', color: 'var(--text-secondary)' }}>Settings</div></div><span style={{ marginLeft: 'auto', color: 'var(--text-tertiary)' }}><Icon name="settings" size={18} /></span>
        </button>
      </aside>
      {split ? <>
        <section style={{ ...col, display: hideCols ? 'none' : 'block' }}>
          {nav === 'sunday' ? <HomeFor go={go} st={st} announce={announce} />
            : libsInSidebar() ? <LibraryScreen key={nav} go={go} at={nav === 'library' ? 'home' : nav.slice(4)} sidebar onOpen={id => setNav('lib:' + id)} />
            : <LibraryScreen key="library" go={go} />}
        </section>
        <main style={{ flex: 1, minWidth: 0, position: 'relative', height: '100%', background: 'var(--surface-card)' }}>
          {detail.screen === 'merge'
            ? <MergeScreen wide back={() => setDetail({ screen: 'song', id: 'well' })} onSaved={id => { setDetail({ screen: 'song', id }); force(x => x + 1); }} />
            : <SongScreen key={detail.id} wide focus={focus} onFocus={() => setFocus(!focus)} songId={detail.id} ready={st.ready} setReady={st.setReady} />}
        </main>
      </> : (
        <main style={{ flex: 1, minWidth: 0, height: '100%', overflow: 'hidden' }}>
          <div style={{ maxWidth: 760, height: '100%', margin: '0 auto' }}>
            {nav === 'tools' && <ToolsScreen />}
            {nav === 'group:church' && <TeamScreen key="church" schedule={st.schedule} setSchedule={st.setSchedule} me={st.me} leader={st.leader} startOrJoin={startOrJoin} onLeft={left} />}
            {nav === 'group:band' && <BandScreen key="band" startOrJoin={startOrJoin} onLeft={left} />}
            {nav === 'groups' && <GroupsScreen go={go} open={k => setNav('group:' + k)} />}
            {nav.startsWith('welcome:') && <WelcomeScreen key={nav} initial={nav.slice(8) || 'choose'} done={() => setNav('sunday')} />}
            {nav === 'settings' && <SettingsScreen back={() => setNav('sunday')} theme={st.theme} setTheme={st.setTheme} go={go} />}
          </div>
        </main>
      )}
      {stage && <div style={{ position: 'absolute', inset: 0, zIndex: 70 }}><StageScreen wide exit={() => setStage(false)} /></div>}
    </div>
  );
}
function IPadFit({ children }) {
  const [s, setS] = React.useState(1);
  React.useEffect(() => { const f = () => setS(Math.min(1, (window.innerWidth - 300) / 1194, (window.innerHeight - 48) / 834)); f(); window.addEventListener('resize', f); return () => window.removeEventListener('resize', f); }, []);
  return <div style={{ width: 1194 * s, height: 834 * s, flexShrink: 0 }}><div style={{ transform: 'scale(' + s + ')', transformOrigin: '0 0' }}>{children}</div></div>;
}
Object.assign(window, { IPadDevice, IPadApp, IPadFit });
})();
