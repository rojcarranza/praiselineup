(() => {
const { NavBar, Button, TextField, SegmentedControl, ChordChart, Badge, Icon, IconButton, Card } = window.PraiseEverywhereDesignSystem_881344;
const chipStyle = { height: 32, padding: '0 12px 0 8px', border: 0, borderRadius: 999, cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 4, background: 'var(--accent-soft)', color: 'var(--accent-soft-text)', font: '600 13px/1 var(--font-sans)' };
const label = { font: '600 13px/18px var(--font-sans)', color: 'var(--text-secondary)', padding: '0 4px' };
function SongPick({ title, value, onChange, exclude }) {
  return (
    <label style={{ display: 'flex', flexDirection: 'column', gap: 6, flex: 1, minWidth: 0 }}>
      <span style={{ font: 'var(--type-footnote)', fontWeight: 500, color: 'var(--text-secondary)' }}>{title}</span>
      <select value={value} onChange={e => onChange(e.target.value)} style={{ height: 44, borderRadius: 12, border: 0, padding: '0 10px', background: 'var(--surface-card)', boxShadow: 'inset 0 0 0 1px var(--border-subtle)', font: 'var(--type-subhead)', color: 'var(--text-primary)', minWidth: 0 }}>
        {window.PE.songs.filter(s => s.id !== exclude).map(s => <option key={s.id} value={s.id}>{s.title} · {s.key}</option>)}
      </select>
    </label>
  );
}
function MergeScreen({ back, onSaved, wide }) {
  const PE = window.PE;
  const find = id => PE.songs.find(s => s.id === id);
  const [a, setA] = React.useState('grace');
  const [b, setB] = React.useState('well');
  const [arr, setArr] = React.useState([{ id: 'grace', si: 0 }, { id: 'well', si: 1 }, { id: 'grace', si: 1 }, { id: 'well', si: 1 }]);
  const [key, setKey] = React.useState('G');
  const [name, setName] = React.useState('Amazing Grace with It Is Well chorus');
  const sa = find(a), sb = find(b);
  const keys = Array.from(new Set([sa.key, sb.key]));
  const k = keys.includes(key) ? key : sa.key;
  const flats = PE.FLAT_KEYS.includes(k);
  const items = arr.map(it => ({ ...it, song: find(it.id), sec: find(it.id).sections[it.si] })).filter(x => x.sec && x.sec.lines);
  const move = (i, dd) => { const n = arr.slice(), j = i + dd; if (j < 0 || j >= n.length) return; [n[i], n[j]] = [n[j], n[i]]; setArr(n); };
  const moved = [sa, sb].filter(s => s.key !== k && items.some(x => x.id === s.id));
  const save = () => {
    const titles = Array.from(new Set(items.map(x => x.song.title)));
    const song = { id: 'mix-' + Date.now(), title: name || 'Combined song', artist: Array.from(new Set(items.map(x => x.song.artist))).join(' / '), key: k, time: items[0].song.time, bpm: items[0].song.bpm, combined: true,
      sections: items.map(x => ({ label: x.sec.label, note: x.sec.note, lines: x.sec.lines.map(l => PE.transposeLine(l, PE.ki(k) - PE.ki(x.song.key), flats)) })),
      credits: ['Combined from ' + titles.join(' and ')].concat(Array.from(new Set(items.flatMap(x => x.song.credits || [])))) };
    PE.custom.unshift(song);
    onSaved(song.id);
  };
  const editor = (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 18 }}>
      <TextField label="Name" value={name} onChange={setName} />
      <div style={{ display: 'flex', gap: 10 }}>
        <SongPick title="First song" value={a} exclude={b} onChange={v => { setArr(arr.filter(x => x.id !== a)); setA(v); }} />
        <SongPick title="Second song" value={b} exclude={a} onChange={v => { setArr(arr.filter(x => x.id !== b)); setB(v); }} />
      </div>
      <Card padding={14} style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Tap a section to add it to the end</span>
        {[sa, sb].map(s => (
          <div key={s.id} style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            <span style={{ font: '600 15px/20px var(--font-sans)' }}>{s.title} <span style={{ fontWeight: 400, color: 'var(--text-tertiary)' }}>· {s.key} · {s.time}</span></span>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>{s.sections.map((sec, si) => sec.lines ? <button key={si} type="button" style={chipStyle} onClick={() => setArr([...arr, { id: s.id, si }])}><Icon name="plus" size={14} />{sec.label}</button> : null)}</div>
          </div>
        ))}
      </Card>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
        <span style={label}>Order · {items.length} sections</span>
        <div style={{ background: 'var(--surface-card)', borderRadius: 20, boxShadow: 'var(--shadow-xs)', overflow: 'hidden' }}>
          {items.map((x, i) => (
            <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '8px 10px 8px 14px', borderBottom: i < items.length - 1 ? '0.5px solid var(--separator)' : 0 }}>
              <span style={{ width: 22, font: '500 14px/1 var(--font-mono)', color: 'var(--text-tertiary)' }}>{i + 1}</span>
              <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
                <span style={{ display: 'flex', alignItems: 'center', gap: 6, font: 'var(--type-headline)' }}>{x.sec.label}{x.song.time !== items[0].song.time && <Badge tone="warning">{x.song.time}</Badge>}</span>
                <span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{x.song.title}</span>
              </div>
              <IconButton icon="chevron-up" label="Move up" variant="secondary" size={32} disabled={i === 0} onClick={() => move(i, -1)} />
              <IconButton icon="chevron-down" label="Move down" variant="secondary" size={32} disabled={i === items.length - 1} onClick={() => move(i, 1)} />
              <IconButton icon="x" label="Remove" variant="plain" size={32} onClick={() => setArr(arr.filter((_, j) => j !== i))} />
            </div>
          ))}
          {!items.length && <div style={{ padding: 18, font: 'var(--type-subhead)', color: 'var(--text-secondary)', textAlign: 'center' }}>Add sections from either song.</div>}
        </div>
      </div>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        <span style={label}>Play it all in</span>
        <SegmentedControl options={keys} value={k} onChange={setKey} />
        <span style={{ font: 'var(--type-footnote)', color: 'var(--text-tertiary)', padding: '0 4px' }}>{moved.length ? moved.map(s => s.title + ' moves from ' + s.key + ' to ' + k).join('. ') + '.' : 'Both songs are already in ' + k + '.'} Credits from both songs are kept.</span>
      </div>
    </div>
  );
  const preview = (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
      <span style={label}>Preview</span>
      <Card padding={18}>
        <div style={{ font: 'var(--type-display-s)' }}>{name || 'Combined song'}</div>
        <div style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)', margin: '2px 0 14px' }}>Key of {k} · {items[0] ? items[0].song.time + ' · ' + items[0].song.bpm + ' BPM' : ''}</div>
        {items.map((x, i) => (
          <div key={i}>
            <div style={{ font: 'var(--type-caption)', color: 'var(--text-tertiary)', marginBottom: 2 }}>from {x.song.title}</div>
            <ChordChart sections={[{ label: x.sec.label, note: x.sec.note, lines: x.sec.lines }]} transpose={PE.ki(k) - PE.ki(x.song.key)} flats={flats} size={16} />
          </div>
        ))}
      </Card>
    </div>
  );
  return (
    <div style={{ height: '100%', overflow: 'auto', background: 'var(--bg-app)' }}>
      <NavBar safeTop={wide ? 28 : 54} large={false} title="Combine songs" backLabel="Library" onBack={back} trailing={<Button size="sm" onClick={save} disabled={!items.length}>Save</Button>} />
      <div style={{ padding: '8px 16px 60px', display: 'grid', gridTemplateColumns: wide ? 'minmax(0,1fr) minmax(0,1fr)' : 'minmax(0,1fr)', gap: 20, alignItems: 'start' }}>{editor}{preview}</div>
    </div>
  );
}
window.MergeScreen = MergeScreen;
})();
