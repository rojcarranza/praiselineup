(() => {
const { NavBar, IconButton, Badge, ChordChart, ChordDiagram, KeyPicker, MetronomeBar, TempoPanel, ReadyCheck, Sheet, Stepper, Switch, SegmentedControl, ListGroup, ListRow, Card, Icon } = window.PraiseEverywhereDesignSystem_881344;
function DockButton({ label, value, icon, active, onClick }) {
  return (
    <button type="button" onClick={onClick} style={{ flex: 1, height: 50, border: 0, borderRadius: 999, cursor: 'pointer', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 2,
      background: active ? 'var(--accent)' : 'transparent', color: active ? 'var(--text-on-accent)' : 'var(--text-primary)' }}>
      {icon ? <Icon name={icon} size={21} /> : <span style={{ font: '700 17px/1 var(--font-sans)', color: active ? 'inherit' : 'var(--chord)' }}>{value}</span>}
      <span style={{ font: '600 10px/1 var(--font-sans)', opacity: 0.85 }}>{label}</span>
    </button>
  );
}
function SongScreen({ songId, back, ready, setReady, wide, focus, onFocus }) {
  const PE = window.PE;
  const part = pePart();
  const [cur, setCur] = React.useState(songId);
  const song = PE.songs.find(s => s.id === cur) || PE.custom.find(s => s.id === cur) || PE.songs[4];
  const li = PE.songs.indexOf(song);
  const [key, setKey] = React.useState(song.key);
  const [capo, setCapo] = React.useState(0);
  const [sheet, setSheet] = React.useState(null);
  const [chord, setChord] = React.useState(null);
  const [lyricsOnly, setLyricsOnly] = React.useState(part !== 'Chords');
  const [notes, setNotes] = React.useState(true);
  const [size, setSize] = React.useState(wide ? 20 : 18);
  const [cols, setCols] = React.useState('Auto');
  const [playing, setPlaying] = React.useState(false);
  const [bpm, setBpm] = React.useState(song.bpm);
  const [beat, setBeat] = React.useState(-1);
  const [autoScroll, setAutoScroll] = React.useState(true);
  const scroller = React.useRef(null);
  const beats = parseInt(song.time, 10);
  const tap = useTap(setBpm);
  React.useEffect(() => { setKey(song.key); setBpm(song.bpm); if (scroller.current) scroller.current.scrollTop = 0; }, [cur]);
  React.useEffect(() => {
    if (!playing) { setBeat(-1); return; }
    let b = -1;
    const id = setInterval(() => { b = (b + 1) % beats; setBeat(b); if (autoScroll && scroller.current) scroller.current.scrollTop += 6; }, 60000 / bpm);
    return () => clearInterval(id);
  }, [playing, bpm, autoScroll, beats]);
  const transpose = PE.ki(key) - PE.ki(song.key);
  const shapeKey = PE.shift(key, -capo);
  const flats = PE.FLAT_KEYS.includes(capo ? shapeKey : key);
  const notTeam = key !== song.key;
  const diagram = chord && PE.chords[chord.replace('♯', '#')];
  const close = () => setSheet(null);
  return (
    <div style={{ position: 'relative', height: '100%', display: 'flex', flexDirection: 'column', background: 'var(--surface-card)' }}>
      <NavBar safeTop={wide ? 28 : 54} large={false} title="" backLabel={back ? "Back" : undefined} onBack={back} leading={onFocus ? <IconButton icon={focus ? "minimize-2" : "maximize-2"} label={focus ? "Show lineup" : "Full screen chart"} variant="secondary" size={34} onClick={onFocus} /> : null} trailing={<IconButton icon="ellipsis" label="More" variant="secondary" size={34} />} />
      <div ref={scroller} style={{ flex: 1, overflow: 'auto', padding: part === 'Drums' ? (wide ? '4px 32px 400px' : '4px 20px 400px') : wide ? '4px 32px 200px' : '4px 20px 220px', scrollBehavior: 'smooth' }}>
        <h1 style={{ margin: 0, font: 'var(--type-display-m)', letterSpacing: '-.01em' }}>{song.title}</h1>
        <div style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)', margin: '4px 0 10px' }}>{song.artist} · {song.time} · {song.bpm} BPM</div>
        {part === 'Drums' && song.stageNote && <div style={{ font: 'italic 500 14px/1.35 var(--font-sans)', color: 'var(--note)', background: 'var(--note-bg)', padding: '8px 12px', borderRadius: 12, marginBottom: 12 }}>{song.stageNote}</div>}
        {(capo > 0 || notTeam || lyricsOnly) && <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginBottom: 12 }}>
          {notTeam && <button onClick={() => setKey(song.key)} style={{ border: 0, background: 'none', padding: 0, cursor: 'pointer' }}><Badge tone="warning" icon="undo-2">Not the team key · back to {song.key}</Badge></button>}
          {capo > 0 && <Badge tone="accent">Capo {capo}: play {shapeKey} shapes, sounds in {key}</Badge>}
          {lyricsOnly && <Badge>Lyrics only</Badge>}
        </div>}
        <div style={{ height: 6 }} />
        <ChordChart sections={song.sections} transpose={transpose} capo={capo} flats={flats} lyricsOnly={lyricsOnly} showNotes={notes} size={size} columns={cols === '2' || (cols === 'Auto' && wide && focus) ? 2 : 1}
          onChordTap={c => { setChord(c); setSheet('chord'); }} credits={song.credits} />
        <div style={{ display: 'flex', justifyContent: 'center', padding: '20px 0 0' }}>
          <ReadyCheck size="lg" ready={!!ready[song.id]} onToggle={v => setReady(song.id, v)} />
        </div>
      </div>
      <div style={{ position: 'absolute', left: wide ? 'calc(50% - 250px)' : 12, right: wide ? 'calc(50% - 250px)' : 12, bottom: wide ? 22 : 26, display: 'flex', flexDirection: 'column', gap: 8, zIndex: 5 }}>
        {part === 'Drums' ? <TempoPanel feel={song.feel} bpm={bpm} teamBpm={song.bpm} time={song.time} subdivision={song.sub} countIn={song.countIn} playing={playing} beat={beat}
          onToggle={() => setPlaying(!playing)} onTempo={setBpm} onTap={tap} onSaveTeam={PE.leader ? () => {} : undefined}
          onPrev={li > 0 ? () => setCur(PE.songs[li - 1].id) : (li === 0 ? null : undefined)} onNext={li >= 0 && li < PE.songs.length - 1 ? () => setCur(PE.songs[li + 1].id) : (li >= 0 ? null : undefined)}
          nextLabel={li >= 0 && PE.songs[li + 1] ? PE.songs[li + 1].title + ' · ' + PE.songs[li + 1].bpm + ' · ' + PE.songs[li + 1].time : undefined}
          accessory={<div style={{ display: 'flex', gap: 6 }}><IconButton icon="music-2" label="Show chords" variant="secondary" size={34} active={!lyricsOnly} onClick={() => setLyricsOnly(!lyricsOnly)} /><IconButton icon="type" label="Display" variant="secondary" size={34} onClick={() => setSheet('display')} /></div>}
          style={{ background: 'var(--surface-glass)', backdropFilter: 'var(--blur-glass)', WebkitBackdropFilter: 'var(--blur-glass)' }} /> : <>
        {playing && <MetronomeBar bpm={bpm} teamBpm={song.bpm} time={song.time} playing beat={beat} onToggle={() => setPlaying(false)} onTempo={setBpm} onTap={() => {}} autoScroll={autoScroll} onAutoScroll={() => setAutoScroll(!autoScroll)} />}
        <div style={{ display: 'flex', gap: 2, padding: 5, borderRadius: 999, background: 'var(--surface-glass)', backdropFilter: 'var(--blur-glass)', WebkitBackdropFilter: 'var(--blur-glass)', boxShadow: 'var(--shadow-raised), inset 0 0 0 .5px var(--border-subtle)' }}>
          <DockButton label="Key" value={key} onClick={() => setSheet('key')} />
          {part === 'Chords' && <DockButton label="Capo" value={capo || '–'} onClick={() => setSheet('capo')} />}
          <DockButton label="Click" icon="metronome" active={playing} onClick={() => setPlaying(!playing)} />
          {part === 'Chords' ? <DockButton label="Lyrics" icon="mic-vocal" active={lyricsOnly} onClick={() => setLyricsOnly(!lyricsOnly)} />
            : <DockButton label="Chords" icon="music-2" active={!lyricsOnly} onClick={() => setLyricsOnly(!lyricsOnly)} />}
          <DockButton label="Display" icon="type" onClick={() => setSheet('display')} />
        </div></>}
      </div>
      <Sheet open={sheet === 'key'} title="Key" onClose={close}>
        <KeyPicker value={key} original={song.key} onChange={setKey} />
        <p style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)', margin: '14px 4px 0' }}>Just for you. The team still plays in {song.key}.</p>
      </Sheet>
      <Sheet open={sheet === 'capo'} title="Capo" onClose={close}>
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 16, padding: '8px 0 4px' }}>
          <Stepper size={44} value={capo} caption="fret" min={0} max={11} onDecrement={() => setCapo(Math.max(0, capo - 1))} onIncrement={() => setCapo(Math.min(11, capo + 1))} />
          <Card variant="tint" style={{ width: '100%', textAlign: 'center', font: 'var(--type-callout)', color: 'var(--accent-soft-text)' }}>{capo ? 'Capo ' + capo + ': play ' + shapeKey + ' shapes, sounds in ' + key : 'No capo. Chords show as they sound.'}</Card>
        </div>
      </Sheet>
      <Sheet open={sheet === 'display'} title="Display" onClose={close}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <IconButton icon="a-arrow-down" label="Smaller text" variant="secondary" onClick={() => setSize(Math.max(14, size - 2))} />
            <div style={{ flex: 1, textAlign: 'center', font: 'var(--type-headline)' }}>{size} pt</div>
            <IconButton icon="a-arrow-up" label="Bigger text" variant="secondary" onClick={() => setSize(Math.min(30, size + 2))} />
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}><span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Columns</span><SegmentedControl options={['Auto', '1', '2']} value={cols} onChange={setCols} /></div>
          <ListGroup inset={false}>
            <ListRow title="Fit to screen" accessory={<Switch checked={true} />} />
            <ListRow title="Lyrics only" accessory={<Switch checked={lyricsOnly} onChange={setLyricsOnly} />} />
            <ListRow title="Show notes" accessory={<Switch checked={notes} onChange={setNotes} />} />
          </ListGroup>
        </div>
      </Sheet>
      <Sheet open={sheet === 'chord'} title={chord ? chord + (capo ? ' shape' : '') : ''} onClose={close}>
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 10, padding: '0 0 8px' }}>
          {diagram ? <ChordDiagram name={chord} {...diagram} width={170} showName={false} /> : <div style={{ padding: 30, color: 'var(--text-secondary)' }}>No diagram for {chord} yet.</div>}
          <div style={{ display: 'flex', gap: 6 }}><span style={{ width: 18, height: 6, borderRadius: 3, background: 'var(--accent)' }} /><span style={{ width: 6, height: 6, borderRadius: 3, background: 'var(--border-strong)' }} /><span style={{ width: 6, height: 6, borderRadius: 3, background: 'var(--border-strong)' }} /></div>
          <span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Swipe for other fingerings</span>
        </div>
      </Sheet>
    </div>
  );
}
window.SongScreen = SongScreen;
})();
