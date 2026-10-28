window.PE = (function () {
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
      credits: ['Words: Reginald Heber (1826) · Music: John B. Dykes (1861)', 'Public domain · Starter library', 'CCLI Licence 1234567'],
      sections: [
        { label: 'Verse 1', lines: ['[D]Holy, holy, [Bm]holy! [G]Lord God Al[D]mighty!', 'Early in the [A]morning our [D]song shall rise to [A]Thee;', '[D]Holy, holy, [Bm]holy, [G]merciful and [D]mighty!', '[G]God in three [D]Persons, [A]blessèd Trini[D]ty!'] },
        { label: 'Verse 2', lines: ['[D]Holy, holy, [Bm]holy! [G]All the saints a[D]dore Thee,', 'Casting down their [A]golden crowns a[D]round the glassy [A]sea;'] },
        { repeat: 'Verse 1' } ] },
    { id: 'fount', title: 'Come Thou Fount', artist: 'Robert Robinson', key: 'D', time: '3/4', bpm: 90, starter: true, ready: true,
      credits: ['Words: Robert Robinson (1758)', 'Public domain · Starter library'],
      sections: [{ label: 'Verse 1', lines: ['[D]Come, Thou Fount of [G]every [D]blessing,', 'Tune my heart to [A]sing Thy [D]grace;', '[D]Streams of mercy, [G]never [D]ceasing,', 'Call for songs of [A]loudest [D]praise.'] }, { label: 'Chorus', lines: ['[G]Teach me some me[D]lodious sonnet,', '[G]Sung by flaming [A]tongues a[D]bove.'] }] },
    { id: 'vision', title: 'Be Thou My Vision', artist: 'Traditional Irish', key: 'D', time: '3/4', bpm: 84, starter: true, ready: false,
      credits: ['Words: Irish, tr. Mary E. Byrne (1905)', 'Public domain · Starter library'],
      sections: [{ label: 'Verse 1', lines: ['[D]Be Thou my [G]vision, O [D]Lord of my [A]heart;', '[D]Naught be all [G]else to me, [D]save that Thou [A]art.', '[Bm]Thou my best [G]thought, by [D]day or by [A]night,', '[G]Waking or [D]sleeping, Thy [A]presence my [D]light.'] }] },
    { id: 'well', title: 'It Is Well with My Soul', artist: 'Horatio Spafford', key: 'C', time: '4/4', bpm: 76, starter: true, ready: false,
      credits: ['Words: Horatio G. Spafford (1873) · Music: Philip P. Bliss (1876)', 'Public domain · Starter library'],
      sections: [
        { label: 'Verse 1', lines: ['When [C]peace like a [F]river at[C]tendeth my way,', 'When [C]sorrows like [Am]sea billows [D7]roll;[G]', '[C]Whatever my [F]lot, Thou hast [C]taught me to [Am]say,', 'It is [C]well, it is [G7]well with my [C]soul.'] },
        { label: 'Chorus', note: 'build', lines: ['It is [C]well [G]with my [C]soul,', 'It is [F]well, it is [G]well with my [C]soul.'] },
        { label: 'Verse 3', lines: [{ text: 'My [C]sin, oh, the [F]bliss of this [C]glorious thought!', note: 'softly here' }, 'My [C]sin, not in [Am]part but the [D7]whole,[G]'] },
        { repeat: 'Chorus' } ] },
    { id: 'grace', title: 'Amazing Grace', artist: 'John Newton', key: 'G', time: '3/4', bpm: 72, starter: true, ready: false,
      credits: ['Words: John Newton (1779)', 'Public domain · Starter library', 'CCLI Licence 1234567'],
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
