import React from 'react';
import { Icon } from '../core/Icon.jsx';
const SHARP = ['C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];
const FLAT = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B'];
const IDX = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
function shiftNote(n, by, flats) {
  const m = n.match(/^([A-G])([#b♯♭]?)$/); if (!m) return n;
  let i = IDX[m[1]] + (m[2] === '#' || m[2] === '♯' ? 1 : m[2] === 'b' || m[2] === '♭' ? -1 : 0);
  i = ((i + by) % 12 + 12) % 12;
  return (flats ? FLAT : SHARP)[i];
}
function shiftChord(c, by, flats) {
  const m = c.match(/^([A-G][#b]?)([^/]*)(?:\/([A-G][#b]?))?$/); if (!m) return c;
  return shiftNote(m[1], by, flats) + m[2] + (m[3] ? '/' + shiftNote(m[3], by, flats) : '');
}
function parse(line) {
  const segs = []; const re = /\[([^\]]+)\]/g; let last = 0, chord = null, m;
  while ((m = re.exec(line))) { segs.push({ chord, text: line.slice(last, m.index) }); chord = m[1]; last = re.lastIndex; }
  segs.push({ chord, text: line.slice(last) });
  return segs.filter((s, i) => i > 0 || s.text);
}
export function ChordChart({ sections = [], transpose = 0, capo = 0, flats, lyricsOnly, showNotes = true, size = 18, columns = 1, onChordTap, onLineTap, credits, style }) {
  const by = transpose - capo;
  const useFlats = flats != null ? flats : false;
  return (
    <div style={{ columnCount: columns, columnGap: size * 2.2, columnRule: columns > 1 ? '0.5px solid var(--separator)' : undefined, fontSize: size, ...style }}>
      {sections.map((s, si) => (
        <section key={si} style={{ breakInside: 'avoid', marginBottom: '1.1em' }}>
          {s.label && <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: '0.35em' }}>
            <span style={{ font: '700 0.62em/1.2 var(--font-sans)', letterSpacing: '.08em', textTransform: 'uppercase', color: 'var(--section-label)' }}>{s.label}</span>
            {showNotes && s.note && <span style={{ font: 'italic 500 0.72em/1.2 var(--font-sans)', color: 'var(--note)', background: 'var(--note-bg)', padding: '2px 8px', borderRadius: 6 }}>{s.note}</span>}
          </div>}
          {s.repeat ? (
            <div style={{ display: 'flex', alignItems: 'center', gap: 6, font: 'italic 500 0.85em/1.4 var(--font-display)', color: 'var(--text-secondary)' }}><Icon name="repeat-2" size={size * 0.8} />{s.repeat} again</div>
          ) : s.lines.map((ln, li) => {
            const text = typeof ln === 'string' ? ln : ln.text;
            const note = typeof ln === 'string' ? null : ln.note;
            const segs = parse(text);
            const hasChords = !lyricsOnly && segs.some(x => x.chord);
            return (
              <div key={li} onClick={onLineTap ? () => onLineTap(si, li) : undefined} style={{ display: 'flex', alignItems: 'flex-end', flexWrap: 'wrap', columnGap: '0.6em', marginBottom: hasChords ? '0.25em' : '0.1em', cursor: onLineTap ? 'text' : undefined }}>
                <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'flex-end' }}>
                  {segs.map((g, gi) => {
                    const name = g.chord ? shiftChord(g.chord, by, useFlats) : null;
                    return (
                      <span key={gi} style={{ display: 'inline-flex', flexDirection: 'column', whiteSpace: 'pre' }}>
                        {hasChords && <span onClick={name && onChordTap ? (e) => { e.stopPropagation(); onChordTap(name); } : undefined}
                          style={{ font: 'var(--chord-weight) ' + 'calc(1em * var(--chord-scale))/1.25 var(--font-chord)', color: 'var(--chord)', paddingRight: name ? '0.35em' : 0, cursor: name && onChordTap ? 'pointer' : undefined, minHeight: '1.25em' }}>{name || ' '}</span>}
                        <span style={{ font: '400 1em/1.35 var(--font-sans)', color: 'var(--lyric)' }}>{g.text || (hasChords ? ' ' : '')}</span>
                      </span>
                    );
                  })}
                </div>
                {showNotes && note && <span style={{ font: 'italic 500 0.72em/1.35 var(--font-sans)', color: 'var(--note)', background: 'var(--note-bg)', padding: '1px 8px', borderRadius: 6, marginBottom: '0.15em' }}>{note}</span>}
              </div>
            );
          })}
        </section>
      ))}
      {credits && <footer style={{ breakInside: 'avoid', font: 'var(--type-caption)', color: 'var(--text-tertiary)', paddingTop: 8, display: 'flex', flexDirection: 'column', gap: 2 }}>{credits.map((c, i) => <span key={i}>{c}</span>)}</footer>}
    </div>
  );
}
