(() => {
// Shared click + tap-tempo helpers for the UI kit (mock timing via setInterval).
function useClick(bpm, time, playing) {
  const [beat, setBeat] = React.useState(-1);
  React.useEffect(() => {
    if (!playing) { setBeat(-1); return; }
    const n = parseInt(time, 10) || 4; let b = -1;
    const id = setInterval(() => { b = (b + 1) % n; setBeat(b); }, 60000 / bpm);
    return () => clearInterval(id);
  }, [bpm, time, playing]);
  return beat;
}
function useTap(setBpm) {
  const taps = React.useRef([]);
  return () => {
    const now = Date.now();
    taps.current = taps.current.filter(t => now - t < 2500).concat(now).slice(-5);
    if (taps.current.length > 1) {
      const d = (taps.current[taps.current.length - 1] - taps.current[0]) / (taps.current.length - 1);
      setBpm(Math.max(30, Math.min(250, Math.round(60000 / d))));
    }
  };
}
const part = () => (window.PL && window.PL.part) || 'Chords';
Object.assign(window, { useClick, useTap, plPart: part });
})();
