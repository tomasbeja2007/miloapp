// Milo — SVG source of truth. Geometry mirrors Shared/Design/MiloView.swift (100×100 unit space).
// Usage: import { miloSVG } from './milo.mjs'; miloSVG({ mood: 'idle', stage: 0, size: 200 })
//
// v2: a round, mochi-soft pearl with dot eyes, rosy cheeks and little side nubs. Pearl-white with a faint opal
// tint (a midpoint between the warm cream concept and the original opal pebble). The streak shows as soft
// gold rays (stages 1–3) and a glow with sparkles (stage 4) instead of the sprout.

export const MOODS = ['idle', 'happy', 'cheering', 'proud', 'sleepy', 'meditating', 'curious', 'wave', 'supportive'];

// Rounded mochi body: a little wider than tall, soft flat-ish base.
export const BODY = 'M50 28 C70.5 28 86 40.5 86 57.5 C86 76 71.5 89 50 89 C28.5 89 14 76 14 57.5 C14 40.5 29.5 28 50 28 Z';

const ink = '#2B2A27';
const outline = 'rgba(96,82,66,.22)';
const gold = '#E9CF8C';
// Face anchors.
const L = { x: 38.5, y: 55.5 }, R = { x: 61.5, y: 55.5 };
const MOUTH_Y = 62;

/// Streak decorations only on calm moods (the others have their own extras).
export const showsStreak = (mood) => !['sleepy', 'cheering', 'wave', 'meditating'].includes(mood);

function eyes(mood) {
  const open = (cx, cy, s = 1) => `
    <ellipse cx="${cx}" cy="${cy}" rx="${3.3 * s}" ry="${4.1 * s}" fill="${ink}"/>
    <circle cx="${cx + 1.1 * s}" cy="${cy - 1.5 * s}" r="${1.2 * s}" fill="#fff"/>
    <circle cx="${cx - 1.1 * s}" cy="${cy + 1.5 * s}" r="${0.5 * s}" fill="#fff" opacity=".7"/>`;
  const arcUp = (cx, cy) => `<path d="M${cx - 3.8} ${cy + 1.2} Q${cx} ${cy - 3.4} ${cx + 3.8} ${cy + 1.2}" stroke="${ink}" stroke-width="2" stroke-linecap="round" fill="none"/>`;
  const arcDown = (cx, cy) => `<path d="M${cx - 3.8} ${cy - 0.6} Q${cx} ${cy + 3.2} ${cx + 3.8} ${cy - 0.6}" stroke="${ink}" stroke-width="1.9" stroke-linecap="round" fill="none"/>`;
  switch (mood) {
    case 'happy': case 'cheering': case 'proud': case 'wave': return arcUp(L.x, L.y) + arcUp(R.x, R.y);
    case 'sleepy': case 'meditating': return arcDown(L.x, L.y + 1) + arcDown(R.x, R.y + 1);
    case 'curious': return open(L.x, L.y, 0.9) + open(R.x, R.y - 0.6, 1.1);
    case 'supportive': return open(L.x, L.y + 0.5, 0.92) + open(R.x, R.y + 0.5, 0.92) +
      `<path d="M${L.x - 3.6} ${L.y - 6.4} Q${L.x - 0.2} ${L.y - 7.6} ${L.x + 3.2} ${L.y - 8.8}" stroke="${ink}" stroke-width="1.4" stroke-linecap="round" fill="none" opacity=".75"/>
       <path d="M${R.x + 3.6} ${R.y - 6.4} Q${R.x + 0.2} ${R.y - 7.6} ${R.x - 3.2} ${R.y - 8.8}" stroke="${ink}" stroke-width="1.4" stroke-linecap="round" fill="none" opacity=".75"/>`;
    default: return open(L.x, L.y) + open(R.x, R.y);
  }
}

