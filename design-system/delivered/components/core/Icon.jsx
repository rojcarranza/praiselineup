import React from 'react';
import { iconData } from './iconData.js';
// The 77 icons of the Praise Lineup export (assets/icons/), inlined so no network is needed. SF Symbols stand-ins: Lucide + the Tabler metronome.
export function Icon({ name, size = 20, color = 'currentColor', label, style }) {
  const svg = iconData[name];
  return (
    <svg role={label ? 'img' : undefined} aria-label={label} aria-hidden={label ? undefined : true} width={size} height={size}
      viewBox={svg ? svg.vb : '0 0 24 24'} fill="none" stroke={color} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"
      style={{ display: 'inline-block', flexShrink: 0, color, ...style }}
      dangerouslySetInnerHTML={svg ? { __html: svg.body } : undefined} />
  );
}
