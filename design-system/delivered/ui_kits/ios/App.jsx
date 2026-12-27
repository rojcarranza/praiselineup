(() => {
const { TabBar } = window.PraiseLineupDesignSystem_3c8864;
const tabsFor = M => [{ id: 'sunday', label: M.tab, icon: M.tabIcon }, { id: 'library', label: 'Library', icon: 'library-big' }, { id: 'tools', label: 'Tools', icon: 'audio-lines' }, { id: 'team', label: M.tab4, icon: M.groups.length === 1 ? 'users' : 'users-round', badge: M.groups.length ? 2 : undefined }];
function usePraiseState(viewAs, scheduled) {
  const leader = viewAs === 'Leader';
  const me = leader ? 'Anna Visser' : 'Daniel Bakker';
  const [ready, setReadyMap] = React.useState({ holy: true, fount: true, river: true, wayfaring: true });
  const [theme, setTheme] = React.useState('Automatic');
  const [scheduleState, setSchedule] = React.useState(PL.schedule);
  const setReady = (id, v) => setReadyMap(r => ({ ...r, [id]: v }));
  const schedule = scheduleState.map((s, i) => i === 0 && !scheduled ? { ...s, assign: Object.fromEntries(Object.entries(s.assign).map(([r, p]) => [r, p === me ? (r === 'Leader' ? 'Daniel Bakker' : 'Sam Mulder') : p])) } : s);
  const myRoles = Object.entries(schedule[0].assign).filter(([, p]) => p === me).map(([r]) => r);
  const nextS = schedule.slice(1).find(s => Object.values(s.assign).includes(me));
  const nextMine = nextS ? nextS.date + ' on ' + Object.entries(nextS.assign).filter(([r, p]) => p === me && r !== 'Leader').map(([r]) => r.toLowerCase()).join(', ') : null;
  return { leader, me, ready, setReady, theme, setTheme, schedule, setSchedule, myRoles, nextMine };
}
function HomeFor({ go, st, announce }) {
  const id = window.PL.mode().id;
  if (id === 'Just me') return <PracticeScreen go={go} ready={st.ready} />;
  if (id === 'Band') return <NextGigScreen go={go} ready={st.ready} announce={announce} />;
  if (id === 'Band + church') return <LineupScreen go={go} ready={st.ready} />;
  return <SundayScreen go={go} ready={st.ready} announce={announce} myRoles={st.myRoles} nextMine={st.nextMine} leader={st.leader} me={st.me} />;
}
function PraiseApp({ route, setRoute, viewAs = 'Leader', announce = true, scheduled = true }) {
  const st = usePraiseState(viewAs, scheduled);
  const go = (screen, arg) => setRoute({ ...route, screen, arg, from: route.screen });
  const tab = ['sunday', 'library', 'tools', 'team'].includes(route.screen) ? route.screen : null;
  const back = () => setRoute({ screen: route.from && route.from !== route.screen ? route.from : 'sunday' });
  let body;
  switch (route.screen) {
    case 'welcome': body = <WelcomeScreen key={route.arg || 'w'} initial={route.arg} done={() => setRoute({ screen: 'sunday' })} />; break;
    case 'church-home': body = <SundayScreen go={go} ready={st.ready} announce={announce} myRoles={st.myRoles} nextMine={st.nextMine} leader={st.leader} me={st.me} back={back} />; break;
    case 'song': body = <SongScreen key={route.arg} songId={route.arg} back={back} ready={st.ready} setReady={st.setReady} />; break;
    case 'merge': body = <MergeScreen back={() => setRoute({ screen: 'library' })} onSaved={id => setRoute({ screen: 'song', arg: id, from: 'library' })} />; break;
    case 'stage': body = <StageScreen exit={back} />; break;
    case 'library': body = <LibraryScreen key={'library' + (route.arg || '')} go={go} arg={route.arg} />; break;
    case 'tools': body = <ToolsScreen />; break;
    case 'team': {
      const M = window.PL.mode();
      const g = M.groups.length === 1 ? M.groups[0] : (route.arg === 'band' || route.arg === 'church' ? route.arg : null);
      const left = k => { const rest = M.groups.filter(x => x !== k); window.PL.setMode(rest.length === 2 ? 'Band + church' : rest[0] === 'band' ? 'Band' : rest[0] === 'church' ? 'Church' : 'Just me'); setRoute({ screen: 'sunday' }); };
      const toList = M.groups.length > 1 ? () => setRoute({ screen: 'team' }) : undefined;
      const startOrJoin = M.groups.length === 1 ? go : undefined;
      body = g === 'band' ? <BandScreen key="band" startOrJoin={startOrJoin} back={toList} onLeft={left} />
        : g === 'church' ? <TeamScreen key={'church' + (route.arg || '')} initial={route.arg === 'Schedule' ? 'Schedule' : undefined} schedule={st.schedule} setSchedule={st.setSchedule} me={st.me} leader={st.leader} startOrJoin={startOrJoin} back={toList} onLeft={left} />
        : <GroupsScreen go={go} open={k => setRoute({ screen: 'team', arg: k })} />; break; }
    case 'settings': body = <SettingsScreen back={() => setRoute({ screen: 'sunday' })} theme={st.theme} setTheme={st.setTheme} go={go} />; break;
    default: body = <HomeFor go={go} st={st} announce={announce} />;
  }
  const dark = st.theme === 'Dark';
  return (
    <div data-kit-screen data-theme={dark ? 'dark' : undefined} style={{ position: 'relative', height: '100%', background: route.screen === 'song' ? 'var(--surface-card)' : 'var(--bg-app)', color: 'var(--text-primary)', fontFamily: 'var(--font-sans)', overflow: 'hidden' }}>
      <div style={{ height: '100%', overflow: 'auto' }}>{body}</div>
      {tab && <TabBar tabs={tabsFor(window.PL.mode())} active={tab} onChange={id => setRoute({ screen: id })} style={{ position: 'absolute', left: 14, right: 14, bottom: 22, zIndex: 20 }} />}
    </div>
  );
}
Object.assign(window, { PraiseApp, usePraiseState, HomeFor, tabsFor });
})();