function mouth(mood) {
  const y = MOUTH_Y;
  switch (mood) {
    case 'cheering': return `<path d="M45.6 ${y - 0.6} L54.4 ${y - 0.6} Q53.8 ${y + 5.6} 50 ${y + 5.6} Q46.2 ${y + 5.6} 45.6 ${y - 0.6} Z" fill="${ink}"/><ellipse cx="50" cy="${y + 4}" rx="2.4" ry="1.1" fill="#F0959A"/>`;
    case 'happy': case 'proud': case 'wave': return `<path d="M46 ${y - 0.4} Q50 ${y + 4} 54 ${y - 0.4}" stroke="${ink}" stroke-width="1.9" stroke-linecap="round" fill="none"/>`;
    case 'sleepy': return `<path d="M47.6 ${y + 0.6} Q50 ${y + 2} 52.4 ${y + 0.6}" stroke="${ink}" stroke-width="1.6" stroke-linecap="round" fill="none"/>`;
    case 'meditating': return `<path d="M47 ${y} Q50 ${y + 2.2} 53 ${y}" stroke="${ink}" stroke-width="1.7" stroke-linecap="round" fill="none"/>`;
    case 'curious': return `<ellipse cx="50" cy="${y + 1}" rx="1.5" ry="1.8" fill="${ink}"/>`;
    case 'supportive': return `<path d="M46.8 ${y + 1.2} Q50 ${y + 3} 53.2 ${y + 1.2}" stroke="${ink}" stroke-width="1.7" stroke-linecap="round" fill="none"/>`;
    default: return `<path d="M46.6 ${y - 0.2} Q50 ${y + 3.2} 53.4 ${y - 0.2}" stroke="${ink}" stroke-width="1.8" stroke-linecap="round" fill="none"/>`;
  }
}

// Little round side nubs.
export function armPositions(mood) {
  switch (mood) {
    case 'cheering': return [[16, 63, -12], [83.5, 46, -28]];
    case 'wave': return [[16, 63, -10], [84.5, 47, -30]];
    case 'meditating': return [[21.5, 79, -50], [78.5, 79, 50]];
    default: return [[16, 63, -10], [84, 63, 10]];
  }
}

function arms(mood, uid) {
  return armPositions(mood).map(([cx, cy, rot]) =>
    `<ellipse cx="${cx}" cy="${cy}" rx="5.8" ry="6.8" transform="rotate(${rot} ${cx} ${cy})" fill="url(#arm${uid})" stroke="${outline}" stroke-width=".7"/>`).join('');
}

const star = (cx, cy, r) => `<path d="M${cx} ${cy - r} L${cx + r * 0.28} ${cy - r * 0.28} L${cx + r} ${cy} L${cx + r * 0.28} ${cy + r * 0.28} L${cx} ${cy + r} L${cx - r * 0.28} ${cy + r * 0.28} L${cx - r} ${cy} L${cx - r * 0.28} ${cy - r * 0.28} Z"/>`;

// [x, y, angle°] of each ray's inner end; rays point outward.
export const RAYS_RIGHT = [[74, 22, -70], [80.5, 25.5, -45], [85, 31, -20]];
export const RAYS_LEFT = [[26, 22, -110], [19.5, 25.5, -135], [15, 31, -160]];

function streak(stage, mood) {
  if (stage <= 0 || !showsStreak(mood)) return '';
  const ray = ([x, y, a]) => {
    const r = (a * Math.PI) / 180, len = 4.6;
    return `<line x1="${x}" y1="${y}" x2="${(x + Math.cos(r) * len).toFixed(2)}" y2="${(y + Math.sin(r) * len).toFixed(2)}" stroke="${gold}" stroke-width="1.7" stroke-linecap="round"/>`;
  };
  if (stage >= 4) return `<g fill="${gold}">${star(84, 22, 4)}${star(16, 27, 2.8)}</g>`;
  const right = RAYS_RIGHT.slice(0, stage === 1 ? 2 : 3);
  const left = stage >= 3 ? RAYS_LEFT.slice(0, 2) : [];
  return [...right, ...left].map(ray).join('');
}

function extras(mood) {
  switch (mood) {
    case 'sleepy': return `<g fill="${ink}" font-family="-apple-system, Inter, sans-serif" font-weight="700"><text x="76" y="27" font-size="7">z</text><text x="82" y="20" font-size="5" opacity=".8">z</text></g>`;
    case 'cheering': return `<g fill="${gold}">${star(86, 22, 4)}${star(13, 29, 2.6)}</g>`;
    case 'wave': return `<g stroke="${ink}" stroke-width="1.2" stroke-linecap="round" fill="none" opacity=".8"><path d="M91 38.5 Q93.4 41.5 91.6 44.6"/><path d="M93.8 36 Q97.2 40.8 94.4 45.6"/></g>`;
    default: return '';
  }
}

