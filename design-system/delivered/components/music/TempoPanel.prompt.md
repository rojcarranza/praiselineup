Drummer-first tempo panel: big BPM, wide beat cells you can read from the kit, and song-to-song switching that loads each song's tempo, time signature, subdivision and count-in.
```jsx
<TempoPanel title="Come Thou Fount" feel="Brushes verse 1, sticks from chorus" bpm={90} teamBpm={90} time="3/4" subdivision="8ths" countIn={1}
  playing={on} beat={b} onToggle={toggle} onTempo={setBpm} onTap={tap} onPrev={prev} onNext={next} nextLabel="Be Thou My Vision · 84 · 3/4" />
```
- `size="lg"` for stage mode and iPad; `locked` hides −/+/Tap so a bumped screen can't change the tempo mid-service.
- A personal tempo turns the number gold and offers "Back to 72" and (leaders) "Save 76 for team".
- Beat 1 cell has a gold top edge and lights gold; other beats light green.
- On the song page a drummer's panel has no title: Show chords (`music-2`, lit while the chart shows chords), Sound (`audio-lines`, the click's sound and the band that plays with it) and Display (`type`) sit at its top right as its `accessory`, 34 pt secondary icon buttons on the panel's own card, never in a row above it.
- While a recording plays, the Listen strip sits above the panel. Starting the click pauses the recording and folds the panel to a strip under the Listen strip: the beat cells, the tempo (gold when personal) and Stop. A tap on the strip opens the whole panel upward over the chart, its bottom edge where the strip's was; while it is open the Listen strip is out of sight and out of VoiceOver, so none of it shows above or beside the panel at any text size. 3 s after the count-in or the last touch the panel folds and the Listen strip comes back. With VoiceOver on the panel never folds and stays whole under the Listen strip.
