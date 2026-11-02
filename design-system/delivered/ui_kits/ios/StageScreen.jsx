(() => {
const { ChordChart, Icon, TempoPanel, SetHeader } = window.PraiseEverywhereDesignSystem_881344;
function StageScreen({ exit, wide }) {
  const songs = window.PE.stageSongs();
  const part = pePart();
  const drums = part === 'Drums';
  const [i, setI] = React.useState(0);
  const [hold, setHold] = React.useState(0);
  const [click, setClick] = React.useState(false);
  const [adjust, setAdjust] = React.useState(false);
  const [tempos, setTempos] = React.useState({});
  const s = songs[i], next = songs[i + 1];
  const bpm = tempos[s.id] || s.bpm;
  const beat = useClick(bpm, s.time, click);
  const tap = useTap(v => setTempos(t => ({ ...t, [s.id]: v })));
  const go = j => setI(Math.max(0, Math.min(songs.length - 1, j)));
  const timer = React.useRef(null);
  const startHold = () => { const t0 = Date.now(); timer.current = setInterval(() => { const p = Math.min(1, (Date.now() - t0) / 900); setHold(p); if (p >= 1) { clearInterval(timer.current); exit(); } }, 30); };
  const endHold = () => { clearInterval(timer.current); setHold(0); };
  return (
    <div data-theme="dark" style={{ position: 'relative', height: '100%', background: 'var(--bg-app)', color: 'var(--text-primary)', display: 'flex', flexDirection: 'column' }}>
      <div style={{ padding: (wide ? 30 : 58) + 'px ' + (wide ? 28 : 16) + 'px 10px', display: 'flex', alignItems: 'center', gap: 10 }}>
        <button onPointerDown={startHold} onPointerUp={endHold} onPointerLeave={endHold} aria-label="Hold to exit"
          style={{ position: 'relative', height: 36, padding: '0 14px', borderRadius: 999, border: 0, background: 'var(--surface-raised)', color: 'var(--text-secondary)', font: '600 13px/1 var(--font-sans)', cursor: 'pointer', overflow: 'hidden' }}>
          <span style={{ position: 'absolute', inset: 0, width: (hold * 100) + '%', background: 'var(--accent-soft)' }} />
          <span style={{ position: 'relative' }}>Hold to exit</span>
        </button>
        <div style={{ flex: 1 }} />
        <span style={{ font: '600 13px/1 var(--font-sans)', color: 'var(--text-secondary)', display: 'flex', alignItems: 'center', gap: 6 }}><Icon name="cloud-off" size={14} />Offline ready</span>
      </div>
      <div style={{ padding: '4px ' + (wide ? 32 : 20) + 'px 12px', display: 'flex', alignItems: 'flex-end', gap: 12 }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          {s.setNo ? <SetHeader stage set={s.setNo} song={s.setIdx} of={s.setLen} /> : <SetHeader stage song={i + 1} of={songs.length} />}
          <div style={{ font: '800 ' + (wide ? 36 : 30) + 'px/1.1 var(--font-display)', marginTop: 6 }}>{s.title}</div>
        </div>
        <div style={{ textAlign: 'right', font: '700 28px/1 var(--font-sans)', color: drums ? 'var(--text-primary)' : 'var(--chord)' }}>{drums ? bpm : s.key}<div style={{ font: '500 12px/1.6 var(--font-sans)', color: 'var(--text-secondary)' }}>{drums ? s.time + ' · key ' + s.key : s.time + ' · ' + s.bpm}</div></div>
      </div>
      {s.stageNote && <div style={{ margin: '0 ' + (wide ? 32 : 20) + 'px 8px', padding: '10px 14px', borderRadius: 14, background: 'var(--note-bg)', display: 'flex', gap: 10, alignItems: 'flex-start' }}>
        <span style={{ color: 'var(--note)', paddingTop: 1 }}><Icon name="sticky-note" size={18} /></span>
        <span style={{ font: '600 ' + (wide ? 18 : 16) + 'px/1.35 var(--font-sans)', color: 'var(--note)' }}>{s.stageNote}</span>
      </div>}
      <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: wide ? 'row' : 'column', gap: wide ? 24 : 10, padding: drums && wide ? '0 32px' : 0 }}>
      {drums && <div style={{ width: wide ? 380 : 'auto', flexShrink: 0, padding: wide ? '8px 0 0' : '0 16px' }}>
        <TempoPanel size={wide ? 'lg' : 'md'} feel={s.feel} bpm={bpm} teamBpm={s.bpm} time={s.time} subdivision={s.sub} countIn={s.countIn} playing={click} beat={beat} locked={!adjust}
          onToggle={() => setClick(!click)} onTempo={v => setTempos(t => ({ ...t, [s.id]: v }))} onTap={tap} onPrev={i > 0 ? () => go(i - 1) : null} onNext={next ? () => go(i + 1) : null}
          nextLabel={next ? next.title + ' · ' + next.bpm + ' · ' + next.time : 'Last song'}
          accessory={<button type="button" onClick={() => setAdjust(!adjust)} style={{ height: 30, padding: '0 12px', borderRadius: 999, border: 0, cursor: 'pointer', background: adjust ? 'var(--warning-soft)' : 'var(--surface-sunken)', color: adjust ? 'var(--warning-soft-text)' : 'var(--text-secondary)', font: '600 12px/1 var(--font-sans)', display: 'flex', alignItems: 'center', gap: 5 }}><Icon name={adjust ? 'lock-open' : 'lock'} size={13} />{adjust ? 'Done' : 'Adjust'}</button>} />
      </div>}
      <div style={{ position: 'relative', flex: 1, minHeight: 0, overflow: 'hidden', padding: '8px ' + (drums && wide ? 0 : wide ? 32 : 20) + 'px 0' }}>
        <ChordChart sections={s.sections} size={drums ? (wide ? 18 : 16) : part === 'Vocals' ? (wide ? 28 : 25) : (wide ? 24 : 22)} columns={wide && !drums ? 2 : 1} lyricsOnly={part !== 'Chords'} showNotes />
        <div onClick={() => go(i - 1)} style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: '30%', cursor: 'w-resize' }} />
        <div onClick={() => go(i + 1)} style={{ position: 'absolute', right: 0, top: 0, bottom: 0, width: '70%', cursor: 'e-resize' }} />
      </div>
      </div>
      {!drums && <div style={{ padding: '14px ' + (wide ? 32 : 20) + 'px ' + (wide ? 22 : 34) + 'px', display: 'flex', alignItems: 'center', gap: 12, borderTop: '0.5px solid var(--separator)' }}>
        <div style={{ display: 'flex', gap: 6 }}>{songs.map((x, k) => <span key={x.id} style={{ marginLeft: k && x.setNo && songs[k - 1].setNo !== x.setNo ? 8 : 0, width: k === i ? 20 : 7, height: 7, borderRadius: 4, background: k === i ? 'var(--accent)' : 'var(--border-strong)' }} />)}</div>
        <div style={{ flex: 1, textAlign: 'right' }}>
          {next ? <><div style={{ font: '600 11px/1 var(--font-sans)', letterSpacing: '.08em', textTransform: 'uppercase', color: next.setNo && next.setNo !== s.setNo ? 'var(--live)' : 'var(--text-tertiary)' }}>{next.setNo && next.setNo !== s.setNo ? 'After the break · Set ' + next.setNo : 'Next'}</div><div style={{ font: '600 16px/1.4 var(--font-sans)' }}>{next.title} · <span style={{ color: 'var(--chord)' }}>{next.key}</span></div></>
            : <div style={{ font: '600 15px/1.3 var(--font-sans)', color: 'var(--text-secondary)' }}>{s.setNo ? 'Last song of the last set' : 'Last song'}</div>}
        </div>
      </div>}
      {drums && !wide && <div style={{ height: 30 }} />}
    </div>
  );
}
window.StageScreen = StageScreen;
})();
