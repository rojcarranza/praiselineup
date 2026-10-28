Drummer-first tempo panel: big BPM, wide beat cells you can read from the kit, and song-to-song switching that loads each song's tempo, time signature, subdivision and count-in.
```jsx
<TempoPanel title="Come Thou Fount" feel="Brushes verse 1, sticks from chorus" bpm={90} teamBpm={90} time="3/4" subdivision="8ths" countIn={1}
  playing={on} beat={b} onToggle={toggle} onTempo={setBpm} onTap={tap} onPrev={prev} onNext={next} nextLabel="Be Thou My Vision · 84 · 3/4" />
```
- `size="lg"` for stage mode and iPad; `locked` hides −/+/Tap so a bumped screen can't change the tempo mid-service.
- A personal tempo turns the number gold and offers "Back to 72" and (leaders) "Save 76 for team".
- Beat 1 cell has a gold top edge and lights gold; other beats light green.
