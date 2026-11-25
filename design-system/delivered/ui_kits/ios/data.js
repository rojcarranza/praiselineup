window.PL = (function () {
  const KEYS = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];
  const FLAT_KEYS = ['F', 'B♭', 'E♭', 'A♭', 'D♭'];
  const people = [
    { name: 'Anna Visser', role: 'Leader · Acoustic guitar' },
    { name: 'Daniel Bakker', role: 'Keys' },
    { name: 'Ruth Jansen', role: 'Drums' },
    { name: 'Mark de Boer', role: 'Bass' },
    { name: 'Esther de Vries', role: 'Vocals' },
  ];
  const songs = [
    { id: 'holy', title: 'Holy, Holy, Holy', artist: 'Reginald Heber', key: 'D', time: '4/4', bpm: 92, starter: true, ready: true,
      credits: ['Words: Reginald Heber (1826) · Music: John B. Dykes (1861)', 'Public domain · Songbook', 'CCLI Licence 1234567'],
      sections: [
        { label: 'Verse 1', lines: ['[D]Holy, holy, [Bm]holy! [G]Lord God Al[D]mighty!', 'Early in the [A]morning our [D]song shall rise to [A]Thee;', '[D]Holy, holy, [Bm]holy, [G]merciful and [D]mighty!', '[G]God in three [D]Persons, [A]blessèd Trini[D]ty!'] },
        { label: 'Verse 2', lines: ['[D]Holy, holy, [Bm]holy! [G]All the saints a[D]dore Thee,', 'Casting down their [A]golden crowns a[D]round the glassy [A]sea;'] },
        { repeat: 'Verse 1' } ] },
    { id: 'fount', title: 'Come Thou Fount', artist: 'Robert Robinson', key: 'D', time: '3/4', bpm: 90, starter: true, ready: true,
      credits: ['Words: Robert Robinson (1758)', 'Public domain · Songbook'],
      sections: [{ label: 'Verse 1', lines: ['[D]Come, Thou Fount of [G]every [D]blessing,', 'Tune my heart to [A]sing Thy [D]grace;', '[D]Streams of mercy, [G]never [D]ceasing,', 'Call for songs of [A]loudest [D]praise.'] }, { label: 'Chorus', lines: ['[G]Teach me some me[D]lodious sonnet,', '[G]Sung by flaming [A]tongues a[D]bove.'] }] },
    { id: 'vision', title: 'Be Thou My Vision', artist: 'Traditional Irish', key: 'D', time: '3/4', bpm: 84, starter: true, ready: false,
      credits: ['Words: Irish, tr. Mary E. Byrne (1905)', 'Public domain · Songbook'],
      sections: [{ label: 'Verse 1', lines: ['[D]Be Thou my [G]vision, O [D]Lord of my [A]heart;', '[D]Naught be all [G]else to me, [D]save that Thou [A]art.', '[Bm]Thou my best [G]thought, by [D]day or by [A]night,', '[G]Waking or [D]sleeping, Thy [A]presence my [D]light.'] }] },
    { id: 'well', title: 'It Is Well with My Soul', artist: 'Horatio Spafford', key: 'C', time: '4/4', bpm: 76, starter: true, ready: false,
      credits: ['Words: Horatio G. Spafford (1873) · Music: Philip P. Bliss (1876)', 'Public domain · Songbook'],
      sections: [
        { label: 'Verse 1', lines: ['When [C]peace like a [F]river at[C]tendeth my way,', 'When [C]sorrows like [Am]sea billows [D7]roll;[G]', '[C]Whatever my [F]lot, Thou hast [C]taught me to [Am]say,', 'It is [C]well, it is [G7]well with my [C]soul.'] },
        { label: 'Chorus', note: 'build', lines: ['It is [C]well [G]with my [C]soul,', 'It is [F]well, it is [G]well with my [C]soul.'] },
        { label: 'Verse 3', lines: [{ text: 'My [C]sin, oh, the [F]bliss of this [C]glorious thought!', note: 'softly here' }, 'My [C]sin, not in [Am]part but the [D7]whole,[G]'] },
        { repeat: 'Chorus' } ] },
    { id: 'grace', title: 'Amazing Grace', artist: 'John Newton', key: 'G', time: '3/4', bpm: 72, starter: true, ready: false,
      credits: ['Words: John Newton (1779)', 'Public domain · Songbook', 'CCLI Licence 1234567'],
      sections: [
        { label: 'Verse 1', lines: ['A[G]mazing [G7]grace, how [C]sweet the [G]sound', 'That [G]saved a [Em]wretch like [D]me!', 'I [G]once was [G7]lost, but [C]now am [G]found;', 'Was [G]blind, but [D]now I [G]see.'] },
        { label: 'Verse 2', lines: ['\'Twas [G]grace that [G7]taught my [C]heart to [G]fear,', 'And [G]grace my [Em]fears re[D]lieved;', 'How [G]precious [G7]did that [C]grace ap[G]pear', 'The [G]hour I [D]first be[G]lieved.'] },
        { label: 'Verse 3', lines: ['Through [G]many [G7]dangers, [C]toils and [G]snares,', 'I [G]have al[Em]ready [D]come;', '\'Tis [G]grace hath [G7]brought me [C]safe thus [G]far,', 'And [G]grace will [D]lead me [G]home.'] },
        { repeat: 'Verse 1' } ] },
  ];
  const addNote = (id, si, li, note) => { const s = songs.find(x => x.id === id); const l = s.sections[si].lines[li]; s.sections[si].lines[li] = typeof l === 'string' ? { text: l, note } : { ...l, note }; };
  const stageNotes = { holy: 'Keys pad intro, 4 bars. Full band from verse 2.', fount: 'Ruth: brushes on verse 1, sticks from the chorus.', vision: 'Pray after this song. Keys hold a pad into It Is Well.', well: 'Last chorus a cappella. Watch Anna for the cut-off.', grace: 'Anna on capo 2. Slow and gentle.' };
  songs.forEach(s => { s.stageNote = stageNotes[s.id]; });
  const drums = { holy: ['Straight 8ths · toms build into verse 2', '8ths', 1], fount: ['Brushes verse 1, sticks from the chorus', '8ths', 1], vision: ['Gentle 6-feel · rides on cymbals', 'Triplets', 1], well: ['Half-time chorus · out on last chorus', '8ths', 2], grace: ['Cross-stick waltz · drums out verse 3', '8ths', 1] };
  songs.forEach(s => { const d = drums[s.id]; if (d) { s.feel = d[0]; s.sub = d[1]; s.countIn = d[2]; } });
  addNote('holy', 0, 0, 'keys only'); songs[0].sections[1].note = 'full band';
  songs[1].sections[1].note = 'build';
  addNote('vision', 0, 3, 'slow down, hold last chord');
  addNote('grace', 0, 1, 'softly here'); songs[4].sections[2].note = 'drums out';
  const custom = [];
  const SH = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'], FL = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'], IDX = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
  const tNote = (n, by, f) => { const m = n.match(/^([A-G])([#b♯♭]?)$/); if (!m) return n; let i = IDX[m[1]] + (/[#♯]/.test(m[2]) ? 1 : /[b♭]/.test(m[2]) ? -1 : 0); i = ((i + by) % 12 + 12) % 12; return (f ? FL : SH)[i]; };
  const tChord = (c, by, f) => { const m = c.match(/^([A-G][#b♯♭]?)([^/]*)(?:\/([A-G][#b♯♭]?))?$/); if (!m) return c; return tNote(m[1], by, f) + m[2] + (m[3] ? '/' + tNote(m[3], by, f) : ''); };
  const transposeLine = (l, by, f) => { const t = typeof l === 'string' ? l : l.text; const out = t.replace(/\[([^\]]+)\]/g, (_, c) => '[' + tChord(c, by, f) + ']'); return typeof l === 'string' ? out : { ...l, text: out }; };
  const library = songs.concat([
    { id: 'doxology', title: 'Doxology', artist: 'Thomas Ken', key: 'G', time: '4/4', bpm: 80, starter: true },
    { id: 'great', title: 'Great Is Thy Faithfulness', artist: 'Thomas Chisholm', key: 'D', time: '3/4', bpm: 78, starter: true },
    { id: 'blessed', title: 'Blessed Assurance', artist: 'Fanny Crosby', key: 'D', time: '9/8', bpm: 66, starter: true },
    { id: 'riverside', title: 'Riverside Benediction', artist: 'Anna Visser', key: 'A', time: '4/4', bpm: 70, starter: false },
    { id: 'rock', title: 'Rock of Ages', artist: 'Augustus Toplady', key: 'B♭', time: '3/4', bpm: 74, starter: true },
  ]);
  // Guitar shapes, low E → high E
  const chords = {
    'C': { frets: ['x', 3, 2, 0, 1, 0], fingers: [0, 3, 2, 0, 1, 0] },
    'D': { frets: ['x', 'x', 0, 2, 3, 2], fingers: [0, 0, 0, 1, 3, 2] },
    'D7': { frets: ['x', 'x', 0, 2, 1, 2], fingers: [0, 0, 0, 2, 1, 3] },
    'E': { frets: [0, 2, 2, 1, 0, 0], fingers: [0, 2, 3, 1, 0, 0] },
    'Em': { frets: [0, 2, 2, 0, 0, 0], fingers: [0, 2, 3, 0, 0, 0] },
    'F': { frets: [1, 3, 3, 2, 1, 1], fingers: [1, 3, 4, 2, 1, 1], barre: { fret: 1, from: 0, to: 5 } },
    'G': { frets: [3, 2, 0, 0, 0, 3], fingers: [2, 1, 0, 0, 0, 3] },
    'G7': { frets: [3, 2, 0, 0, 0, 1], fingers: [3, 2, 0, 0, 0, 1] },
    'A': { frets: ['x', 0, 2, 2, 2, 0], fingers: [0, 0, 1, 2, 3, 0] },
    'A7': { frets: ['x', 0, 2, 0, 2, 0], fingers: [0, 0, 2, 0, 3, 0] },
    'Am': { frets: ['x', 0, 2, 2, 1, 0], fingers: [0, 0, 2, 3, 1, 0] },
    'Bm': { frets: ['x', 2, 4, 4, 3, 2], fingers: [0, 1, 3, 4, 2, 1], barre: { fret: 2, from: 1, to: 5 } },
    'B': { frets: ['x', 2, 4, 4, 4, 2], fingers: [0, 1, 2, 3, 4, 1], barre: { fret: 2, from: 1, to: 5 } },
  };
  const roles = [
    { id: 'Leader', icon: 'flag' }, { id: 'Acoustic guitar', icon: 'guitar' }, { id: 'Keys', icon: 'piano' },
    { id: 'Drums', icon: 'drum' }, { id: 'Bass', icon: 'guitar' }, { id: 'Vocals', icon: 'mic-vocal' } ];
  const extra = ['Sam Mulder', 'Lotte Smit'];
  const schedule = [
    { id: 'n1', date: 'Sun 1 Nov', long: 'Sunday 1 November', time: '10:00', lineup: 'Published', assign: { 'Leader': 'Anna Visser', 'Acoustic guitar': 'Anna Visser', 'Keys': 'Daniel Bakker', 'Drums': 'Ruth Jansen', 'Bass': 'Mark de Boer', 'Vocals': 'Esther de Vries' } },
    { id: 'n8', date: 'Sun 8 Nov', long: 'Sunday 8 November', time: '10:00', lineup: 'Draft', assign: { 'Leader': 'Anna Visser', 'Acoustic guitar': 'Anna Visser', 'Keys': 'Lotte Smit', 'Drums': 'Ruth Jansen', 'Bass': 'Mark de Boer', 'Vocals': 'Esther de Vries' } },
    { id: 'n15', date: 'Sun 15 Nov', long: 'Sunday 15 November', time: '10:00', lineup: null, assign: { 'Leader': 'Daniel Bakker', 'Acoustic guitar': 'Sam Mulder', 'Keys': 'Daniel Bakker', 'Drums': 'Ruth Jansen', 'Bass': null, 'Vocals': 'Esther de Vries' } },
    { id: 'n22', date: 'Sun 22 Nov', long: 'Sunday 22 November', time: '10:00', lineup: null, assign: { 'Leader': 'Anna Visser', 'Acoustic guitar': 'Anna Visser', 'Keys': 'Daniel Bakker', 'Drums': null, 'Bass': 'Mark de Boer', 'Vocals': 'Lotte Smit' } } ];
  const ki = k => KEYS.indexOf(k);
  const shift = (k, by) => KEYS[((ki(k) + by) % 12 + 12) % 12];
  return { custom, transposeLine, roles, extra, schedule, KEYS, FLAT_KEYS, people, songs, library, chords, ki, shift };
})();

(() => {
  const L = (t) => t;
  PL.bandSongs = [
    { id: 'river', title: 'Down to the River to Pray', artist: 'Traditional', key: 'D', time: '4/4', bpm: 80, group: 'band', feel: 'Gospel shuffle, brushes', stageNote: 'A cappella first verse, band in on the chorus.',
      sections: [{ label: 'Verse', lines: ['[D]As I went [G]down in the [D]river to pray,', '[D]Studying a[A]bout that good old way,', 'And [D]who shall [G]wear the [D]starry crown?', '[D]Good Lord, [A]show me the [D]way!'] }, { label: 'Chorus', lines: ['O [D]sisters, let\'s go [G]down,', '[D]Let\'s go down, [A]come on down,'] }] },
    { id: 'rising', title: 'House of the Rising Sun', artist: 'Traditional', key: 'Am', time: '6/8', bpm: 76, group: 'band', feel: 'Slow 6/8, arpeggios', stageNote: 'Four bars of guitar alone, then all in.',
      sections: [{ label: 'Verse 1', lines: ['There [Am]is a [C]house in [D]New Or[F]leans', 'They [Am]call the [C]Rising [E]Sun,', 'And it\'s [Am]been the [C]ruin of [D]many a poor [F]boy,', 'And [Am]God, I [E]know I\'m [Am]one.'] }] },
    { id: 'saints', title: 'When the Saints Go Marching In', artist: 'Traditional', key: 'F', time: '4/4', bpm: 160, group: 'band', feel: 'Fast two-beat, loud', stageNote: 'Everyone sings the last chorus. Big ending.',
      sections: [{ label: 'Chorus', lines: ['Oh, when the [F]saints go marching in,', 'Oh, when the saints go marching [C]in,', 'Oh, Lord, I [F]want to [Bb]be in that number,', 'When the [F]saints go [C]marching [F]in.'] }] },
    { id: 'wayfaring', title: 'Wayfaring Stranger', artist: 'Traditional', key: 'Em', time: '4/4', bpm: 72, group: 'mine', feel: 'Slow, half-time',
      sections: [{ label: 'Verse 1', lines: ['[Em]I am a poor way[Am]faring [Em]stranger,', '[Em]Travelling through this [B7]world of [Em]woe,', 'Yet [Em]there\'s no sickness, [Am]toil nor [Em]danger', '[Em]In that bright [B7]land to which I [Em]go.'] }] },
    { id: 'scarborough', title: 'Scarborough Fair', artist: 'Traditional', key: 'Am', time: '3/4', bpm: 96, group: 'mine', feel: 'Waltz, light',
      sections: [{ label: 'Verse 1', lines: ['[Am]Are you going to [G]Scarborough [Am]Fair?', '[C]Parsley, [Am]sage, rose[D]mary and [Am]thyme,', 'Re[Am]member me to [C]one who lives [G]there,', '[Am]She once [G]was a true love of [Am]mine.'] }] }
  ];
  PL.findSong = id => PL.songs.find(s => s.id === id) || PL.bandSongs.find(s => s.id === id) || (PL.custom || []).find(s => s.id === id);
  PL.gig = { title: 'De Kroeg', place: 'De Kroeg, Utrecht', eyebrow: 'Friday 6 November · 20:30', ann: 'Load-in at 19:00 at De Kroeg, Utrecht. Two sets of 45 minutes.', sets: [['river', 'rising', 'wayfaring'], ['saints', 'scarborough']] };
  PL.openMic = ['wayfaring', 'scarborough', 'fount', 'grace', 'rising'];
  PL.stageSongs = () => { const st = PL.stageSet; if (!st) return PL.songs; if (st.sets) return st.sets.flatMap((set, si) => set.map((id, k) => ({ ...PL.findSong(id), setNo: si + 1, setIdx: k + 1, setLen: set.length }))); return st.ids.map(PL.findSong); };
  PL.lineup = [
    { weekday: 'Sun', day: '8', title: 'This Sunday', kind: 'Service', sub: 'Riverside Church · drums · 3 of 5 ready', group: 'church' },
    { weekday: 'Tue', day: '10', title: 'Rehearsal', kind: 'Rehearsal', sub: 'Studio 3 · you: drums', group: 'band', groupName: 'The Wanderers' },
    { weekday: 'Sun', day: '15', title: 'Service', kind: 'Service', sub: 'Riverside Church · not scheduled', group: 'church' },
    { weekday: 'Sat', day: '21', title: 'A wedding', kind: 'Gig', sub: 'Amersfoort · 1 set', group: 'band', groupName: 'The Wanderers' }
  ];
  PL.bandPeople = [{ name: 'Sam Mulder', role: 'Leader · Guitar' }, { name: 'Lotte Smit', role: 'Vocals' }, { name: 'Bram de Wit', role: 'Bass' }, { name: 'Ruth Jansen', role: 'Drums' }];
  const MODES = {
    'Just me': { id: 'Just me', solo: true, groups: [], home: 'Practice', tab: 'Practice', tabIcon: 'guitar', tab4: 'Groups', eyebrow: 'Your songs', when: 'today', group: 'Just me', groupWord: null, team: null, events: 'practice reminders', settingsHead: 'Practice', me: 'Ruth Jansen' },
    'Band': { id: 'Band', groups: ['band'], home: 'Next gig', tab: 'Gigs', tabIcon: 'calendar', tab4: 'Band', eyebrow: 'Friday 6 November · 20:30', when: 'Friday', group: 'The Wanderers', groupWord: 'band', team: 'The Wanderers', events: 'gigs and rehearsals', settingsHead: 'Gigs', me: 'Ruth Jansen' },
    'Church': { id: 'Church', groups: ['church'], home: 'This Sunday', tab: 'Sunday', tabIcon: 'sun', tab4: 'Team', eyebrow: 'Sunday 8 November · 10:00', when: 'Sunday', group: 'Riverside Church', groupWord: 'church', team: 'Sunday band', events: 'services', ann: 'Run-through at 9:15. Ruth, the click is on in-ears this week.', noteTitle: "Anna's run sheet", note: 'Pray after Be Thou My Vision, then keys pad into It Is Well. Last chorus a cappella.', settingsHead: 'Sundays' },
    'Band + church': { id: 'Band + church', groups: ['band', 'church'], home: 'Lineup', tab: 'Lineup', tabIcon: 'list-music', tab4: 'Groups', eyebrow: 'This week', when: 'Friday', group: 'Two groups', groupWord: 'group', team: null, events: 'dates', settingsHead: 'Dates', me: 'Ruth Jansen' }
  };
  PL.GROUPS = { band: { id: 'band', name: 'The Wanderers', kind: 'Band', icon: 'music-2', sub: 'Band · 4 people · drums', code: 'K7Q-4MD' }, church: { id: 'church', name: 'Riverside Church', kind: 'Church', icon: 'church', sub: 'Church · Sunday band · drums', code: 'RVS-4K2' } };
  PL.MODES = MODES;
  PL.mode = () => MODES[PL.modeName] || MODES.Church;
})();

// Library, libraries first (PRD 10): the rest of each library's songs, their tags, and the two shelves the home can show.
// Every title here is a public-domain hymn or a traditional song; the catalog's are made up for the design.
(() => {
  const S = (id, title, artist, key, time, bpm, tags) => ({ id, title, artist, key, time, bpm, tags: tags || [] });
  PL.libraryExtra = {
    church: [
      S('abide', 'Abide with Me', 'Henry F. Lyte', 'E♭', '4/4', 66, ['Evening']),
      S('creatures', 'All Creatures of Our God and King', 'Francis of Assisi', 'D', '3/4', 88, ['Opening']),
      S('allhail', "All Hail the Power of Jesus' Name", 'Edward Perronet', 'G', '4/4', 96, ['Opening']),
      S('fortress', 'A Mighty Fortress Is Our God', 'Martin Luther', 'C', '4/4', 84),
      S('andcan', 'And Can It Be', 'Charles Wesley', 'G', '4/4', 100, ['Response']),
      S('risen', 'Christ the Lord Is Risen Today', 'Charles Wesley', 'C', '4/4', 104, ['Easter']),
      S('crown', 'Crown Him with Many Crowns', 'Matthew Bridges', 'D', '4/4', 92, ['Opening', 'Easter']),
      S('fairest', 'Fairest Lord Jesus', 'German, 1677', 'E♭', '4/4', 72),
      S('beauty', 'For the Beauty of the Earth', 'Folliott S. Pierpoint', 'G', '4/4', 100, ['Opening']),
      S('howfirm', 'How Firm a Foundation', 'Rippon’s Selection, 1787', 'G', '3/4', 96),
      S('needthee', 'I Need Thee Every Hour', 'Annie S. Hawks', 'G', '4/4', 80, ['Response']),
      S('surrender', 'I Surrender All', 'Judson W. Van DeVenter', 'D', '4/4', 78, ['Response']),
      S('paidall', 'Jesus Paid It All', 'Elvina M. Hall', 'D', '4/4', 80, ['Communion']),
      S('joyful', 'Joyful, Joyful, We Adore Thee', 'Henry van Dyke', 'G', '4/4', 108, ['Opening']),
      S('justasi', 'Just As I Am', 'Charlotte Elliott', 'D', '3/4', 72, ['Response']),
      S('leaning', 'Leaning on the Everlasting Arms', 'Elisha A. Hoffman', 'G', '4/4', 104),
      S('nearer', 'Nearer, My God, to Thee', 'Sarah F. Adams', 'G', '4/4', 70, ['Evening']),
      S('nothing', 'Nothing but the Blood', 'Robert Lowry', 'G', '4/4', 100, ['Communion']),
      S('thousand', 'O for a Thousand Tongues to Sing', 'Charles Wesley', 'G', '4/4', 96, ['Opening']),
      S('worship', 'O Worship the King', 'Robert Grant', 'G', '3/4', 96, ['Opening']),
      S('praiselord', 'Praise to the Lord, the Almighty', 'Joachim Neander', 'G', '3/4', 104, ['Opening']),
      S('softly', 'Softly and Tenderly', 'Will L. Thompson', 'F', '4/4', 72, ['Response']),
      S('fathersworld', "This Is My Father's World", 'Maltbie D. Babcock', 'D', '4/4', 92),
      S('tisso', '’Tis So Sweet to Trust in Jesus', 'Louisa M. R. Stead', 'G', '4/4', 92),
      S('friend', 'What a Friend We Have in Jesus', 'Joseph M. Scriven', 'F', '4/4', 84),
      S('survey', 'When I Survey the Wondrous Cross', 'Isaac Watts', 'F', '4/4', 70, ['Communion', 'Easter']),
      S('standing', 'Standing on the Promises', 'R. Kelso Carter', 'B♭', '4/4', 112),
    ],
    band: [
      S('circle', 'Will the Circle Be Unbroken', 'Ada R. Habershon', 'G', '4/4', 116, ['Encore']),
      S('swing', 'Swing Low, Sweet Chariot', 'Traditional', 'D', '4/4', 72, ['Slow']),
      S('shenandoah', 'Shenandoah', 'Traditional', 'D', '4/4', 66, ['Slow']),
      S('waterwide', 'The Water Is Wide', 'Traditional', 'G', '4/4', 76, ['Slow']),
      S('gotell', 'Go Tell It on the Mountain', 'Traditional', 'G', '4/4', 112, ['Set opener']),
      S('sunny', 'Keep On the Sunny Side', 'Ada Blenkhorn', 'G', '4/4', 120, ['Set opener']),
      S('wade', 'Wade in the Water', 'Traditional', 'Em', '4/4', 92),
      S('cripple', 'Cripple Creek', 'Traditional', 'A', '4/4', 140, ['Encore']),
      S('midnight', 'Midnight Special', 'Traditional', 'G', '4/4', 116),
    ],
    mine: [
      S('barbara', 'Barbara Allen', 'Traditional', 'G', '3/4', 88, ['Practice']),
      S('salley', 'Down by the Salley Gardens', 'W. B. Yeats', 'D', '3/4', 80),
      S('skye', 'The Skye Boat Song', 'Harold Boulton', 'G', '6/8', 84, ['Practice']),
    ],
    songbook: [
      S('allcreatures-sb', 'All Creatures of Our God and King', 'Francis of Assisi', 'E♭', '3/4', 88),
      S('nearer-sb', 'Nearer, My God, to Thee', 'Sarah F. Adams', 'F', '4/4', 70),
      S('whatafriend-sb', 'What a Friend We Have in Jesus', 'Joseph M. Scriven', 'G', '4/4', 84),
    ],
    catalog: [
      S('cat-morning', 'Morning Psalm', 'E. Hartman', 'D', '4/4', 74),
      S('cat-steady', 'Steady Hands', 'J. Okafor', 'A', '4/4', 82),
      S('cat-harbour', 'Harbour Light', 'M. Lindqvist', 'G', '6/8', 68),
      S('cat-every', 'Every Breath', 'E. Hartman', 'E', '4/4', 70),
    ],
  };
  // Tags on the songs data.js already lists, as a person might give them.
  PL.songTags = { holy: ['Opening'], fount: ['Response'], vision: ['Response'], well: ['Response', 'Evening'], grace: ['Communion'], riverside: ['Closing'],
    river: ['Set opener'], rising: ['Slow'], saints: ['Encore'], wayfaring: ['Practice', 'Slow'], scarborough: ['Practice'] };
  // Library ids with song ids: the charts this person opened last on this device, and the songs added last across their libraries.
  PL.recentOpened = [['church', 'well'], ['band', 'river'], ['mine', 'wayfaring'], ['songbook', 'doxology'], ['church', 'grace']];
  PL.recentAdded = [['church', 'standing'], ['band', 'midnight'], ['mine', 'skye'], ['church', 'survey'], ['band', 'cripple']];
})();