export function miloSVG({ mood = 'idle', stage, leaves, size = 200, uid = 'm', shadow = true, bg = null } = {}) {
  const level = stage ?? leaves ?? 0;
  const tilt = mood === 'curious' ? -4 : mood === 'supportive' ? 3 : 0;
  const lift = mood === 'meditating' ? -3 : mood === 'cheering' ? -2 : 0;
  const glow = mood === 'meditating' || (level >= 4 && showsStreak(mood));
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="${size}" height="${size}">
  <defs>
    <radialGradient id="body${uid}" cx="40%" cy="33%" r="75%">
      <stop offset="0" stop-color="#FFFFFF"/>
      <stop offset=".45" stop-color="#FBF6EF"/>
      <stop offset="1" stop-color="#ECE2D5"/>
    </radialGradient>
    <radialGradient id="mint${uid}" cx="20%" cy="80%" r="45%"><stop offset="0" stop-color="#CBEBDD" stop-opacity=".28"/><stop offset="1" stop-color="#CBEBDD" stop-opacity="0"/></radialGradient>
    <radialGradient id="lav${uid}" cx="88%" cy="52%" r="40%"><stop offset="0" stop-color="#E0D6FA" stop-opacity=".3"/><stop offset="1" stop-color="#E0D6FA" stop-opacity="0"/></radialGradient>
    <radialGradient id="warm${uid}" cx="55%" cy="100%" r="55%"><stop offset="0" stop-color="#F0DAC3" stop-opacity=".8"/><stop offset="1" stop-color="#F1DCC6" stop-opacity="0"/></radialGradient>
    <radialGradient id="cheek${uid}" cx="50%" cy="50%" r="50%"><stop offset="0" stop-color="#F5A3AA" stop-opacity=".7"/><stop offset="1" stop-color="#F5A3AA" stop-opacity="0"/></radialGradient>
    <radialGradient id="arm${uid}" cx="40%" cy="30%" r="80%"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#EDE6DC"/></radialGradient>
    <radialGradient id="glow${uid}" cx="50%" cy="50%" r="50%"><stop offset=".6" stop-color="${mood === 'meditating' ? '#F2E9DC' : '#F3E2B0'}" stop-opacity="0"/><stop offset=".78" stop-color="${mood === 'meditating' ? '#F2E9DC' : '#F3E2B0'}" stop-opacity=".75"/><stop offset="1" stop-color="${mood === 'meditating' ? '#F2E9DC' : '#F3E2B0'}" stop-opacity="0"/></radialGradient>
    <clipPath id="clip${uid}"><path d="${BODY}"/></clipPath>
    <filter id="soft${uid}" filterUnits="userSpaceOnUse" x="-10" y="-10" width="120" height="120"><feGaussianBlur stdDeviation="2.2"/></filter>
  </defs>
  ${bg ? `<rect width="100" height="100" fill="${bg}"/>` : ''}
  ${shadow ? `<ellipse cx="50" cy="93.5" rx="${mood === 'meditating' ? 22 : 28}" ry="3.2" fill="#4A4036" opacity="${mood === 'meditating' ? .06 : .10}"/>` : ''}
  ${glow ? `<ellipse cx="50" cy="${58 + lift}" rx="46" ry="42" fill="url(#glow${uid})"/>` : ''}
  <g transform="translate(0 ${lift}) rotate(${tilt} 50 60)">
    <path d="${BODY}" fill="url(#body${uid})"/>
    <g clip-path="url(#clip${uid})">
      <rect width="100" height="100" fill="url(#mint${uid})"/>
      <rect width="100" height="100" fill="url(#lav${uid})"/>
      <rect width="100" height="100" fill="url(#warm${uid})"/>
      <ellipse cx="36" cy="38" rx="11" ry="6" transform="rotate(-22 36 38)" fill="#fff" opacity=".9" filter="url(#soft${uid})"/>
      <path d="M16 74 C28 90 72 92 86 72 L92 100 L8 100Z" fill="#B9A894" opacity=".16" filter="url(#soft${uid})"/>
    </g>
    ${level >= 4 && showsStreak(mood) ? `<path d="${BODY}" fill="none" stroke="${gold}" stroke-width="1.2" opacity=".8"/>` : `<path d="${BODY}" fill="none" stroke="${outline}" stroke-width=".8"/>`}
    ${arms(mood, uid)}
    <ellipse cx="${L.x - 9}" cy="62.5" rx="6.2" ry="3.6" fill="url(#cheek${uid})"/>
    <ellipse cx="${R.x + 9}" cy="62.5" rx="6.2" ry="3.6" fill="url(#cheek${uid})"/>
    ${eyes(mood)}
    ${mouth(mood)}
  </g>
  ${streak(level, mood)}
  ${extras(mood)}
</svg>`;
}
