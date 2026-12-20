(() => {
const { NavBar, IconButton, SearchField, ListGroup, SongRow, ListRow, Sheet, Badge, GroupChips, GroupTag, FreeSongsMeter, Icon, SegmentedControl } = window.PraiseLineupDesignSystem_3c8864;

// Library, libraries first (PRD 10). The home: one search across every library, Your groups (each group, then Mine), More songs (the Songbook
// while its switch is on; the licensed catalog only while its switch is on, for church groups) and one shelf below them, chosen in the left
// panel (Library home shows). One library: A to Z with letter sections and a letter index, or Recently added; its own search and tag chips.
// A person in only one group opens straight on that group's songs, and Just me on Mine; Back goes to the home.
const LOOK = {
  church: { icon: 'church', tile: 'var(--green-600)', tag: 'church', short: 'Riverside' },
  band: { icon: 'music-2', tile: 'var(--dawn-500)', tag: 'band', short: 'The Wanderers' },
  mine: { icon: 'user', tile: 'var(--linen-500)', tag: 'mine', short: 'Mine' },
  catalog: { icon: 'book-open', tile: 'var(--night-600)', tag: 'starter', short: 'Catalog' },
  songbook: { icon: 'file-music', tile: 'var(--sky-500)', tag: 'starter', short: 'Songbook' },
};
const withTags = s => ({ ...s, tags: s.tags || PL.songTags[s.id] || [] });
function songsOf(id) {
  const X = PL.libraryExtra;
  const list = id === 'church' ? PL.songs.concat(PL.library.filter(s => s.id === 'riverside'), X.church)
    : id === 'band' ? PL.bandSongs.filter(s => s.group === 'band').concat(X.band)
    : id === 'mine' ? PL.bandSongs.filter(s => s.group === 'mine').concat(X.mine, PL.custom || [])
    : id === 'catalog' ? X.catalog
    : PL.library.filter(s => s.starter).concat(X.songbook);
  return list.map(withTags);
}
// The libraries this person sees, in the order Library lists them and search ranks them: groups and Mine, then the catalog, then the Songbook.
function libraries() {
  const M = PL.mode();
  const name = id => ({ mine: 'Mine', catalog: 'Catalog', songbook: 'Songbook' })[id] || PL.GROUPS[id].name;
  const ids = M.groups.concat(['mine'], PL.catalogOn && M.groups.includes('church') ? ['catalog'] : [], ['songbook']);
  return ids.map(id => ({ id, name: name(id), ...LOOK[id], group: M.groups.includes(id), songs: songsOf(id) }));
}
const canAddTo = l => l.id === 'mine' || (l.group && PL.leader !== false);
const fold = t => t.replace(/^[’'"“‘]+/, '');
const byTitle = (a, b) => fold(a.title).localeCompare(fold(b.title));
const letterOf = s => { const c = fold(s.title).charAt(0).toUpperCase(); return /[A-Z]/.test(c) ? c : '#'; };
const matches = q => s => !q || (s.title + ' ' + s.artist + ' ' + s.key).toLowerCase().includes(q.toLowerCase());
const startAt = M => M.groups.length === 1 ? M.groups[0] : M.groups.length === 0 ? 'mine' : 'home';
// Where Library was left, per mode, so a song's Back and the tab bar come back to it, as an iOS tab keeps its place.
const memory = () => (PL.libNow && PL.libNow.mode === PL.modeName ? PL.libNow : (PL.libNow = { mode: PL.modeName }));

// In a list that mixes libraries, each song carries its library's tile, the same tile as the library's row on the home, so titles keep their room.
function LibMark({ l }) {
  return <span role="img" aria-label={l.name} title={l.name} style={{ width: 24, height: 24, borderRadius: 7, background: l.tile, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name={l.icon} size={14} /></span>;
}
function MixedRow({ l, s, go, index, noTag }) {
  return <SongRow index={index} title={s.title} artist={s.artist} keyName={s.key} time={s.time} tempo={s.bpm}
    trailing={noTag ? null : <LibMark l={l} />} onClick={() => s.sections && go('song', s.id)} />;
}
function TagChips({ tags, picked, setPicked }) {
  return (
    <div role="group" aria-label="Tags" style={{ display: 'flex', gap: 6, overflowX: 'auto', scrollbarWidth: 'none', padding: '1px 1px 2px' }}>
      {tags.map(t => { const on = picked.includes(t); return (
        <button key={t} type="button" aria-pressed={on} onClick={() => setPicked(on ? picked.filter(x => x !== t) : picked.concat([t]))}
          style={{ flex: '0 0 auto', display: 'inline-flex', alignItems: 'center', gap: 4, height: 32, padding: '0 12px', borderRadius: 999, border: 0, cursor: 'pointer',
            font: '600 13px/1 var(--font-sans)', background: on ? 'var(--accent)' : 'var(--surface-sunken)', color: on ? 'var(--text-on-accent)' : 'var(--text-primary)' }}>
          {on && <Icon name="check" size={13} />}{t}</button>); })}
    </div>
  );
}
// The letter index on the right edge: one letter per section, tap to jump (iOS List sectionIndexLabel).
function LetterIndex({ letters, jump }) {
  return (
    <nav aria-label="Letters" style={{ position: 'absolute', top: 150, bottom: 96, right: 0, width: 18, display: 'flex', flexDirection: 'column', justifyContent: 'center', alignItems: 'center', zIndex: 5 }}>
      {letters.map(L => <button key={L} type="button" onClick={() => jump(L)} style={{ border: 0, background: 'none', padding: '1px 0', width: 18, cursor: 'pointer', font: '600 11px/13px var(--font-sans)', color: 'var(--accent)' }}>{L}</button>)}
    </nav>
  );
}

function Shelf({ libs, go }) {
  const kind = PL.shelf || 'Recently opened';
  const M = PL.mode();
  const find = ([lid, sid]) => { const l = libs.find(x => x.id === lid); const s = l && l.songs.find(x => x.id === sid); return s ? { l, s } : null; };
  if (kind === 'Recently opened' || kind === 'Recently added') {
    const rows = (kind === 'Recently opened' ? PL.recentOpened : PL.recentAdded).map(find).filter(Boolean);
    if (!rows.length) return null;
    return <ListGroup header={kind} footer={kind === 'Recently opened' ? 'The charts you opened last, kept on this iPhone only.' : 'The songs added last to your libraries, newest first.'}>
      {rows.map(({ l, s }) => <MixedRow key={l.id + s.id} l={l} s={s} go={go} />)}
    </ListGroup>;
  }
  if (kind === 'Coming up') {
    if (M.solo) return null;
    // The next date: the band's gig on Friday when there is a band, else Sunday's service (as the first tab shows it).
    const gig = M.groups.includes('band');
    const ids = gig ? PL.gig.sets.flat() : PL.songs.map(s => s.id);
    const lid = gig ? 'band' : 'church';
    const l = libs.find(x => x.id === lid);
    const when = gig ? 'Friday 6 November' : 'Sunday 8 November';
    return <ListGroup header={'Coming up · ' + when} footer={'The setlist of your next date, as on the ' + M.tab + ' tab.'}>
      {ids.map((id, i) => { const s = l.songs.find(x => x.id === id) || PL.findSong(id); const own = libs.find(x => x.songs.some(y => y.id === id)) || l; return <MixedRow key={id} index={i + 1} l={own} s={s} go={go} noTag={own.id === lid} />; })}
    </ListGroup>;
  }
  return null;
}

function Results({ libs, q, go, open }) {
  const hits = libs.map(l => ({ l, songs: l.songs.filter(matches(q)).sort(byTitle) })).filter(h => h.songs.length);
  if (!hits.length) return <ListGroup><div style={{ padding: '16px', font: 'var(--type-body)', color: 'var(--text-secondary)' }}>No songs match “{q}”.</div></ListGroup>;
  if ((PL.searchStyle || 'By library') === 'One list') {
    const all = hits.flatMap(h => h.songs.map(s => ({ l: h.l, s })));
    return <ListGroup header={all.length + (all.length === 1 ? ' song' : ' songs')}>{all.map(({ l, s }) => <MixedRow key={l.id + s.id} l={l} s={s} go={go} />)}</ListGroup>;
  }
  return hits.map(({ l, songs }) => (
    <ListGroup key={l.id} header={<span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}><Icon name={l.icon} size={14} />{l.name + ' · ' + songs.length}</span>}>
      {songs.slice(0, 4).map(s => <SongRow key={s.id} title={s.title} artist={s.artist} keyName={s.key} time={s.time} tempo={s.bpm} onClick={() => s.sections && go('song', s.id)} />)}
      {songs.length > 4 && <ListRow title={<span style={{ color: 'var(--accent)', fontWeight: 600 }}>{'See all ' + songs.length + ' in ' + l.name}</span>} accessory="chevron" onClick={() => open(l.id, q)} />}
    </ListGroup>
  ));
}

function Home({ libs, go, open, sidebar, onAdd, q, setQ }) {
  const groups = libs.filter(l => l.group || l.id === 'mine');
  const more = libs.filter(l => !l.group && l.id !== 'mine');
  const M = PL.mode();
  return (
    <>
      <NavBar safeTop={54} title="Library" trailing={<IconButton icon="plus" label="Add song" variant="tinted" size={36} onClick={onAdd} />}>
        <div style={{ padding: '0 16px 12px' }}><SearchField value={q} onChange={setQ} placeholder="Search all libraries" /></div>
      </NavBar>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 22, paddingBottom: 120 }}>
        {q ? <Results libs={libs} q={q} go={go} open={open} /> : <>
          {!sidebar && <ListGroup header={M.groups.length ? 'Your groups' : 'Your songs'} footer="Hold Mine to give it your own name.">
            {groups.map(l => <ListRow key={l.id} icon={l.icon} iconBg={l.tile} title={l.name} subtitle={l.songs.length + ' songs'} accessory="chevron" onClick={() => open(l.id)} />)}
          </ListGroup>}
          {!sidebar && <ListGroup header="More songs">
            {more.map(l => <ListRow key={l.id} icon={l.icon} iconBg={l.tile} title={l.name} subtitle={l.id === 'catalog' ? l.songs.length + ' songs licensed for churches' : l.songs.length + ' songs anyone may play'} accessory="chevron" onClick={() => open(l.id)} />)}
          </ListGroup>}
          <Shelf libs={libs} go={go} />
          {sidebar && (PL.shelf === 'Only libraries' || (PL.shelf === 'Coming up' && M.solo)) && <div style={{ padding: '24px 32px', textAlign: 'center', font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>Pick a library on the left, or search them all.</div>}
        </>}
      </div>
    </>
  );
}

function OneLibrary({ l, go, back, onAdd, st, set, scroller }) {
  const tags = [...new Set(l.songs.flatMap(s => s.tags))];
  const picked = st.picked.filter(t => tags.includes(t));
  const rows = l.songs.filter(matches(st.q)).filter(s => picked.every(t => s.tags.includes(t)));
  const az = st.order !== 'Recently added';
  const sorted = az ? rows.slice().sort(byTitle) : rows.slice().reverse();
  const sections = az && !st.q ? sorted.reduce((acc, s) => { const L = letterOf(s); const last = acc[acc.length - 1]; if (last && last[0] === L) last[1].push(s); else acc.push([L, [s]]); return acc; }, []) : null;
  const row = s => <SongRow key={s.id} title={s.title} artist={s.artist} keyName={s.key} time={s.time} tempo={s.bpm}
    trailing={s.combined ? <Badge tone="accent" icon="layers">Combined</Badge> : null} onClick={() => s.sections && go('song', s.id)} />;
  const empty = st.q ? 'No songs match “' + st.q + '”.' : picked.length ? 'No songs have every tag you picked.' : 'No songs here yet.';
  return (
    <>
      <div ref={scroller} style={{ position: 'relative', height: '100%', overflow: 'auto' }}>
      <NavBar safeTop={54} title={l.name} backLabel="Library" onBack={back}
        trailing={canAddTo(l) ? <IconButton icon="plus" label={'Add song to ' + l.name} variant="tinted" size={36} onClick={onAdd} /> : null}>
        <div style={{ padding: '0 16px 12px', display: 'flex', flexDirection: 'column', gap: 10 }}>
          <SearchField value={st.q} onChange={v => set({ q: v })} placeholder={'Search ' + l.name} />
          <SegmentedControl size="sm" options={['A to Z', 'Recently added']} value={az ? 'A to Z' : 'Recently added'} onChange={v => set({ order: v })} />
          {tags.length > 0 && <TagChips tags={tags} picked={picked} setPicked={p => set({ picked: p })} />}
        </div>
      </NavBar>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 18, padding: sections ? '0 14px 120px 0' : '0 0 120px' }}>
        {!rows.length ? <ListGroup><div style={{ padding: 16, font: 'var(--type-body)', color: 'var(--text-secondary)' }}>{empty}</div></ListGroup>
          : sections ? sections.map(([L, list]) => <div key={L} data-letter={L}><ListGroup header={L}>{list.map(row)}</ListGroup></div>)
          : <ListGroup header={az ? rows.length + ' songs' : 'Newest first · ' + rows.length + ' songs'}>{sorted.map(row)}</ListGroup>}
      </div>
      </div>
      {sections && sections.length > 1 && <LetterIndex letters={sections.map(([L]) => L)} jump={L => { const el = scroller.current && scroller.current.querySelector('[data-letter="' + L + '"]'); if (el) scroller.current.scrollTop = el.offsetTop - 8; }} />}
    </>
  );
}

// Add song: two rows with one pattern (Import a chord sheet, Create a song), each opening a short menu, then Pick from the Songbook.
// The app reads each import by what is inside it, so no row asks for a file type. Paste is a panel row because iOS's system Paste button is a view and a menu holds only actions.
function AddItem({ children }) { return <div>{children}</div>; }
function AddRow({ first, icon, volt, title, subtitle, open, onClick, small, children }) {
  return (
    <div onClick={onClick} role={onClick ? 'button' : undefined} tabIndex={onClick ? 0 : undefined} aria-expanded={open} aria-label={title} style={{ display: 'flex', alignItems: 'center', gap: 12, minHeight: 56, padding: small ? '8px 14px' : '8px 16px', cursor: onClick ? 'pointer' : undefined, borderTop: first ? 'none' : '0.5px solid var(--separator)' }}>
      <span style={{ width: volt ? 40 : 30, height: volt ? 40 : 30, borderRadius: volt ? 12 : 8, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', background: volt ? 'var(--accent-fill, var(--accent))' : icon.bg, color: volt ? 'var(--text-on-accent)' : '#fff' }}><Icon name={icon.name} size={volt ? 22 : 18} color="currentColor" /></span>
      <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
        <span style={{ font: 'var(--type-body)', color: 'var(--text-primary)' }}>{title}</span>
        <span style={{ font: 'var(--type-subhead)', color: 'var(--text-secondary)' }}>{subtitle}</span>
      </div>
      {children}
      {open !== undefined && <Icon name={open ? 'chevron-up' : 'chevron-down'} size={18} color="var(--text-tertiary)" />}
    </div>
  );
}

function AddSheet({ open, onClose, go, to, setTo, libs }) {
  const [menu, setMenu] = React.useState(null);
  React.useEffect(() => { if (!open) setMenu(null); }, [open]);
  const toOpts = ['Mine'].concat(libs.filter(l => l.group && canAddTo(l)).map(l => l.name));
  const flip = m => setMenu(menu === m ? null : m);
  const panel = { margin: '4px 16px 8px 58px', background: 'var(--surface-raised)', border: '1px solid var(--border-subtle)', borderRadius: 16, boxShadow: '0 6px 24px rgba(0,0,0,.14)', overflow: 'hidden' };
  return (
    <Sheet open={open} title="Add song" onClose={onClose}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8, padding: '0 4px 12px' }}>
        <span style={{ font: '600 13px/18px var(--font-sans)', color: 'var(--text-secondary)' }}>Add to</span>
        <GroupChips label="Add to" options={toOpts} value={to} onChange={setTo} />
      </div>
      <ListGroup inset={false}>
        <AddRow first icon={{ name: 'file-music', bg: 'var(--sky-500)' }} title="Pick from the Songbook" subtitle="Free songs, ready to play: hymns and more" onClick={() => { onClose(); go('library', 'songbook'); }}><Icon name="chevron-right" size={18} color="var(--text-tertiary)" /></AddRow>
        <AddItem>
          <AddRow volt icon={{ name: 'download' }} title="Import a chord sheet" subtitle="One you already have" open={menu === 'import'} onClick={() => flip('import')} />
          {menu === 'import' && <div style={panel}>
            <AddRow first small icon={{ name: 'file-text', bg: 'var(--sky-500)' }} title="Files" subtitle="PDF, Word, text, ChordPro or OnSong" />
            <AddRow small icon={{ name: 'image', bg: 'var(--sky-500)' }} title="Photos" subtitle="A picture of a chord sheet" />
            <AddRow small icon={{ name: 'camera', bg: 'var(--sky-500)' }} title="Scan with the camera" subtitle="Paper; pages scanned together are one song" />
            <AddRow small icon={{ name: 'clipboard-paste', bg: 'var(--sky-500)' }} title="Paste" subtitle="Text, a picture or a PDF you copied"><span style={{ minHeight: 44, padding: '0 16px', borderRadius: 'var(--radius-pill)', background: 'var(--accent-fill, var(--accent))', color: 'var(--text-on-accent)', font: '600 15px/44px var(--font-sans)', flexShrink: 0 }}>Paste</span></AddRow>
          </div>}
        </AddItem>
        <AddItem>
          <AddRow icon={{ name: 'pencil-line', bg: 'var(--look-green-solid)' }} title="Create a song" subtitle="Write one, or combine two" open={menu === 'create'} onClick={() => flip('create')} />
          {menu === 'create' && <div style={panel}>
            <AddRow first small icon={{ name: 'pencil-line', bg: 'var(--look-green-solid)' }} title="Write it" subtitle="Chords above the words, or ChordPro" />
            <AddRow small icon={{ name: 'layers', bg: 'var(--dawn-500)' }} title="Combine songs" subtitle="Sections from two songs, in one key" onClick={() => { onClose(); go('merge'); }} />
          </div>}
        </AddItem>
      </ListGroup>
      <div style={{ padding: '14px 4px 4px' }}>{to === 'Mine' ? <FreeSongsMeter used={8} /> : <span style={{ font: 'var(--type-footnote)', color: 'var(--text-secondary)' }}>Group songs never count toward your 30. Adding your own song gives the group its own copy.</span>}</div>
    </Sheet>
  );
}

// at: 'home' or a library id. On iPhone, and on iPad with the libraries in the songs column, Library moves between them itself.
// On iPad with the libraries in the sidebar, the sidebar picks (props at and sidebar), and the home shows only search and the shelf.
function LibraryScreen({ go, arg, at: atProp, sidebar, onOpen }) {
  const M = PL.mode();
  const mem = memory();
  const fromArg = arg && arg.charAt(0) === '?' ? { at: 'home', hq: arg.slice(1) } : arg ? { at: arg } : null;
  const [st, setSt] = React.useState(() => {
    const base = { at: mem.at || startAt(M), hq: '', q: mem.q || '', order: 'A to Z', picked: [] };
    const s = fromArg ? { ...base, ...fromArg, q: '' } : base;
    if (PL.libQuery) { s.q = PL.libQuery; PL.libQuery = null; }
    mem.at = s.at; mem.q = s.q;
    return s;
  });
  const [add, setAdd] = React.useState(false);
  const [to, setTo] = React.useState('Mine');
  const scroller = React.useRef(null);
  const at = atProp || st.at;
  const set = patch => setSt(o => { const n = { ...o, ...patch }; mem.at = n.at; mem.q = n.q; return n; });
  React.useEffect(() => { if (scroller.current) scroller.current.scrollTop = 0; }, [at, st.order]);
  const libs = libraries();
  const l = libs.find(x => x.id === at);
  const open = (id, q) => {
    if (onOpen) { PL.libQuery = q || null; onOpen(id); return; }
    set({ at: id, q: q || '', order: 'A to Z', picked: [] });
  };
  const startAdd = target => { setTo(target && canAddTo(target) && target.id !== 'mine' ? target.name : 'Mine'); setAdd(true); };
  return (
    <div style={{ position: 'relative', height: '100%' }}>
      {l ? <OneLibrary key={l.id} l={l} go={go} back={sidebar ? undefined : () => set({ at: 'home' })} onAdd={() => startAdd(l)} st={st} set={set} scroller={scroller} />
        : <div ref={scroller} style={{ position: 'relative', height: '100%', overflow: 'auto' }}>
          <Home libs={libs} go={go} open={open} sidebar={sidebar} onAdd={() => startAdd(null)} q={st.hq} setQ={v => set({ hq: v })} />
        </div>}
      <AddSheet open={add} onClose={() => setAdd(false)} go={go} to={to} setTo={setTo} libs={libs} />
    </div>
  );
}
Object.assign(window, { LibraryScreen, PLLibraries: libraries });
})();
