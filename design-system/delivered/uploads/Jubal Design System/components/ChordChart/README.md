Renders a song as chords over lyrics from ChordPro-style lines; the heart of song chart, practice and stage mode.
```jsx
<ChordChart transpose={2} capo={2} columns={1} size={18}
  sections={[{ label: 'Verse 1', lines: ['A[G]mazing [G7]grace, how [C]sweet the [G]sound', { text: 'That [G]saved a [Em]wretch like [D]me', note: 'softly here' }] },
             { repeat: 'Chorus' }]}
  onChordTap={openDiagram} credits={['Words: John Newton', 'CCLI Licence 1234567']} />
```
- Chords: bold, 92% of lyric size, var(--chord). Notes: italic gold on a pale-gold pill. Section labels: small caps, tracked.
- Wrap in `data-theme="dark"` for stage mode colours.
