(() => {
const { NavBar, IconButton, SearchField, ListGroup, SongRow, ListRow, Sheet, Badge, GroupChips, GroupTag, FreeSongsMeter, Icon } = window.PraiseLineupDesignSystem_3c8864;
const KIND = { mine: 'Mine', band: 'The Wanderers', church: 'Riverside', starter: 'Songbook' };
function LibraryScreen({ go }) {
  const M = PL.mode();
  const [q, setQ] = React.useState('');
  const [chip, setChip] = React.useState('All');
  const [add, setAdd] = React.useState(false);
  const [to, setTo] = React.useState('Mine');
  const kinds = ['mine'].concat(M.groups).concat(['starter']);
  const all = (PL.custom || []).map(s => ({ ...s, g: 'mine' }))
    .concat(PL.bandSongs.map(s => ({ ...s, g: s.group })))
    .concat(PL.songs.map(s => ({ ...s, g: 'church' })))
    .concat(PL.library.filter(s => !PL.songs.some(x => x.id === s.id)).map(s => ({ ...s, g: s.starter ? 'starter' : 'church' })))
    .filter(s => kinds.includes(s.g) || (s.g === 'church' && M.solo && false));
  const want = Object.keys(KIND).find(k => KIND[k] === chip);
  const list = all.filter(s => (!want || s.g === want) && (s.title + s.artist + s.key).toLowerCase().includes(q.toLowerCase()));
  const toOpts = ['Mine'].concat(M.groups.map(g => KIND[g]));
  return (
    <div style={{ position: 'relative', height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} title="Library" trailing={<IconButton icon="plus" label="Add song" variant="tinted" size={36} onClick={() => setAdd(true)} />}>
        <div style={{ padding: '0 16px 12px', display: 'flex', flexDirection: 'column', gap: 10 }}>
          <SearchField value={q} onChange={setQ} placeholder="Title, artist or key" />
          <GroupChips label="Show" options={['All'].concat(kinds.map(k => k === 'starter' ? { value: KIND[k], label: KIND[k], icon: 'file-music' } : KIND[k]))} value={chip} onChange={setChip} />
        </div>
      </NavBar>
      <div style={{ paddingBottom: 120 }}>
        <ListGroup header={list.length + ' songs'}>
          {list.map(s => <SongRow key={s.g + s.id} title={s.title} artist={s.artist} keyName={s.key} time={s.time} tempo={s.bpm}
            trailing={<span style={{ display: 'flex', gap: 4 }}>{s.combined && <Badge tone="accent" icon="layers">Combined</Badge>}<GroupTag kind={s.g}>{s.g === 'mine' || s.g === 'starter' ? null : KIND[s.g]}</GroupTag></span>}
            onClick={() => s.sections && go('song', s.id)} />)}
        </ListGroup>
      </div>
      <Sheet open={add} title="Add song" onClose={() => setAdd(false)}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 8, padding: '0 4px 12px' }}>
          <span style={{ font: '600 13px/18px var(--font-sans)', color: 'var(--text-secondary)' }}>Add to</span>
          <GroupChips label="Add to" options={toOpts} value={to} onChange={setTo} />
        </div>
        <ListGroup inset={false}>
          <ListRow icon="clipboard-paste" title={<span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>Paste chords and lyrics<Badge tone="solid">New</Badge></span>} subtitle="Chords above the words, from any sheet" accessory="chevron" />
          <ListRow icon="pencil-line" iconBg="var(--linen-500)" title="Type ChordPro" subtitle="With a live preview and the credits" accessory="chevron" />
          <ListRow icon="file-down" iconBg="var(--sky-500)" title="Import song files" subtitle={to === 'Riverside' ? 'SongSelect PDFs or ChordPro files' : 'ChordPro files'} accessory="chevron" />
          <ListRow icon="layers" iconBg="var(--dawn-500)" title="Combine songs" subtitle="Sections from two songs, in one key" accessory="chevron" onClick={() => { setAdd(false); go('merge'); }} />
        </ListGroup>
        <div style={{ padding: '14px 4px 4px' }}>{to === 'Mine' ? <FreeSongsMeter used={8} /> : <span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Group songs never count toward your 30. Adding your own song gives the group its own copy.</span>}</div>
      </Sheet>
    </div>
  );
}
window.LibraryScreen = LibraryScreen;
})();
