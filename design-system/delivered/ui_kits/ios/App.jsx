(() => {
const { TabBar } = window.PraiseEverywhereDesignSystem_881344;
const TABS = [{ id: 'sunday', label: 'Sunday', icon: 'sun' }, { id: 'library', label: 'Library', icon: 'library-big' }, { id: 'tools', label: 'Tools', icon: 'audio-lines' }, { id: 'team', label: 'Team', icon: 'users', badge: 2 }];
function usePraiseState(viewAs, scheduled) {
  const PE = window.PE;
  const leader = viewAs === 'Leader';
  const me = leader ? 'Anna Visser' : 'Daniel Bakker';
  const [ready, setReadyMap] = React.useState({ holy: true, fount: true });
  const [theme, setTheme] = React.useState('Automatic');
  const [scheduleState, setSchedule] = React.useState(PE.schedule);
  const setReady = (id, v) => setReadyMap(r => ({ ...r, [id]: v }));
  const schedule = scheduleState.map((s, i) => i === 0 && !scheduled ? { ...s, assign: Object.fromEntries(Object.entries(s.assign).map(([r, p]) => [r, p === me ? (r === 'Leader' ? 'Daniel Bakker' : 'Sam Mulder') : p])) } : s);
  const myRoles = Object.entries(schedule[0].assign).filter(([, p]) => p === me).map(([r]) => r);
  const nextS = schedule.slice(1).find(s => Object.values(s.assign).includes(me));
  const nextMine = nextS ? nextS.date + ' on ' + Object.entries(nextS.assign).filter(([r, p]) => p === me && r !== 'Leader').map(([r]) => r.toLowerCase()).join(', ') : null;
  return { leader, me, ready, setReady, theme, setTheme, schedule, setSchedule, myRoles, nextMine };
}
function PraiseApp({ route, setRoute, viewAs = 'Leader', announce = true, scheduled = true }) {
  const st = usePraiseState(viewAs, scheduled);
  const go = (screen, arg) => setRoute({ ...route, screen, arg, from: route.screen });
  const tab = ['sunday', 'library', 'tools', 'team'].includes(route.screen) ? route.screen : null;
  const back = () => setRoute({ screen: route.from && route.from !== route.screen ? route.from : 'sunday' });
  let body;
  switch (route.screen) {
    case 'welcome': body = <WelcomeScreen done={() => setRoute({ screen: 'sunday' })} />; break;
    case 'song': body = <SongScreen key={route.arg} songId={route.arg} back={back} ready={st.ready} setReady={st.setReady} />; break;
    case 'merge': body = <MergeScreen back={() => setRoute({ screen: 'library' })} onSaved={id => setRoute({ screen: 'song', arg: id, from: 'library' })} />; break;
    case 'stage': body = <StageScreen exit={() => setRoute({ screen: 'sunday' })} />; break;
    case 'library': body = <LibraryScreen go={go} />; break;
    case 'tools': body = <ToolsScreen />; break;
    case 'team': body = <TeamScreen key={route.arg || 'feed'} initial={route.arg} schedule={st.schedule} setSchedule={st.setSchedule} me={st.me} leader={st.leader} />; break;
    case 'settings': body = <SettingsScreen back={() => setRoute({ screen: 'sunday' })} theme={st.theme} setTheme={st.setTheme} />; break;
    default: body = <SundayScreen go={go} ready={st.ready} announce={announce} myRoles={st.myRoles} nextMine={st.nextMine} leader={st.leader} me={st.me} />;
  }
  const dark = st.theme === 'Dark';
  return (
    <div data-theme={dark ? 'dark' : undefined} style={{ position: 'relative', height: '100%', background: route.screen === 'song' ? 'var(--surface-card)' : 'var(--bg-app)', color: 'var(--text-primary)', fontFamily: 'var(--font-sans)', overflow: 'hidden' }}>
      <div style={{ height: '100%', overflow: 'auto' }}>{body}</div>
      {tab && <TabBar tabs={TABS} active={tab} onChange={id => setRoute({ screen: id })} style={{ position: 'absolute', left: 14, right: 14, bottom: 22, zIndex: 20 }} />}
    </div>
  );
}
Object.assign(window, { PraiseApp, usePraiseState });
})();
