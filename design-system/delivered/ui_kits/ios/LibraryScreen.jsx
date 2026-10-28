(() => {
const { NavBar, IconButton, SearchField, SegmentedControl, ListGroup, SongRow, ListRow, Sheet, Badge } = window.PraiseEverywhereDesignSystem_881344;
function LibraryScreen({ go }) {
  const [q, setQ] = React.useState('');
  const [f, setF] = React.useState('All');
  const [add, setAdd] = React.useState(false);
  const list = (window.PE.custom || []).concat(window.PE.library).filter(s => (f === 'All' || (f === 'Starter' ? s.starter : !s.starter)) && (s.title + s.artist + s.key).toLowerCase().includes(q.toLowerCase()));
  return (
    <div style={{ position: 'relative', height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} title="Library" trailing={<IconButton icon="plus" label="Add song" variant="tinted" size={36} onClick={() => setAdd(true)} />}>
        <div style={{ padding: '0 16px 12px', display: 'flex', flexDirection: 'column', gap: 10 }}>
          <SearchField value={q} onChange={setQ} placeholder="Title, artist or key" />
          <SegmentedControl size="sm" options={['All', 'Church', 'Starter']} value={f} onChange={setF} />
        </div>
      </NavBar>
      <div style={{ paddingBottom: 120 }}>
        <ListGroup header={list.length + ' songs'}>
          {list.map(s => <SongRow key={s.id} title={s.title} artist={s.artist} keyName={s.key} time={s.time} tempo={s.bpm} starter={s.starter} trailing={s.combined ? <Badge tone="accent" icon="layers">Combined</Badge> : null} onClick={() => s.sections && go('song', s.id)} />)}
        </ListGroup>
      </div>
      <Sheet open={add} title="Add song" onClose={() => setAdd(false)}>
        <ListGroup inset={false}>
          <ListRow icon="pencil-line" title="Type or paste" subtitle="ChordPro with a live preview" accessory="chevron" />
          <ListRow icon="file-down" iconBg="var(--sky-500)" title="Import ChordPro files" subtitle="From Files or any app that shares ChordPro" accessory="chevron" />
          <ListRow icon="layers" iconBg="var(--dawn-500)" title="Combine songs" subtitle="Take sections from two songs, like one's chorus and another's verses" accessory="chevron" onClick={() => { setAdd(false); go('merge'); }} />
        </ListGroup>
      </Sheet>
    </div>
  );
}
window.LibraryScreen = LibraryScreen;
})();
