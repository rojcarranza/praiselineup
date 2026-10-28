import React from 'react';
const LUCIDE = 'https://unpkg.com/lucide-static@0.460.0/icons/';
// Glyphs Lucide lacks, sourced from Tabler Icons (MIT, same 2px outline style)
const TABLER = { metronome: 'https://unpkg.com/@tabler/icons@3.19.0/icons/outline/metronome.svg' };
const cache = {};
function load(name) {
  if (!cache[name]) {
    cache[name] = fetch(TABLER[name] || LUCIDE + name + '.svg')
      .then(r => (r.ok ? r.text() : ''))
      .then(t => {
        const m = t.match(/<svg[^>]*>([\s\S]*?)<\/svg>/);
        if (!m) return '';
        const vb = (t.match(/viewBox="([^"]+)"/) || [])[1] || '0 0 24 24';
        return { vb, body: m[1].replace(/<path stroke="none"[^>]*\/>/g, '') };
      })
      .catch(() => '');
  }
  return cache[name];
}
export function Icon({ name, size = 20, color = 'currentColor', label, style }) {
  const [svg, setSvg] = React.useState(null);
  React.useEffect(() => { let on = true; load(name).then(v => on && setSvg(v || null)); return () => { on = false; }; }, [name]);
  return (
    <svg role={label ? 'img' : undefined} aria-label={label} aria-hidden={label ? undefined : true} width={size} height={size}
      viewBox={svg ? svg.vb : '0 0 24 24'} fill="none" stroke={color} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"
      style={{ display: 'inline-block', flexShrink: 0, color, ...style }}
      dangerouslySetInnerHTML={svg ? { __html: svg.body } : undefined} />
  );
}
