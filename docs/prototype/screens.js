/* PraiseLineup wireframe prototype: data, state and the 23 screens + 8 concept pages.
   Sample content comes only from PRD 7.5. Everything is fake except key spelling, capo shapes,
   Nashville numbers, tap tempo and the ready counts. Nothing is saved. */

const SH = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const FL = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
const KEYS = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
const FLATK = ['F', 'Bb', 'Eb', 'Ab', 'Db'];
const ix = n => { const i = SH.indexOf(n); return i < 0 ? FL.indexOf(n) : i; };
const spell = (i, k) => (FLATK.includes(k) ? FL : SH)[((i % 12) + 12) % 12];
const keyAt = (k, d) => KEYS[((ix(k) + d) % 12 + 12) % 12];
const tr = (c, from, to) => { const m = c.match(/^([A-G][#b]?)(.*)$/); return spell(ix(m[1]) + ix(to) - ix(from), to) + m[2]; };
const DEG = ['1', 'b2', '2', 'b3', '3', '4', 'b5', '5', 'b6', '6', 'b7', '7'];
const nash = (c, base) => { const m = c.match(/^([A-G][#b]?)(.*)$/); return DEG[((ix(m[1]) - ix(base)) % 12 + 12) % 12] + m[2]; };
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

/* PRD 7.5 lineup. Index = song id; S.ord is the lineup order. */
const SONGS = [
  { t: 'Holy, Holy, Holy', k: 'D', ts: '4/4', bpm: 92, pages: 1, arr: 'V1 V2 V3', l: ['[D]Holy, holy, [Bm]holy! [G]Lord God Al[D]mighty!', '[D]Early in the [A]morning our [D]song shall [A]rise to [D]Thee'] },
  { t: 'Come Thou Fount', k: 'D', ts: '3/4', bpm: 90, pages: 1, arr: 'V1 V2 V3', l: ['[D]Come, Thou Fount of [G]every [D]blessing', '[D]Tune my heart to [A]sing Thy [D]grace'] },
  { t: 'Be Thou My Vision', k: 'D', ts: '3/4', bpm: 84, pages: 1, arr: 'V1 V2 V3 V4', l: ['[D]Be Thou my [G]Vision, O [D]Lord of my [G]heart', '[G]Naught be all [D]else to me, [Bm]save that Thou [A]art'] },
  { t: 'It Is Well with My Soul', k: 'C', ts: '4/4', bpm: 76, pages: 2, arr: 'V1 V2 V3', l: ['When [C]peace like a [F]river at[C]tendeth my way', 'When [C]sorrows like [Am]sea [D7]billows [G]roll'] },
  { t: 'Amazing Grace', k: 'G', ts: '3/4', bpm: 72, pages: 1, arr: 'V1 V2 V3', l: ['A[G]mazing [G7]grace, how [C]sweet the [G]sound', 'That [G]saved a [Em]wretch like [D]me'] },
  { t: 'Rock of Ages', k: 'G', ts: '3/4', bpm: 66, pages: 1, arr: 'V1', l: ['[G]Rock of A[C]ges, cleft for [G]me', '[G]Let me [D]hide my[G]self in Thee'] },
];
const CH = {
  4: { credit: 'John Newton · Public domain · CCLI song 000000 (sample) · Riverside Church licence 000000 (sample)', verses: [
    ['Verse 1', ['A[G]mazing [G7]grace, how [C]sweet the [G]sound', 'That [G]saved a [Em]wretch like [D]me', 'I [G]once was [G7]lost, but [C]now am [G]found', 'Was [Em]blind, but [D]now I [G]see']],
    ['Verse 2', ["'Twas [G]grace that [G7]taught my [C]heart to [G]fear", 'And [G]grace my [Em]fears re[D]lieved', 'How [G]precious [G7]did that [C]grace ap[G]pear', 'The [Em]hour I [D]first be[G]lieved']],
    ['Verse 3', ['Through [G]many [G7]dangers, [C]toils and [G]snares', 'I [G]have al[Em]ready [D]come', "'Tis [G]grace hath [G7]brought me [C]safe thus [G]far", 'And [Em]grace will [D]lead me [G]home']]] },
  3: { credit: 'Horatio Spafford (words), Philip Bliss (tune) · Public domain · CCLI song 000000 (sample)', verses: [
    ['Verse 1', ['When [C]peace like a [F]river at[C]tendeth my [G]way', 'When [C]sorrows like [Am]sea [D7]billows [G]roll', 'What[C]ever my [F]lot, Thou hast [C]taught me to [G]say', 'It is [C]well, [Am]it is [G]well with my [C]soul']],
    ['Verse 2', ['Though [C]Satan should [F]buffet, though [C]trials should [G]come', 'Let this [C]blessed as[Am]surance [D7]con[G]trol', 'That [C]Christ hath re[F]garded my [C]helpless e[G]state', 'And hath [C]shed His own [Am]blood for my [G]soul']],
    ['Verse 3', ['My [C]sin, oh the [F]bliss of this [C]glorious [G]thought', 'My [C]sin, not in [Am]part but the [G]whole', 'Is [C]nailed to the [F]cross and I [C]bear it no [G]more', 'Praise the [C]Lord, praise the [Am]Lord, O my [G]soul']]] },
};
const DIA = { C: ['x32010', '032010'], G: ['320003', '210003'], G7: ['320001', '320001'], Em: ['022000', '023000'], D: ['xx0232', '000132'], A: ['x02220', '001230'], A7: ['x02020', '002030'], E: ['022100', '023100'], Am: ['x02210', '002310'], D7: ['xx0212', '000213'], Bm: ['x24432', '013421', 2], F: ['133211', '134211', 1], 'F#m': ['244222', '134111', 2], B7: ['x21202', '021304'] };
const PEOPLE = [['Anna', 'leader', 'acoustic guitar'], ['Daniel', 'member', 'keys'], ['Ruth', 'member', 'drums'], ['Mark', 'member', 'bass'], ['Esther', 'member', 'vocals']];
const ROLES = { leader: ['Anna', 'leader', 'acoustic guitar'], member: ['Esther', 'member', 'vocals'], owner: ['Roj', 'owner', 'owner and leader'] };
const ROCK = '{title: Rock of Ages}\n{lyricist: Augustus Toplady}\n{key: G}\n{tempo: 66}\n{time: 3/4}\n{start_of_verse}\n[G]Rock of A[C]ges, cleft for [G]me\n[G]Let me [D]hide my[G]self in Thee\n{end_of_verse}';

/* ---------- state ---------- */
const TOP_KEYS = ['off', 'style', 'hints', 'dev', 'map'];
const initial = () => ({
  v: 'welcome', role: 'leader', off: false, dev: 'phone', style: 'clean', hints: 'on', map: false,
  sv: {}, ord: [0, 1, 2, 3, 4], ready: [true, true, false, true, false], pub: false, church: true,
  K: SONGS.map(s => ({ team: s.k, mine: null, capo: 0 })), ci: 4, ps: 4, st: 0, pg: 0, cpg: 0,
  lyr: false, nash: false, notesOn: true, cols: 'auto', size: 0, fit: true, sheet: null, pend: null, chord: null, alt: 0,
  metro: false, tempo: 72, mts: '4/4', accent: true, countIn: true, scroll: false, taps: [],
  myNotes: {}, noteDraft: null, app: 'light', stageLight: false, stageMenu: false,
  age: false, copied: false, pasted: false, cred: false, saved: false, posted: false, ptype: 'prayer', keep: false,
  pray: { mine: 0, ruth: 3 }, prayed: {}, queue: true, mrole: [1, 0, 0, 0, 0], month: 0, rota: {},
  file: false, play: false, A: 20, B: 65, akey: 0, atempo: 100, str: 0, chip: 0, notif: false,
  toast: '', flow: null, step: 0, done: false, filter: 'all', notifs: [true, true, true], cal: false,
  wfs: 0, txt: 0, admin: [true, false, true], adminV: 1, chordFrom: null,
});
const S = initial();
// biome-ignore lint/correctness/noUnusedVariables: flows.js and index.html call it
function resetState(over) {
  const keep = {}; TOP_KEYS.forEach(k => { keep[k] = S[k]; });
  Object.keys(S).forEach(k => { delete S[k]; });
  Object.assign(S, initial(), keep, over || {});
}
const L = () => S.role !== 'member';
const who = () => ROLES[S.role];
const ck = () => S.K[S.ci];
const shown = () => ck().mine || ck().team;
const shapeKey = () => keyAt(shown(), -ck().capo);
const nReady = () => S.ready.filter(Boolean).length;
const LINEUP = () => S.ord.map(i => ({ i, s: SONGS[i] }));
const isPad = () => S.dev === 'ipad' && (S.v === 'chart' || S.v === 'stage');
const beats = () => parseInt(S.v === 'metro' ? S.mts : SONGS[S.ci].ts, 10) || 3;

/* ---------- small building blocks ---------- */
const b = (a, label, cls) => `<button${cls ? ` class="${cls}"` : ''} data-a="${a}">${label}</button>`;
const ph = (label, h, extra) => `<div class="pw-ph" style="height:${h}px;${extra || ''}"><span>${label}</span></div>`;
const skel = (n, w) => Array.from({ length: n }, (_, i) => `<div class="pw-skel" style="width:${(w || 60) + ((i * 37) % 35)}%"></div>`).join('');
const sw = (a, on, label) => `<button class="pw-swrow" data-a="${a}" aria-pressed="${on}"><span>${label}</span><i class="pw-sw${on ? ' on' : ''}"></i></button>`;
const seg = (items, cur) => `<div class="pw-sg2">${items.map(([a, l, v]) => `<button data-a="${a}" aria-pressed="${v === cur}">${l}</button>`).join('')}</div>`;
const field = (label, val, hint) => `<div class="pw-fld"><small>${label}</small><div>${val}</div>${hint ? `<em>${hint}</em>` : ''}</div>`;
const sec = (t, r) => `<div class="pw-sec"><span>${t}</span>${r || ''}</div>`;
const lead = (t, sub) => `<h5 class="pw-lt">${t}</h5>${sub ? `<p class="pw-sub">${sub}</p>` : ''}`;
const nb = (back, label, right) => `<div class="pw-nb">${back ? b(back, `&#8249; ${label}`) : '<span></span>'}${right || '<span></span>'}</div>`;
const offBadge = () => (S.off ? '<span class="pw-off">Offline</span>' : '');

function status(dark) {
  return `<div class="pw-status"${dark ? ' style="position:absolute;top:0;left:0;right:0;color:#ddd;z-index:2"' : ''}><span>9:41</span><span>${offBadge()}</span></div>`;
}
const TAB_OF = { welcome: 0, choose: 0, create: 0, join: 0, invite: 0, sunday: 'sunday', lineup: 'sunday', editor: 'sunday', stage: 0, songs: 'songs', chart: 'songs', songedit: 'songs', plist: 'plist', practice: 'plist', audio: 'plist', tuner: 'plist', metro: 'plist', feed: 'feed', newpost: 'feed', rota: 'feed', members: 'feed', settings: 'settings', admin: 'settings' };
const TABS = [['sunday', 'Sunday'], ['songs', 'Library'], ['plist', 'Practice'], ['feed', 'Team'], ['settings', 'Settings']];
function tabs() {
  const cur = TAB_OF[S.v];
  if (!cur) return '';
  if (isPad()) {
    return `<nav class="pw-side">${TABS.map(([a, t]) => `<button data-a="go:${a}" aria-current="${a === cur}"><i></i>${t}</button>`).join('')}</nav>`;
  }
  return `<nav class="pw-tabs">${TABS.map(([a, t]) => `<button data-a="go:${a}" aria-current="${a === cur}"><i></i>${t}</button>`).join('')}</nav>`;
}
const overlay = () => (S.sheet ? `<div class="pw-scrim" data-a="close"></div>${sheet()}` : '');
const page = (body, o) => {
  o = o || {};
  const inner = `${status()}<div class="pw-main"${o.style ? ` style="${o.style}"` : ''}>${body}</div>${overlay()}`;
  return o.notabs ? inner : (isPad() ? `<div class="pw-ipad">${tabs()}<div class="pw-detail">${inner}</div></div>` : inner + tabs());
};

/* ---------- song text ---------- */
function line(src, i, mode, lp) {
  const base = SONGS[i].k, K = S.K[i];
  const sk = keyAt(K.mine || K.team, -K.capo);
  let html = '', ch = '';
  src.split(/(\[[^\]]+\])/).forEach(p => {
    if (!p) return;
    if (p[0] === '[') { ch = p.slice(1, -1); return; }
    const c = ch ? tr(ch, base, sk) : '';
    const label = c && S.nash ? nash(ch, base) : c;
    let chtml = '&nbsp;';
    if (c && mode === 'tap') chtml = `<button data-a="chord:${c}">${esc(label)}</button>`;
    else if (c && lp) chtml = `<span data-lp="${c}">${esc(label)}</span>`;
    else if (c) chtml = esc(label);
    html += `<span class="pw-sg"><span class="pw-ch">${chtml}</span><span class="pw-ly">${esc(p)}</span></span>`;
    ch = '';
  });
  return html;
}
function toolbar() {
  const k = ck();
  return `<div class="pw-tool"><button data-a="sheet:key">Key ${shown()}</button><button data-a="sheet:capo">Capo ${k.capo}</button>`
    + `<button data-a="lyr" aria-pressed="${S.lyr}">Lyrics only</button><button data-a="metro" aria-pressed="${S.metro}">&#9833; Click</button>`
    + `<button data-a="sheet:text">Aa</button><button data-a="notes" aria-pressed="${S.notesOn}">Notes</button><button data-a="nash" aria-pressed="${S.nash}">1 4 5</button></div>`;
}
function badges() {
  const k = ck(), s = SONGS[S.ci];
  let o = '';
  if (k.mine && k.mine !== k.team) o += `<div class="pw-badge">Not the team key · team plays ${k.team} ${b('teamkey', `Back to ${k.team}`)}</div>`;
  if (k.capo) o += `<div class="pw-badge">Capo ${k.capo}: play ${shapeKey()} shapes, sounds in ${shown()}</div>`;
  if (S.tempo !== s.bpm) o += `<div class="pw-badge">Practising at ${S.tempo}, team tempo ${s.bpm}</div>`;
  return o;
}
function chartBody() {
  const c = CH[S.ci] || { verses: [['Verse 1', SONGS[S.ci].l]], credit: 'Public domain · CCLI song 000000 (sample)' };
  const long = S.sv.chart === 'long' && CH[S.ci];
  const two = S.cols === '2' || (S.cols === 'auto' && isPad());
  const fs = (isPad() ? 14 : 13) + S.size * 1.5 - (two && !isPad() ? 2 : 0);
  let verses = c.verses.map((v, vi) => [v, vi]);
  if (long) verses = S.cpg === 0 ? verses.slice(0, 2) : verses.slice(2);
  let h = `<div class="pw-chart${two ? ' c2' : ''}${S.lyr ? ' lyr' : ''}" style="font-size:${fs}px">`;
  verses.forEach(([v, vi]) => {
    h += `<div class="pw-vs"><div class="pw-vh">${v[0]}${S.notesOn && vi === 2 && S.ci === 4 ? '<span class="pw-note">softly here · shared by Anna</span>' : ''}</div>`;
    v[1].forEach((l, li) => {
      const key = `${S.ci}.${vi}.${li}`;
      h += `<span class="pw-ln" data-a="line:${vi}.${li}">${line(l, S.ci, 'tap')}${S.notesOn && S.myNotes[key] ? ` <span class="pw-note">${esc(S.myNotes[key])} · mine</span>` : ''}</span>`;
    });
    h += '</div>';
  });
  h += '</div>';
  if (long) h += `<div class="pw-pager">${b('cpg:-1', '&#8249; Page')} <span>Page ${S.cpg + 1} of 2 · too long to fit</span> ${b('cpg:1', 'Page &#8250;')}</div>`;
  return h + `<div class="pw-cred">${esc(c.credit)}</div>`;
}
function metroBar() {
  const n = beats();
  const lights = Array.from({ length: n }, (_, i) => `<i${i === 0 ? ' class="a"' : ''}></i>`).join('');
  return `<div class="pw-metro"><div class="r">${b('metro', '&#9632; Stop')}<span>${b('tempo:-4', '&#8722;')} <b>${S.tempo}</b> BPM ${b('tempo:4', '+')}</span>${b('tap', 'Tap')}<span>${S.v === 'chart' || S.v === 'practice' ? SONGS[S.ci].ts : S.mts}</span></div>`
    + `<div class="r" style="margin-top:6px"><span class="pw-lights" id="pw-lights">${lights}</span><span id="pw-ci">${S.countIn ? 'Count-in · 1 bar' : 'Starting'}</span>${b('scroll', `Auto-scroll · slow ${S.scroll ? '(on)' : '(off)'}`, S.scroll ? 'on' : '')}</div></div>`;
}
function chartView(mode) {
  const s = SONGS[S.ci], pad = isPad(), dk = S.app === 'dark';
  let h = `<div class="pw-nb">${b(mode === 'practice' ? 'go:plist' : (S.flowBack || 'go:sunday'), '&#8249; ' + (mode === 'practice' ? 'Practice' : 'Back'))}<span class="pw-sub">${mode === 'practice' ? 'Practice song' : `Song ${S.ord.indexOf(S.ci) + 1} of 5`}</span>${L() && mode === 'chart' ? b('go:songedit', 'Edit') : (mode === 'practice' ? b('ready:practice', S.ready[S.ci] ? '&#10003; Ready' : 'Mark ready', 'pw-btn2') : '<span></span>')}</div>`;
  h += `<h5 class="pw-lt" style="font-size:20px">${esc(s.t)}</h5>`;
  if (mode === 'practice') {
    h += `<div class="pw-chips">${['Intro', 'Verse 1', 'Verse 2', 'Verse 3', 'Outro'].map((c, i) => b(`chip:${i}`, c, S.chip === i ? 'on' : '')).join('')}</div>`;
    h += `<p class="pw-sub">Click starts with one bar of count-in at ${S.tempo} BPM. ${b('go:audio', 'Own audio &#8250;', 'pw-lk')}</p>`;
  }
  h += toolbar() + badges() + chartBody();
  if (mode === 'practice') h += sec('My notes') + `<p class="pw-sub">${Object.keys(S.myNotes).filter(k => k.startsWith(S.ci + '.')).length ? 'You have private notes on this song.' : 'Tap a line to add a private note.'}</p>`;
  const inner = status() + `<div class="pw-main${dk ? ' dk' : ''}" style="padding-bottom:${S.metro ? 92 : 10}px">${h}</div>${S.metro ? metroBar() : ''}${overlay()}`;
  return pad ? `<div class="pw-ipad">${tabs()}<div class="pw-detail">${inner}</div></div>` : inner + tabs();
}

/* ---------- sheets ---------- */
function sheet() {
  const t = S.sheet, k = ck();
  let h = '<div class="pw-sheet"><div class="grab"></div>';
  if (t === 'key') {
    h += `<h6>Key<button data-a="close">Done</button></h6><div class="pw-keys">${KEYS.map(x => `<button data-a="k:${x}" class="${x === SONGS[S.ci].k ? 'o' : ''}" aria-pressed="${x === shown()}">${x}</button>`).join('')}</div>`
      + `<div style="display:flex;gap:6px;justify-content:space-between">${b(`k:${keyAt(shown(), -1)}`, '&#9660; Down', 'pw-btn2')}${b(`k:${SONGS[S.ci].k}`, `Original (${SONGS[S.ci].k})`, 'pw-btn2')}${b(`k:${keyAt(shown(), 1)}`, 'Up &#9650;', 'pw-btn2')}</div>`;
  } else if (t === 'scope') {
    h += `<h6>Change to ${S.pend} for whom?</h6><p class="pw-sub" style="margin-bottom:8px">You lead this lineup.</p>${b('scope:team', 'For the team', 'pw-btn')}<p class="pw-sub" style="margin:3px 0 8px;font-size:11px">Updates the lineup, as the lineup editor does.</p>${b('scope:me', 'Just for me', 'pw-btn2" style="display:block')}`;
  } else if (t === 'capo') {
    h += `<h6>Capo<button data-a="close">Done</button></h6><div class="pw-keys">${[...Array(12).keys()].map(c => `<button data-a="c:${c}" aria-pressed="${c === k.capo}">${c}</button>`).join('')}</div><p class="pw-sub">The band's key stays ${shown()}.</p>`;
  } else if (t === 'text') {
    h += `<h6>Text<button data-a="close">Done</button></h6><div style="display:flex;gap:6px;align-items:center;margin-bottom:8px">${b('size:-1', 'A&#8722;', 'pw-btn2')}${b('size:1', 'A+', 'pw-btn2')}${sw('fit', S.fit, 'Fit to screen')}</div>`
      + `<div style="display:flex;gap:6px;align-items:center"><span class="pw-sub">Columns</span>${['auto', '1', '2'].map(c => b(`cols:${c}`, c === 'auto' ? 'Auto' : c, `pw-btn2${S.cols === c ? ' on' : ''}`)).join('')}</div>`;
  } else if (t === 'chord') {
    const c = S.chord, snd = k.capo ? tr(c, shapeKey(), shown()) : null;
    h += `<h6>${c}${snd ? ` shape · sounds ${snd}` : ''}<button data-a="close">Done</button></h6>${diagram(c)}<div style="display:flex;justify-content:space-between;align-items:center;margin-top:6px">${b('alt:-1', '&#8249;', 'pw-btn2')}<span class="pw-sub">Fingering ${S.alt + 1} of 3 · swipe for others</span>${b('alt:1', '&#8250;', 'pw-btn2')}</div>`;
  } else if (t === 'note') {
    h += `<h6>Private note<button data-a="close">Cancel</button></h6><div class="pw-fld"><small>Only you see this</small><div>${esc(S.noteDraft || 'softly here')}</div></div>${b('savenote', 'Save note', 'pw-btn')}`;
  } else if (t === 'addsong') {
    h += `<h6>Add song<button data-a="close">Cancel</button></h6>${b('go:songedit', 'Type or paste', 'pw-btn2" style="display:block;margin-bottom:6px')}${b('toast:Import ChordPro files opens the file picker. Not drawn here.', 'Import ChordPro files', 'pw-btn2" style="display:block;margin-bottom:6px')}${b('toast:Move from Worship Lineup works once, from a downloaded file. Not drawn here.', 'Move from Worship Lineup (once)', 'pw-btn2" style="display:block')}`;
  } else if (t === 'post') {
    h += `<h6>Post options<button data-a="close">Done</button></h6>${b('toast:Reported to the leaders. They see it in the review queue.', 'Report post', 'pw-btn2" style="display:block;margin-bottom:6px')}${b('toast:Blocked. You no longer see this person.', 'Block this person', 'pw-btn2" style="display:block')}`;
  } else if (t === 'wf') {
    const st = ['Open Settings, then Focus.', 'Add a Worship Focus and allow PraiseLineup.', 'Choose the apps that may still notify you.'];
    h += `<h6>Worship Focus · step ${S.wfs + 1} of 3<button data-a="close">Close</button></h6><p style="margin:4px 0 10px">${st[S.wfs]}</p>${ph('Picture of the iOS step', 80)}<div style="margin-top:8px">${b('wf', S.wfs < 2 ? 'Next step' : 'Done', 'pw-btn')}</div>`;
  } else if (t === 'del') {
    h += `<h6>Delete my account?<button data-a="close">Cancel</button></h6><p class="pw-sub" style="margin-bottom:8px">Your notes and ready marks are removed. Your church keeps its songs. This is a sample: nothing is deleted.</p>${b('close', 'Delete my account', 'pw-btn')}`;
  } else if (t === 'assign') {
    h += `<h6>Assign ${esc(S.assign || '')}<button data-a="close">Done</button></h6>${PEOPLE.map(p => b(`assignto:${p[0]}`, `${p[0]} · ${p[2]}`, 'pw-row')).join('')}`;
  } else if (t === 'menu') {
    h += `<h6>Stage menu<button data-a="close">Done</button></h6>${sw('lyr', S.lyr, 'Lyrics only')}${b('sheet:key', `Key ${shown()}`, 'pw-row')}${b('sheet:capo', `Capo ${k.capo}`, 'pw-row')}<p class="pw-sub">Key, capo and lyrics only sit here so a stray tap on stage changes nothing.</p>`;
  }
  return h + '</div>';
}
function diagram(c) {
  const d = DIA[c];
  if (!d) return ph(`${c} diagram from the chord library`, 150);
  if (S.alt) return ph(`${c} · fingering ${S.alt + 1} (barre shape)`, 150);
  const f = d[0], fg = d[1], bar = d[2] || 0, x0 = 40, dx = 28, y0 = 26, dy = 26, base = bar ? bar - 1 : 0;
  let s = `<svg viewBox="0 0 220 160" width="220" style="display:block;margin:0 auto" role="img" aria-label="${c} chord diagram, strings low to high ${f}">`;
  s += `<rect x="${x0}" y="${y0 - 3}" width="${dx * 5}" height="${base ? 1 : 4}" fill="#141414"/>`;
  for (let i = 0; i < 6; i++) s += `<line x1="${x0 + i * dx}" y1="${y0}" x2="${x0 + i * dx}" y2="${y0 + dy * 4}" stroke="#141414" stroke-width="1.2"/>`;
  for (let j = 0; j <= 4; j++) s += `<line x1="${x0}" y1="${y0 + j * dy}" x2="${x0 + dx * 5}" y2="${y0 + j * dy}" stroke="#141414"/>`;
  if (base) s += `<text x="${x0 - 10}" y="${y0 + dy * 0.65}" font-size="11" text-anchor="end" fill="#141414">${bar}fr</text>`;
  if (bar) s += `<rect x="${x0 - 6}" y="${y0 + dy / 2 - 7}" width="${dx * 5 + 12}" height="14" rx="7" fill="#141414"/>`;
  for (let i = 0; i < 6; i++) {
    const ch = f[i], x = x0 + i * dx;
    if (ch === 'x') s += `<text x="${x}" y="${y0 - 8}" font-size="12" text-anchor="middle" fill="#141414">&#215;</text>`;
    else if (ch === '0') s += `<circle cx="${x}" cy="${y0 - 12}" r="4.5" fill="none" stroke="#141414"/>`;
    else {
      const fr = +ch - base;
      if (!(bar && fr === 1 && +fg[i] === 1)) s += `<circle cx="${x}" cy="${y0 + fr * dy - dy / 2}" r="9" fill="#141414"/><text x="${x}" y="${y0 + fr * dy - dy / 2 + 4}" font-size="11" text-anchor="middle" fill="#fff">${fg[i]}</text>`;
    }
  }
  return s + `<text x="${x0 + dx * 2.5}" y="${y0 + dy * 4 + 18}" font-size="11" text-anchor="middle" fill="#6a6a6a">strings low E to high E · ${f}</text></svg>`;
}

/* ---------- the 23 screens ---------- */
const V = {};
V.welcome = () => `${status()}<div class="pw-main" style="display:flex;flex-direction:column;justify-content:space-between;padding:20px 22px 28px">`
  + `<div><h5 class="pw-lt" style="font-size:28px;margin-top:28px">PraiseLineup</h5><p class="pw-sub" style="font-size:14px">Practice this Sunday's lineup, together.</p></div>${ph('Picture of a lineup', 230)}`
  + `<div>${S.off ? '<p class="pw-sub" style="text-align:center;margin-bottom:8px">No connection. Signing in needs the internet; your songs open without it later.</p>' : ''}${b('signin', '&#63743; Sign in with Apple', `pw-btn${S.off ? ' pw-no' : ''}`)}<p class="pw-sub" style="text-align:center;margin-top:10px;font-size:11px">Got an invite? ${b('go:join', 'Open its link', 'pw-lk')}</p></div></div>`;

V.choose = () => page(`${lead('Welcome, ' + who()[0], 'Your team is one step away.')}<div style="margin-top:24px;display:flex;flex-direction:column;gap:12px">`
  + `${b('go:create', 'Create a church', 'pw-btn')}<div class="pw-card"><b>Join with an invite link or code</b><p class="pw-sub" style="margin:4px 0 8px">Open the link your leader sent, or type the 6-character code.</p>${field('Code', 'K7Q2XM')}${b('go:join', 'Join', 'pw-btn2')}</div></div>`, { notabs: true });

V.create = () => page(`${nb('go:choose', 'Back')}${lead('Create a church')}${field('Church name', 'Riverside Church')}${field('Country', 'Netherlands')}${field('CCLI licence number', '000000 (sample)', 'Optional')}${field('First team name', 'Sunday band')}<div style="margin-top:18px">${b('go:invite', 'Next: invite your team', 'pw-btn')}</div>`, { notabs: true });

V.join = () => {
  const st = S.sv.join || 'normal';
  if (st === 'member') return page(`${lead('You are already in Sunday band', 'Riverside Church · Esther')}<div style="margin-top:20px">${b('go:sunday', 'Open This Sunday', 'pw-btn')}</div>`, { notabs: true });
  const exp = st === 'expired';
  return page(`${nb('go:welcome', 'Back')}${lead('Join Sunday band', 'Riverside Church')}${exp ? '<div class="pw-banner"><b>This invite has expired.</b> Ask your leader for a new link or code.</div>' : ''}`
    + `${field('Display name', 'Esther')}${sw('age', S.age, 'I am 16 or older')}<div style="margin-top:18px">${b('join', 'Join the team', `pw-btn${!S.age || exp ? ' pw-no' : ''}`)}</div>`, { notabs: true });
};

V.invite = () => page(`${nb('go:create', 'Back')}${lead('Invite your team', 'Share a link or the 6-character code.')}<div class="pw-card" style="margin-top:10px"><small class="pw-sub">Code</small><div style="font-size:22px;font-weight:700;letter-spacing:.2em">K7Q2XM</div></div>`
  + `<div style="display:flex;gap:6px;margin:10px 0">${b('invite:copy', S.copied ? '&#10003; Link copied' : 'Share link', 'pw-btn2')}${b('toast:Code copied.', 'Copy code', 'pw-btn2')}</div>${sec('People')}`
  + PEOPLE.map((p, i) => `<div class="pw-row"><span class="pw-t">${p[0]}<small>${p[2]}</small></span><span class="pw-tag">${i === 0 ? 'leader' : 'member'}</span><span class="pw-tag${i === 2 || i === 3 ? '' : ' on'}">${i === 2 || i === 3 ? 'invited' : 'joined'}</span></div>`).join('')
  + `<div style="margin-top:14px">${b('go:sunday', 'Done', 'pw-btn')}</div>`, { notabs: true });

V.sunday = () => {
  const st = S.sv.sunday || 'normal', ldr = L();
  let h = status() + (S.notif ? `<button class="pw-notif" data-a="notif"><b>PraiseLineup · now</b><br>Anna published Sunday's lineup. Tap to practice.</button>` : '') + '<div class="pw-main">';
  if (st === 'nochurch') return h + `${lead('This Sunday', 'No church yet')}${ph('No church yet', 150, 'margin:14px 0')}${b('go:choose', 'Create or join a church', 'pw-btn')}</div>${tabs()}`;
  h += `<p class="pw-sub">Sunday 1 November · 10:00</p>${lead('This Sunday')}<p class="pw-sub">Sunday band · ${ldr ? 'You lead · acoustic guitar' : 'You sing · vocals'}</p>`;
  if (st === 'none') {
    return h + `${ph('No lineup yet', 150, 'margin:14px 0')}${ldr ? b('go:editor', 'Build lineup', 'pw-btn') : '<p class="pw-sub">Anna has not published this Sunday\'s lineup yet. You get a notification when she does.</p>'}</div>${tabs()}`;
  }
  h += '<div class="pw-banner"><b>Announcement</b> · Rehearsal moves to Thursday 19:30. (Anna)</div>';
  h += `<div style="display:flex;gap:10px"><div style="flex:1"><span class="pw-sub">Mine ready</span><div class="pw-bar"><i style="width:${nReady() * 20}%"></i></div><small>${nReady()} of 5</small></div>`
    + (ldr ? `<div style="flex:1"><span class="pw-sub">Team ready</span><div class="pw-bar"><i style="width:${56 + nReady() * 2}%"></i></div><small>${14 + nReady()} of 25</small></div>` : '') + '</div>';
  h += sec('Lineup · 5 songs', `<span>${b('go:lineup', 'Details', 'pw-btn2')} ${ldr ? b('go:editor', 'Edit', 'pw-btn2') : ''}</span>`);
  LINEUP().forEach(({ i, s }, n) => {
    h += `<button class="pw-row" data-a="song:${i}"><span class="pw-n">${n + 1}</span><span class="pw-t">${esc(s.t)}<small>${S.K[i].team} · ${s.ts} · ${s.bpm} BPM</small></span><span class="pw-chk${S.ready[i] ? ' on' : ''}">${S.ready[i] ? '&#10003;' : ''}</span></button>`;
  });
  return h + `<div style="margin-top:14px">${b('stage', 'Start stage mode', 'pw-btn" style="padding:14px')}</div></div>${tabs()}`;
};

V.lineup = () => {
  const ldr = L();
  let h = nb('go:sunday', 'Sunday', ldr ? b('go:editor', 'Edit', 'pw-btn2') : '') + lead('Lineup', 'Sunday 1 November · ' + (S.pub ? 'Published' : 'Published to the team'));
  h += '<div class="pw-banner"><b>Leader\'s script</b> · Welcome and pray. Slow the last chorus. (Anna)</div>';
  LINEUP().forEach(({ i, s }, n) => {
    h += `<div class="pw-card" style="margin:6px 0"><div style="display:flex;justify-content:space-between"><b>${n + 1} · ${esc(s.t)}</b><span class="pw-chk${S.ready[i] ? ' on' : ''}">${S.ready[i] ? '&#10003;' : ''}</span></div><small class="pw-sub">${S.K[i].team} · ${s.ts} · ${s.bpm} BPM · ${s.arr}</small><br><small>Note: ${i === 4 ? 'Start soft, build on verse 3.' : 'Play it as written.'} · <u>Reference link</u></small>`
      + `<div style="display:flex;gap:6px;margin-top:6px">${b(`song:${i}`, 'Open', 'pw-btn2')}${b(`practice:${i}`, 'Practice', 'pw-btn2')}${b(`ready:${i}`, S.ready[i] ? 'Ready &#10003;' : 'Mark ready', 'pw-btn2')}</div></div>`;
  });
  h += sec('Who is serving') + `<p class="pw-sub">${PEOPLE.map(p => `${p[0]} (${p[2]})`).join(' · ')}</p>`;
  if (ldr && !S.pub) h += `<div style="margin-top:12px">${b('publish', 'Publish', 'pw-btn')}</div>`;
  return page(h);
};

V.editor = () => {
  const draft = !S.pub;
  let h = nb('go:sunday', 'Sunday', `<span class="pw-tag${draft ? '' : ' on'}">${draft ? 'Draft' : 'Published'}</span>`) + lead('Lineup editor', 'Sunday 1 November');
  h += `<div style="display:flex;gap:6px;margin:6px 0">${b('go:songs', '+ Add from library', 'pw-btn2')}<span class="pw-sub" style="align-self:center">Buttons stand in for dragging.</span></div>`;
  LINEUP().forEach(({ i, s }, n) => {
    h += `<div class="pw-card" style="margin:6px 0"><div style="display:flex;justify-content:space-between;align-items:center"><b>${n + 1} · ${esc(s.t)}</b><span>${b(`move:${n}:-1`, '&#9650;', 'pw-btn2')} ${b(`move:${n}:1`, '&#9660;', 'pw-btn2')}</span></div>`
      + `<div class="pw-chips">${[`Key ${S.K[i].team}`, s.ts, `${s.bpm} BPM`, s.arr].map(x => `<span class="pw-tag">${x}</span>`).join('')}</div></div>`;
  });
  h += field('Script note', 'Welcome and pray. Slow the last chorus.') + field('Reference link', 'riversidechurch.example/sunday');
  h += `<div style="margin-top:12px">${draft ? b('publish', 'Publish and notify the team', 'pw-btn') : '<p class="pw-sub">Published. 5 scheduled members were notified.</p>'}</div>`;
  return page(h);
};

V.stage = () => {
  const lineup = LINEUP(), { i, s } = lineup[S.st] || lineup[0], last = S.st === 4 && S.pg === s.pages - 1, pad = isPad();
  const lines = CH[i] ? CH[i].verses[0][1].slice(0, 2) : s.l;
  let h = `<div class="pw-stage${S.stageLight ? ' lt' : ''}">${status(true)}<div class="hd"><span>Song ${S.st + 1} of 5 · ${S.K[i].team} · ${s.ts} · ${S.metro ? S.tempo : s.bpm}</span><span>${S.st < 4 ? 'Next: ' + esc(lineup[S.st + 1].s.t) : 'Last song'}</span></div>`
    + `<div class="tt">${esc(s.t)}${s.pages > 1 ? ` <span style="font-size:11px;opacity:.6">page ${S.pg + 1} of ${s.pages}</span>` : ''}</div><div class="body" style="font-size:${pad ? 20 : 14.5}px">`;
  if (S.pg === 0) h += lines.map(l => `<span class="pw-ln">${line(l, i, 'x', true)}</span>`).join('');
  h += skel(S.pg ? 9 : 6) + '</div>';
  const n = parseInt(s.ts, 10), lights = Array.from({ length: n }, (_, k) => `<i${k === 0 ? ' class="a"' : ''}></i>`).join('');
  h += `<div class="ft"><span class="dots">${lineup.map((_, k) => `<i class="${k === S.st ? 'on' : ''}"></i>`).join('')}</span><span class="pw-lights" id="pw-lights">${lights}</span>${b('metro', S.metro ? '&#9632; Click' : '&#9833; Click')}${b('stagemenu', '&#8943;')}<button class="pw-hold" id="pw-hold" data-hold="1" data-hot="exit">Hold to exit<i></i></button></div></div>`;
  h += `<div class="pw-zone l" data-a="page:-1"><span>&#8249; back</span></div><div class="pw-zone r" data-a="page:1"><span>next &#8250;</span></div>`;
  if (last) h += '<div class="pw-end">Last page of the last song.<br>Hold Exit to leave stage mode.</div>';
  if (S.sheet) h += `<div class="pw-scrim" data-a="close"></div>${sheet()}`;
  return h;
};

V.songs = () => {
  const empty = S.sv.songs === 'empty', f = S.filter;
  const rows = [[4, 'Starter', 'Amazing Grace', 'John Newton'], [3, 'Starter', 'It Is Well with My Soul', 'Spafford'], [0, 'Starter', 'Holy, Holy, Holy', 'Reginald Heber'], [1, 'Starter', 'Come Thou Fount', 'Robert Robinson'], [2, 'Starter', 'Be Thou My Vision', 'Irish, 8th century'], [9, 'Church', 'Riverside Doxology', 'Riverside Church']];
  if (S.saved) rows.unshift([5, 'Church', 'Rock of Ages', 'Augustus Toplady']);
  const list = rows.filter(r => f === 'all' || (f === 'starter' ? r[1] === 'Starter' : r[1] === 'Church'));
  let h = lead('Library') + `<div class="pw-fld"><small>Search</small><div>Search songs</div></div><div class="pw-chips">${[['all', 'All'], ['starter', 'Starter'], ['church', 'Church'], ['key', 'Key: any'], ['arch', 'Archived']].map(([v, l]) => b(`filter:${v}`, l, f === v ? 'on' : '')).join('')}</div>`;
  h += sec(empty ? 'Your library' : `${list.length} songs`, L() ? b('sheet:addsong', '+ Add song', 'pw-btn2') : '');
  if (empty) return page(h + `${ph('Your library is empty', 120)}<p class="pw-sub" style="margin:8px 0">Start with the starter hymns. They need no adding.</p>${b('sv:songs:normal', 'Show the starter hymns', 'pw-btn2')}`);
  list.forEach(([i, tag, t, a]) => {
    h += `<button class="pw-row${S.saved && i === 5 ? ' fresh' : ''}" data-a="song:${i}"><span class="pw-t">${t}<small>${a} · ${i < 6 ? S.K[i].team : 'D'} · ${i < 6 ? SONGS[i].bpm : 80} BPM</small></span><span class="pw-tag${tag === 'Starter' ? ' on' : ''}">${tag === 'Starter' ? 'Starter' : 'Church'}</span></button>`;
  });
  return page(h);
};

V.chart = () => chartView('chart');

V.songedit = () => {
  const ok = S.pasted && S.cred, conflict = S.sv.songedit === 'conflict';
  let h = nb('go:songs', 'Library', b('save', 'Save', `pw-btn2${ok ? '' : ' pw-no'}`)) + lead('Song editor', S.pasted ? 'Rock of Ages' : 'New song');
  if (conflict) h += `<div class="pw-banner"><b>Someone saved this song while you edited it.</b> Which version do you keep?<div style="display:flex;gap:6px;margin-top:6px">${b('sv:songedit:normal', 'Your version', 'pw-btn2')}${b('sv:songedit:normal', 'Their version', 'pw-btn2')}</div></div>`;
  h += `<div style="display:flex;gap:6px;margin:6px 0">${b('paste', 'Paste ChordPro', 'pw-btn2')}${b('credits', 'Fill credits', 'pw-btn2')}${['Verse', 'Chorus', 'Bridge'].map(x => b('toast:Section markers wrap the lines in {start_of_' + x.toLowerCase() + '}.', '+ ' + x, 'pw-btn2')).join('')}</div>`;
  h += `<pre class="pw-code">${S.pasted ? esc(ROCK) : esc('Paste or type ChordPro text here.')}</pre>`;
  h += sec('Live preview') + `<div class="pw-card">${S.pasted ? SONGS[5].l.map(l => `<span class="pw-ln">${line(l, 5, 'x')}</span>`).join('') : '<p class="pw-sub">The chart appears here as you type.</p>'}</div>`;
  h += sec('Required credits') + field('Title', S.cred ? 'Rock of Ages' : '', S.cred ? '' : 'Required') + field('Writers', S.cred ? 'Augustus Toplady' : '', S.cred ? '' : 'Required') + field('Copyright line', S.cred ? 'Public domain' : '', S.cred ? '' : 'Required') + field('CCLI song number', S.cred ? '000000 (sample)' : '', S.cred ? '' : 'Required');
  h += sec('Revision history') + [['Today 9:12', 'Anna'], ['Yesterday 21:40', 'Anna']].map(r => `<div class="pw-row"><span class="pw-t">${r[0]}<small>${r[1]}</small></span>${b('toast:Restored this version. Nothing is saved in this prototype.', 'Restore', 'pw-btn2')}</div>`).join('');
  return page(h);
};

V.plist = () => {
  let h = lead('Practice', `This Sunday · ${nReady()} of 5 ready`) + sec('Songs', '<span>Ready</span>');
  LINEUP().forEach(({ i, s }, n) => {
    h += `<div class="pw-row"><span class="pw-n">${n + 1}</span>${b(`practice:${i}`, `${esc(s.t)}<small>${S.K[i].team} · ${s.bpm} BPM</small>`, 'pw-t')}${b(`ready:${i}`, S.ready[i] ? '&#10003;' : '', `pw-chk${S.ready[i] ? ' on' : ''}`)}</div>`;
  });
  h += sec('Tools') + `<div style="display:flex;gap:6px">${b('go:tuner', 'Tuner', 'pw-btn2')}${b('go:metro', 'Metronome', 'pw-btn2')}${b('go:audio', 'Own audio', 'pw-btn2')}</div>`;
  return page(h);
};

V.practice = () => chartView('practice');

V.audio = () => {
  const bars = Array.from({ length: 40 }, (_, i) => `<i style="height:${14 + ((i * 53) % 46)}px;${i * 2.5 >= S.A && i * 2.5 <= S.B ? 'background:#3b3b3b' : ''}"></i>`).join('');
  let h = nb('go:plist', 'Practice') + lead('Own audio', 'Practise along with your own recording.');
  h += S.file ? `<div class="pw-card">demo-track.m4a (sample)</div>` : b('file', 'Import a file', 'pw-btn');
  h += `<div class="pw-wave"><div class="bars">${bars}</div><div class="hnd" style="left:${S.A}%">A</div><div class="hnd" style="left:${S.B}%">B</div></div>`;
  h += `<div style="display:flex;gap:6px;justify-content:space-between;margin:6px 0"><span>${b('ab:A:-5', '&#9664;', 'pw-btn2')} A ${b('ab:A:5', '&#9654;', 'pw-btn2')}</span>${b('play', S.play ? '&#10074;&#10074; Pause' : '&#9654; Play', 'pw-btn2')}<span>${b('ab:B:-5', '&#9664;', 'pw-btn2')} B ${b('ab:B:5', '&#9654;', 'pw-btn2')}</span></div>`;
  h += sec('Key') + `<div class="pw-step2">${b('akey:-1', '&#8722;', 'pw-btn2')}<b>${S.akey > 0 ? '+' : ''}${S.akey} semitones</b>${b('akey:1', '+', 'pw-btn2')}</div>`;
  h += sec('Tempo') + `<div class="pw-step2">${b('atempo:-10', '&#8722;', 'pw-btn2')}<b>${S.atempo}%</b>${b('atempo:10', '+', 'pw-btn2')}</div><p class="pw-sub" style="margin-top:10px">The file stays on this device. It is never uploaded.</p>`;
  return page(h);
};

V.tuner = () => {
  const cents = [-12, 4, -3, 9, -6, 2], names = ['E', 'A', 'D', 'G', 'B', 'E'], c = cents[S.str], ang = Math.max(-45, Math.min(45, c * 1.8));
  let h = nb('go:plist', 'Practice') + lead('Tuner');
  h += `<div style="text-align:center;margin:16px 0"><div style="font-size:54px;font-weight:700">${names[S.str]}</div><div class="pw-needle"><i style="transform:rotate(${ang}deg)"></i></div><p>${Math.abs(c) < 5 ? 'In tune' : `${Math.abs(c)} cents ${c < 0 ? 'flat' : 'sharp'}`}</p></div>`;
  h += `<p class="pw-sub" style="text-align:center">Pretend input. The real tuner listens to the microphone.</p>`;
  h += sec('Guitar strings') + `<div class="pw-chips">${names.map((n, i) => b(`str:${i}`, n + (i < 3 ? '' : ''), S.str === i ? 'on' : '')).join('')}</div>`;
  return page(h);
};

V.metro = () => {
  let h = nb('go:plist', 'Practice') + `<div style="text-align:center;margin:10px 0"><div style="font-size:54px;font-weight:700">${S.tempo}</div><small class="pw-sub">BPM</small></div>`;
  h += `<div class="pw-step2" style="justify-content:center">${b('tempo:-1', '&#8722;', 'pw-btn2')}${b('tap', 'Tap tempo', 'pw-btn2')}${b('tempo:1', '+', 'pw-btn2')}</div>`;
  h += sec('Time signature') + seg(['2/4', '3/4', '4/4', '6/8'].map(t => [`mts:${t}`, t, t]), S.mts);
  h += sw('accent', S.accent, 'Accent beat 1') + sw('countin', S.countIn, 'Count-in (1 bar)');
  h += `<div style="margin:12px 0">${b('metro', S.metro ? '&#9632; Stop' : '&#9654; Start', 'pw-btn')}</div>`;
  h += `<div class="pw-lights" id="pw-lights" style="justify-content:center">${Array.from({ length: beats() }, (_, i) => `<i${i === 0 ? ' class="a"' : ''}></i>`).join('')}</div>`;
  h += sec('This lineup\'s saved tempos') + LINEUP().map(({ s }) => b(`settempo:${s.bpm}`, `${esc(s.t)}<small>${s.bpm} BPM · ${s.ts}</small>`, 'pw-row')).join('');
  return page(h);
};

V.feed = () => {
  const empty = S.sv.feed === 'empty';
  let h = lead('Team', 'Sunday band') + `<div style="margin:6px 0">${b('go:newpost', '+ New post', 'pw-btn2')} ${b('go:rota', 'Rota', 'pw-btn2')} ${b('go:members', 'Members', 'pw-btn2')}</div>`;
  if (empty) return page(h + `${ph('No posts yet', 130, 'margin:8px 0')}<p class="pw-sub">Announcements, devotions and prayer requests from your team appear here.</p>`);
  const posts = [];
  if (S.posted) posts.push(['mine', 'Esther', 'Prayer request', 'Please pray for our youth camp.', 'Expires 26 Nov' + (S.keep ? ' · kept' : '')]);
  posts.push(['ann', 'Anna', 'Announcement', 'Rehearsal moves to Thursday 19:30.', 'Pinned']);
  posts.push(['dan', 'Daniel', 'Devotion', 'Psalm 100: make a joyful noise.', '']);
  posts.push(['ruth', 'Ruth', 'Prayer request', "Please pray for my mum's surgery.", 'Expires 12 Nov']);
  posts.forEach(([id, name, kind, text, note]) => {
    const n = (S.pray[id] || 0) + (S.prayed[id] ? 1 : 0);
    h += `<div class="pw-card${note === 'Pinned' ? ' pin' : ''}" style="margin:6px 0"><div style="display:flex;justify-content:space-between"><b>${name}</b><span><span class="pw-tag">${kind}</span> ${b('sheet:post', '&#8943;')}</span></div><p style="margin:4px 0">${text}</p><small class="pw-sub">${note}</small>`
      + (kind === 'Prayer request' ? `<div style="margin-top:6px">${b(`pray:${id}`, `\u2661 Praying ${n}`, `pw-btn2${S.prayed[id] ? ' on' : ''}`)}</div>` : '') + '</div>';
  });
  return page(h);
};

V.newpost = () => {
  const t = S.ptype;
  let h = nb('go:feed', 'Cancel', b('post', 'Post', 'pw-btn2')) + lead('New post');
  h += seg([['ptype:announcement', 'Announcement', 'announcement'], ['ptype:devotion', 'Devotion', 'devotion'], ['ptype:prayer', 'Prayer request', 'prayer']], t);
  if (t === 'announcement' && !L()) h += '<p class="pw-sub" style="margin:6px 0">Only leaders can post announcements.</p>';
  h += `<div class="pw-fld" style="min-height:90px;margin-top:10px"><small>Your post</small><div>${t === 'prayer' ? 'Please pray for our youth camp.' : (t === 'devotion' ? 'Psalm 100: make a joyful noise.' : 'Rehearsal moves to Thursday 19:30.')}</div></div>`;
  if (t === 'prayer') h += sw('keep', S.keep, 'Keep after 30 days') + '<p class="pw-sub">Prayer requests are removed after 30 days unless you keep them.</p>';
  return page(h);
};

V.rota = () => {
  const months = ['November', 'December'], dates = S.month ? ['6 Dec', '13 Dec', '20 Dec', '27 Dec'] : ['1 Nov', '8 Nov', '15 Nov', '22 Nov', '29 Nov'];
  let h = lead('Rota') + `<div class="pw-step2">${b('month:-1', '&#8249;', 'pw-btn2')}<b>${months[S.month]}</b>${b('month:1', '&#8250;', 'pw-btn2')}</div>`;
  const me = who()[0];
  dates.forEach((d, n) => {
    const row = [['Guitar', 'Anna'], ['Keys', 'Daniel'], ['Drums', 'Ruth'], ['Vocals', n % 2 ? 'Esther' : 'Mark']].map(([r, p0]) => [r, S.rota[`${S.month}.${n}.${r}`] || p0]);
    const mine = row.some(r => r[1] === me);
    h += `<div class="pw-card${mine ? ' pin' : ''}" style="margin:6px 0"><b>${d}</b>${mine ? ' <span class="pw-tag on">You serve</span>' : ''}<div class="pw-chips">${row.map(([r, p]) => L() ? b(`assign:${S.month}.${n}.${r}`, `${r}: ${p}`) : `<span class="pw-tag">${r}: ${p}</span>`).join('')}</div></div>`;
  });
  return page(h + (L() ? '<p class="pw-sub">Leaders: tap a role to assign someone.</p>' : ''));
};

V.members = () => {
  let h = nb('go:feed', 'Team', b('go:invite', 'Invite', 'pw-btn2')) + lead('Members and teams', 'Riverside Church');
  h += sec('Sunday band');
  PEOPLE.forEach((p, i) => {
    const r = S.mrole[i] ? 'leader' : 'member';
    h += `<div class="pw-row"><span class="pw-t">${p[0]}<small>${p[2]}</small></span>${L() ? b(`mrole:${i}`, `${r} &#9662;`, 'pw-btn2') : `<span class="pw-tag">${r}</span>`}</div>`;
  });
  h += sec('Youth team') + '<div class="pw-row"><span class="pw-t">Ruth<small>drums</small></span><span class="pw-tag">member</span></div>';
  if (L()) h += sec('Review queue') + (S.queue ? `<div class="pw-card"><b>Reported post</b><p class="pw-sub" style="margin:3px 0 6px">"Sample text a member reported." · by Mark</p><div style="display:flex;gap:6px">${b('queue:keep', 'Keep', 'pw-btn2')}${b('queue:remove', 'Remove', 'pw-btn2')}</div></div>` : '<p class="pw-sub">The queue is empty.</p>');
  return page(h);
};

V.settings = () => {
  const [name] = who();
  let h = lead('Settings') + field('Display name', name) + sec('Notifications');
  h += ['Lineup published', 'Service reminders', 'Team posts'].map((t, i) => sw(`notifs:${i}`, S.notifs[i], t)).join('') + sw('cal', S.cal, 'Add my services to Calendar');
  h += b('wf', 'Worship Focus setup &#8250;', 'pw-row') + sec('Display');
  h += `<small class="pw-sub">Appearance</small>${seg([['app:auto', 'Automatic', 'auto'], ['app:light', 'Light', 'light'], ['app:dark', 'Dark', 'dark']], S.app)}`;
  h += `<small class="pw-sub">Stage mode appearance</small>${seg([['stage:dark', 'Dark', false], ['stage:light', 'Light', true]], S.stageLight)}`;
  h += `<div class="pw-row"><span class="pw-t">Default text size<small>Smallest size Fit may use: 14 pt</small></span><span>${b('txt:-1', 'A&#8722;', 'pw-btn2')} ${b('txt:1', 'A+', 'pw-btn2')}</span></div>`;
  h += sec('Account');
  if (L()) h += b('toast:Choose a member to become the church admin. Not drawn here.', 'Hand the church to another member &#8250;', 'pw-row');
  if (S.role === 'owner') h += b('go:admin', 'Owner admin &#8250;', 'pw-row');
  h += b('toast:Opens the contact form and privacy policy.', 'Contact and privacy &#8250;', 'pw-row') + b('sheet:del', 'Delete my account', 'pw-row" style="color:#3b3b3b;text-decoration:underline');
  return page(h);
};

V.admin = () => {
  if (S.role !== 'owner') return page(`${nb('go:settings', 'Settings')}${ph('Only the app owner sees this screen', 160, 'margin:20px 0')}<p class="pw-sub">Switch Role to Owner · Roj at the top to see it.</p>`);
  let h = nb('go:settings', 'Settings') + lead('Owner admin', 'Roj · owner of the app');
  h += sec('Announcement to all churches') + field('Message', 'New starter hymns arrive in November.') + sec('Maintenance message') + field('Message', 'None');
  h += sec('Minimum app version') + `<div class="pw-step2">${b('adminv:-1', '&#8722;', 'pw-btn2')}<b>1.${S.adminV - 1}.0</b>${b('adminv:1', '+', 'pw-btn2')}</div>`;
  h += sec('Feature switches') + ['Practice tempo', 'Own audio', 'Prayer posts'].map((t, i) => sw(`adm:${i}`, S.admin[i], t)).join('');
  h += sec('Blocked churches') + '<div class="pw-row"><span class="pw-t">Example Fellowship<small>Blocked 2 Oct</small></span>' + b('toast:Unblocked. Nothing is saved in this prototype.', 'Unblock', 'pw-btn2') + '</div>';
  h += sec('Usage') + '<div class="pw-chips"><span class="pw-tag">3 churches</span><span class="pw-tag">41 users</span><span class="pw-tag">118 songs</span></div>';
  return page(h);
};

/* ---------- concept pages ---------- */
const cbox = (w, t) => `<div class="box"><div class="who">${w}</div>${t}</div>`;
const arrow = '<div class="ar">&#8595;</div>';
const cpage = (n, title, prd, body) => `${status()}<div class="pw-main"><p class="pw-sub">Concept ${n} · ${prd}</p><h5 class="pw-lt" style="font-size:20px">${title}</h5><div class="pw-cc">${body}</div></div>${tabs()}`;
V.c1 = () => cpage(1, 'Same screens, two roles', 'PRD 7.1', `${cbox('Leader', 'Sees Edit, Build lineup, Publish, Team ready and the review queue.')}${arrow}${cbox('Member', 'Sees the same screens read-only, with Open, Practice and Mark ready.')}<div class="res"><div><b>Try it</b><br>Switch Role at the top and open This Sunday, then Lineup.</div><div>${b('role:leader', 'Leader', 'pw-btn2')} ${b('role:member', 'Member', 'pw-btn2')}</div></div>${cbox('One app', 'There is no separate leader app. The owner role adds only Owner admin in Settings.')}`);
V.c2 = () => cpage(2, 'Team key and my key', 'PRD 6.1 C, assumption 13', `${cbox('Anna, leader, changes the key', 'Amazing Grace from G to A, then picks:')}<div class="res"><div><b>For the team</b><br>The lineup key becomes A. All 5 members see A.</div><div><b>Just for me</b><br>Only Anna sees A, with a Not the team key badge.</div></div>${arrow}${cbox('Esther, member, changes the key', 'Only Esther sees the new key. A badge offers one tap back to the team key.')}${arrow}${cbox('Always personal', 'Capo, lyrics only, diagrams and text size never change what Ruth on drums sees.')}${cbox('In the library', 'A key change is always for that person only.')}`);
V.c3 = () => {
  const band = 'A', c = S.cpo === undefined ? 2 : S.cpo;
  return cpage(3, 'Capo shapes', 'PRD 6.1 C', `${cbox('The band plays in A', 'Amazing Grace is written with G, C and D shapes.')}<div class="res">${[0, 2, 4, 5].map(x => b(`cpo:${x}`, `Capo ${x}`, `pw-btn2${x === c ? ' on' : ''}`)).join('')}</div>${cbox(`Capo ${c}`, `You play <b>${tr('G', 'G', keyAt(band, -c))}</b> shapes. The chart shows ${['G', 'C', 'D'].map(x => tr(x, 'G', keyAt(band, -c))).join(', ')}. It still sounds in ${band}.`)}${cbox('The badge', `"Capo ${c}: play ${keyAt(band, -c)} shapes, sounds in ${band}"`)}`);
};
V.c4 = () => cpage(4, 'The whole song on one screen', 'PRD 7.1, 6.1 C', `<div class="res"><div><b>iPhone</b><br>One column, fitted${skel(4, 50)}</div><div><b>iPad sideways</b><br>Two columns, fitted<div style="display:flex;gap:6px"><div style="flex:1">${skel(3, 50)}</div><div style="flex:1">${skel(3, 50)}</div></div></div></div>${cbox('Too long to fit', 'Fit never goes below the smallest text size. The song then uses pages, turned by tap, pedal or auto-scroll.')}${cbox('Remembered per song', 'Columns, fit, text size and notes are personal. Light or dark is chosen per device.')}<div class="res">${b('dev:ipad', 'Show on iPad', 'pw-btn2')}${b('go:chart', 'Open chart', 'pw-btn2')}</div>`);
V.c5 = () => cpage(5, 'Offline is normal', 'PRD 7.1', `<div class="res"><div><b>Works offline</b><br>Lineup, charts, stage mode, practice, tuner, metronome, own audio</div><div><b>Needs internet</b><br>Sign in, publish, feed, invites, rota changes</div></div>${cbox('How it looks', 'A small Offline badge on the status bar. Never a blocking error.')}<div class="res">${b('net:toggle', S.off ? 'Go back online' : 'Try offline', 'pw-btn2')}</div>`);
V.c6 = () => cpage(6, 'Ready marks, never scores', 'PRD 7.1', `<div class="res"><div><b>What the app shows</b><br>A check mark per song. "Mine ready 3 of 5".</div><div><b>What it never shows</b><br>Scores, streaks, leaderboards, minutes practised.</div></div>${cbox('Leader view', 'The leader sees team progress as a count, not a ranking of people.')}<div class="res">${b('go:plist', 'Try the practice list', 'pw-btn2')}</div>`);
V.c7 = () => cpage(7, 'Three library layers', 'PRD 8', `${cbox('1. Starter library', 'Public-domain hymns with the owner\'s own chords. Every user. Free. Version 1.')}${arrow}${cbox('2. Church library', 'Songs a church adds under its own licence. That church only. Never copied elsewhere. Version 1.')}${arrow}${cbox('3. Licensed catalog', 'Songs licensed from publishers. Every church. Later, not in version 1.')}<div class="res">${b('go:songs', 'See Starter and Church badges', 'pw-btn2')}</div>`);
V.c8 = () => cpage(8, 'My practice tempo and the team tempo', 'PRD 6.1 C', `${cbox('Team tempo', 'The lineup sets Amazing Grace at 72. Everyone hears 72 on stage.')}${arrow}${cbox('My practice tempo', 'Anna slows her click to 60. Only her click changes, and the badge says: "Practising at 60, team tempo 72".')}<div class="res">${b('openc8', 'Try it in the chart', 'pw-btn2')}</div>`);

/* ---------- screen registry: number, name, PRD reference, purpose, states, notes ---------- */
const svs = (id, list) => list.map(([st, l]) => ({ l, a: `sv:${id}:${st}`, on: () => (S.sv[id] || 'normal') === st }));
const NET = { l: 'No network (the Network switch)', a: 'net:toggle', on: () => S.off };
// biome-ignore lint/correctness/noUnusedVariables: index.html reads it
const SCREENS = [
  { id: 'welcome', n: 1, name: 'Welcome', tab: 'First run', purpose: ['The promise in one line and a picture of a lineup.', 'Action: Sign in with Apple.'], states: [NET], c: [5],
    note: 'Sign in goes to Create or join. The invite link opens Join a church directly, as a tapped link would.' },
  { id: 'choose', n: 2, name: 'Create or join', tab: 'First run', purpose: ['Two choices: create a church, or join with an invite link or code.'], states: [], c: [],
    note: 'The code field is a picture. Join takes the code as if typed.' },
  { id: 'create', n: 3, name: 'Create a church', tab: 'First run', purpose: ['Church name, country, CCLI licence number (optional), first team name.', 'Next goes to Invite.'], states: [], c: [7],
    note: 'Fields are pictures of filled-in fields. Nothing can be typed.' },
  { id: 'join', n: 4, name: 'Join a church', tab: 'First run', purpose: ['Church and team name from the invite, display name, and the "I am 16 or older" confirmation.'],
    states: svs('join', [['normal', 'Normal'], ['expired', 'Invite expired'], ['member', 'Already a member']]), c: [],
    note: 'Join stays disabled until the age box is ticked. Then it lands on This Sunday.' },
  { id: 'invite', n: 5, name: 'Invite', tab: 'First run', purpose: ['Share a link or a 6-character code.', 'List of invited and joined people with roles.'], states: [], c: [],
    note: 'Share link marks the link as copied. Nothing is sent.' },
  { id: 'sunday', n: 6, name: 'This Sunday (home)', tab: 'Sunday', purpose: ['Next service, team and my role.', 'The lineup with key and tempo, ready progress, an announcement banner and a large Start stage mode.'],
    states: [...svs('sunday', [['normal', 'Normal'], ['nochurch', 'No church yet'], ['none', 'No lineup yet (leader sees Build lineup)']]), NET], c: [1, 6],
    note: 'The leader also sees Team ready and Edit. The member sees the same screen read-only. Ready counts are real: mark songs in Practice.' },
  { id: 'lineup', n: 7, name: 'Lineup', tab: 'Sunday', purpose: ['Songs in order with key, tempo, time signature, arrangement, notes and links.', 'The leader\'s script note and who is serving.', 'Member: open, practice, mark ready. Leader: edit, publish.'], states: [], c: [1, 6],
    note: 'Publish shows only to the leader while the lineup is a draft.' },
  { id: 'editor', n: 8, name: 'Lineup editor (leader)', tab: 'Sunday', purpose: ['Add songs, reorder, set key, tempo, time signature and arrangement, add notes, script note and links.', 'Publish notifies scheduled members.'],
    states: [{ l: 'Draft', a: 'pub:0', on: () => !S.pub }, { l: 'Published', a: 'pub:1', on: () => S.pub }], c: [1, 2],
    note: 'The arrows stand in for dragging and do reorder the lineup everywhere. Only leaders reach this screen.' },
  { id: 'stage', n: 9, name: 'Stage mode', tab: 'Sunday', purpose: ['Full screen and dark. The chart in the set key, now and next song, page dots, beat lights.', 'Tap zones, pedal keys, a one-tap click and a small menu. Exit takes a one-second hold.'],
    states: [NET, { l: 'Last page of the last song', a: 'stagelast', on: () => S.st === 4 && S.pg === 1 - 1 + (SONGS[S.ord[4]].pages - 1) }, { l: 'Light stage appearance', a: 'stage:toggle', on: () => S.stageLight }, { l: 'Long press a chord for its diagram (press and hold a chord)' }], c: [3, 4, 5],
    note: 'Tap the right two thirds or press the right arrow, space or page down key to turn pages. The left third goes back.' },
  { id: 'songs', n: 10, name: 'Song list', tab: 'Library', purpose: ['Search, filters for key, starter or church songs and archived.', 'Each row shows title, writer, key, tempo and a Starter badge. Add song (leaders) opens three choices.'],
    states: svs('songs', [['normal', 'Normal'], ['empty', 'Empty library, with a pointer to the starter hymns']]), c: [7],
    note: 'Filters Starter and Church work. Search and the key filter are pictures. Only Amazing Grace and It Is Well with My Soul have charts.' },
  { id: 'chart', n: 11, name: 'Song chart', tab: 'Library', purpose: ['Chords over lyrics with one toolbar: Key, Capo, Lyrics only, Click, text size and Notes, plus 1 4 5 numbers.', 'Tap a chord for its diagram; tap a line for a private note.'],
    states: [{ l: 'Capo on', a: 'c:2', on: () => ck().capo > 0 }, { l: 'Not the team key', a: 'keyme', on: () => !!(ck().mine && ck().mine !== ck().team) }, { l: 'Lyrics only', a: 'lyr', on: () => S.lyr },
      { l: 'Chord sheet open', a: 'chord:C', on: () => S.sheet === 'chord' }, { l: 'Metronome playing with auto-scroll', a: 'chartclick', on: () => S.metro && S.scroll }, { l: 'Personal practice tempo', a: 'tempo:-12', on: () => S.tempo !== SONGS[S.ci].bpm },
      { l: 'Notes shown and hidden', a: 'notes', on: () => !S.notesOn }, { l: 'Two columns', a: 'cols:2', on: () => S.cols === '2' || (S.cols === 'auto' && isPad()) }, { l: 'Fitted on iPad, one column on iPhone', a: 'dev:toggle', on: () => S.dev === 'ipad' },
      { l: 'Too long to fit (pages)', a: 'sv:chart:long', on: () => S.sv.chart === 'long' }, { l: 'Dark appearance', a: 'app:toggle', on: () => S.app === 'dark' }], c: [2, 3, 4, 8],
    note: 'Keys respell with real sharps and flats. Capo shapes and 1 4 5 numbers are real. The diagram strip is not drawn.' },
  { id: 'songedit', n: 12, name: 'Song editor (leader)', tab: 'Library', purpose: ['ChordPro text with a live preview, required credit fields, section markers and revision history with restore.'],
    states: svs('songedit', [['normal', 'Normal'], ['conflict', 'Conflict: your version or theirs']]), c: [7],
    note: 'Paste ChordPro and Fill credits stand in for typing. Save needs both.' },
  { id: 'plist', n: 13, name: 'Practice list', tab: 'Practice', purpose: ['This Sunday\'s songs with my ready mark for each.', 'Tools: Tuner, Metronome, Own audio.'], states: [], c: [6],
    note: 'Marking a song ready updates Mine ready on This Sunday. A check mark, never a score.' },
  { id: 'practice', n: 14, name: 'Practice song', tab: 'Practice', purpose: ['The chart in the set key with the song toolbar and click bar.', 'Count-in at the set tempo, arrangement chips, Mark ready, a link to Own audio and my notes.'], states: [], c: [2, 8],
    note: 'Chips only highlight. Tap Click to hear and see the count-in.' },
  { id: 'audio', n: 15, name: 'Own-audio player', tab: 'Practice', purpose: ['Import a file, loop between A and B on a waveform, play and pause, key from -12 to +12, tempo from 50% to 150%.'], states: [], c: [5],
    note: 'No audio is played. The waveform is drawn. The file stays on the device.' },
  { id: 'tuner', n: 16, name: 'Tuner', tab: 'Practice', purpose: ['Note name, a needle with cents sharp or flat, the six guitar strings as a guide.'], states: [], c: [5],
    note: 'Pretend readings per string. A real tuner listens to the microphone.' },
  { id: 'metro', n: 17, name: 'Metronome', tab: 'Practice', purpose: ['Tempo with tap tempo, time signature, accent, count-in and this lineup\'s saved tempos.'], states: [], c: [5, 8],
    note: 'Tap tempo is real: tap four times. The tick is made by the browser.' },
  { id: 'feed', n: 18, name: 'Feed', tab: 'Team', purpose: ['Announcements pinned on top, devotions and prayer requests with their expiry.', 'A "praying" reaction with a count; a menu to report or block.'],
    states: svs('feed', [['normal', 'Normal'], ['empty', 'Empty feed']]), c: [1], note: 'Praying counts up when tapped.' },
  { id: 'newpost', n: 19, name: 'New post', tab: 'Team', purpose: ['Type (announcement for leaders, devotion, prayer request), text, and for prayer a "keep after 30 days" switch.'], states: [], c: [1],
    note: 'Announcement is disabled for members. Post adds a prayer request to the feed.' },
  { id: 'rota', n: 20, name: 'Rota', tab: 'Team', purpose: ['Service dates by month with roles and people. My services are highlighted.', 'Leader action: assign people.'], states: [], c: [1],
    note: 'Leaders tap a role to assign a person.' },
  { id: 'members', n: 21, name: 'Members and teams', tab: 'Team', purpose: ['Members with roles and teams, invite, change a role (leader), and the review queue of reported posts (leader).'], states: [], c: [1],
    note: 'Leaders tap a role to change it, and Keep or Remove the reported post.' },
  { id: 'settings', n: 22, name: 'Settings', tab: 'Settings', purpose: ['Display name, notifications by kind, Calendar, Worship Focus setup, appearance, stage appearance, text size, hand over the church, delete my account, contact and privacy.'], states: [], c: [1],
    note: 'Appearance and stage appearance change the chart and stage mode. Owner admin shows only for the owner.' },
  { id: 'admin', n: 23, name: 'Owner admin (owner only)', tab: 'Settings', purpose: ['Announcements, maintenance message, minimum app version, feature switches, blocked churches, usage counts.'], states: [], c: [1],
    note: 'Only the owner reaches this screen. Switch Role to Owner · Roj.' },
];
// biome-ignore lint/correctness/noUnusedVariables: index.html reads it
const CONCEPTS = [
  { id: 'c1', n: 1, name: 'Same screens, two roles' }, { id: 'c2', n: 2, name: 'Team key and my key' }, { id: 'c3', n: 3, name: 'Capo shapes' }, { id: 'c4', n: 4, name: 'The whole song on one screen' },
  { id: 'c5', n: 5, name: 'Offline is normal' }, { id: 'c6', n: 6, name: 'Ready marks, never scores' }, { id: 'c7', n: 7, name: 'Three library layers' }, { id: 'c8', n: 8, name: 'My practice tempo and the team tempo' },
];
// biome-ignore lint/correctness/noUnusedVariables: index.html reads it
const PRD_REF = { welcome: '7.3 screen 1', choose: '7.3 screen 2', create: '7.3 screen 3', join: '7.3 screen 4', invite: '7.3 screen 5', sunday: '7.3 screen 6', lineup: '7.3 screen 7', editor: '7.3 screen 8', stage: '7.3 screen 9', songs: '7.3 screen 10', chart: '7.3 screen 11', songedit: '7.3 screen 12', plist: '7.3 screen 13', practice: '7.3 screen 14', audio: '7.3 screen 15', tuner: '7.3 screen 16', metro: '7.3 screen 17', feed: '7.3 screen 18', newpost: '7.3 screen 19', rota: '7.3 screen 20', members: '7.3 screen 21', settings: '7.3 screen 22', admin: '7.3 screen 23' };
