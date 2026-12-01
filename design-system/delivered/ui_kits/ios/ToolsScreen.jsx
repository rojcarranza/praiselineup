(() => {
const { NavBar, SegmentedControl, Card, BeatLights, Stepper, Button, IconButton, Icon, TempoPanel } = window.PraiseLineupDesignSystem_3c8864;
function Metronome() {
  const [mode, setMode] = React.useState('Lineup');
  const [i, setI] = React.useState(0);
  const [on, setOn] = React.useState(false);
  const [tempos, setTempos] = React.useState({});
  const [free, setFree] = React.useState({ bpm: 72, time: '4/4' });
  // Just me has no dates: Lineup plays the player's setlist, as Start stage mode does.
  const solo = !!window.PL.mode().solo;
  const songs = solo ? PL.openMic.map(PL.findSong) : PL.songs;
  const s = songs[i], next = songs[i + 1];
  const lineup = mode === 'Lineup';
  const bpm = lineup ? (tempos[s.id] || s.bpm) : free.bpm;
  const time = lineup ? s.time : free.time;
  const setBpm = v => lineup ? setTempos(t => ({ ...t, [s.id]: v })) : setFree(f => ({ ...f, bpm: v }));
  const beat = useClick(bpm, time, on);
  const tap = useTap(setBpm);
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
      <SegmentedControl size="sm" options={[{ value: 'Lineup', label: 'Lineup' }, { value: 'Free', label: 'Free' }]} value={mode} onChange={setMode} />
      {lineup && solo && <Card padding={14}>
        <div style={{ font: 'var(--type-overline)', color: 'var(--accent)' }}>Setlist</div>
        <div style={{ font: 'var(--type-headline)' }}>Open mic, Friday</div>
        <div style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>{songs.length} songs · about {songs.length * 4} minutes</div>
      </Card>}
      {lineup && !solo && <Card padding={14}><div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ font: 'var(--type-overline)', color: 'var(--accent)' }}>Next date</div>
          <div style={{ font: 'var(--type-headline)' }}>{window.PL.mode().eyebrow.split(' · ')[0]}</div>
          <div style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>Sunday service · {PL.songs.length} songs</div>
        </div>
        <Button variant="secondary" size="sm">Change</Button>
      </div></Card>}
      <TempoPanel title={lineup ? s.title : 'Free tempo'} feel={lineup ? s.feel : undefined} bpm={bpm} teamBpm={lineup ? s.bpm : undefined} time={time} subdivision={lineup ? s.sub : undefined} countIn={lineup ? s.countIn : undefined}
        playing={on} beat={beat} onToggle={() => setOn(!on)} onTempo={setBpm} onTap={tap} onSaveTeam={lineup && PL.leader ? () => {} : undefined}
        onPrev={lineup ? (i > 0 ? () => setI(i - 1) : null) : undefined} onNext={lineup ? (next ? () => setI(i + 1) : null) : undefined}
        accessory={lineup ? null : <div style={{ width: 200 }}><SegmentedControl size="sm" options={['2/4', '3/4', '4/4', '6/8']} value={free.time} onChange={v => setFree(f => ({ ...f, time: v }))} /></div>} />
      {lineup && <>
        <div style={{ display: 'flex', alignItems: 'center', padding: '0 6px' }}><span style={{ flex: 1, font: '600 13px/18px var(--font-sans)', color: 'var(--text-secondary)' }}>Tap a song to load it</span></div>
        <Card padding={6}>{songs.map((x, k) => {
          const cur = k === i; const t = tempos[x.id] || x.bpm;
          return <button key={x.id} type="button" onClick={() => setI(k)} style={{ display: 'flex', width: '100%', alignItems: 'center', gap: 12, padding: '12px 12px', border: 0, borderRadius: 14, cursor: 'pointer', textAlign: 'left',
            background: cur ? 'var(--accent-soft)' : 'transparent', color: 'var(--text-primary)' }}>
            <span style={{ width: 18, font: '500 15px/1 var(--font-mono)', color: cur ? 'var(--accent)' : 'var(--text-tertiary)' }}>{k + 1}</span>
            <span style={{ flex: 1, minWidth: 0, font: cur ? 'var(--type-headline)' : 'var(--type-body)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{x.title}</span>
            <span style={{ font: '700 22px/1 var(--font-sans)', fontVariantNumeric: 'tabular-nums', color: t !== x.bpm ? 'var(--warning-soft-text)' : 'var(--text-primary)' }}>{t}</span>
            <span style={{ width: 30, font: '500 13px/1 var(--font-sans)', color: 'var(--text-secondary)', textAlign: 'right' }}>{x.time}</span>
          </button>;
        })}</Card>
      </>}
    </div>
  );
}
function Tuner() {
  const [c, setC] = React.useState(-8);
  React.useEffect(() => { const id = setInterval(() => setC(x => Math.max(-30, Math.min(30, x * 0.7 + (Math.random() - 0.5) * 8))), 300); return () => clearInterval(id); }, []);
  const inTune = Math.abs(c) < 4;
  return (
    <Card padding={24} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 18 }}>
      <div style={{ font: '700 96px/1 var(--font-sans)', color: inTune ? 'var(--accent)' : 'var(--text-primary)' }}>A</div>
      <div style={{ position: 'relative', width: '100%', height: 54 }}>
        <div style={{ position: 'absolute', left: 0, right: 0, top: 26, height: 2, background: 'var(--border-strong)' }} />
        {[-40, -20, 0, 20, 40].map(t => <div key={t} style={{ position: 'absolute', left: (50 + t * 1.2) + '%', top: t ? 18 : 12, width: 2, height: t ? 18 : 30, background: t ? 'var(--border-strong)' : 'var(--accent)' }} />)}
        <div style={{ position: 'absolute', left: 'calc(' + (50 + c * 1.2) + '% - 2px)', top: 4, width: 4, height: 46, borderRadius: 2, background: inTune ? 'var(--accent)' : 'var(--dawn-500)', transition: 'left 280ms var(--ease-out)' }} />
      </div>
      <div style={{ font: 'var(--type-headline)', color: inTune ? 'var(--accent)' : 'var(--dawn-600)' }}>{inTune ? 'In tune' : Math.abs(Math.round(c)) + ' cents ' + (c < 0 ? 'flat' : 'sharp')}</div>
      <div style={{ display: 'flex', gap: 8 }}>{['E', 'A', 'D', 'G', 'B', 'E'].map((n, i) => <span key={i} style={{ width: 40, height: 40, borderRadius: '50%', display: 'flex', alignItems: 'center', justifyContent: 'center', font: '700 15px/1 var(--font-sans)', background: i === 1 ? 'var(--accent)' : 'var(--surface-sunken)', color: i === 1 ? 'var(--text-on-accent)' : 'var(--text-primary)' }}>{n}</span>)}</div>
    </Card>
  );
}
function Player() {
  const [on, setOn] = React.useState(false);
  const bars = Array.from({ length: 48 }, (_, i) => 0.25 + Math.abs(Math.sin(i * 1.7) * Math.cos(i * 0.4)) * 0.75);
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
      <Card padding={18} style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div><div style={{ font: 'var(--type-headline)' }}>be-thou-my-vision-demo.m4a</div><div style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Stays on this iPhone. Never uploaded.</div></div>
        <div style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 2, height: 64 }}>
          {bars.map((h, i) => <span key={i} style={{ flex: 1, height: (h * 100) + '%', borderRadius: 2, background: i >= 12 && i < 30 ? 'var(--accent)' : 'var(--border-strong)' }} />)}
          <span style={{ position: 'absolute', left: '25%', top: -4, bottom: -4, width: 3, borderRadius: 2, background: 'var(--dawn-500)' }} /><span style={{ position: 'absolute', left: '62.5%', top: -4, bottom: -4, width: 3, borderRadius: 2, background: 'var(--dawn-500)' }} />
        </div>
        <div style={{ display: 'flex', justifyContent: 'center' }}><IconButton icon={on ? 'pause' : 'play'} label="Play" variant="filled" size={60} onClick={() => setOn(!on)} /></div>
      </Card>
      <Card padding={18} style={{ display: 'flex', justifyContent: 'space-around' }}>
        <Stepper value="+2" caption="semitones" />
        <Stepper value="85" unit="%" caption="tempo" />
      </Card>
    </div>
  );
}
function ToolsScreen() {
  const [t, setT] = React.useState('Metronome');
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} title="Tools"><div style={{ padding: '0 16px 14px' }}><SegmentedControl options={['Metronome', 'Tuner', 'Player']} value={t} onChange={setT} /></div></NavBar>
      <div style={{ padding: '0 16px 120px' }}>{t === 'Metronome' ? <Metronome /> : t === 'Tuner' ? <Tuner /> : <Player />}</div>
    </div>
  );
}
window.ToolsScreen = ToolsScreen;
})();
