// Milo — SVG source of truth. Geometry mirrors App/Mascot/MiloShapes.swift (100×100 unit space).
// Usage: import { miloSVG } from './milo.mjs'; miloSVG({ mood: 'idle', leaves: 2, size: 200 })

export const MOODS = ['idle', 'happy', 'cheering', 'proud', 'sleepy', 'meditating', 'curious', 'wave', 'supportive'];

// Pebble body, 100×100 space. Slightly asymmetric, fuller at the bottom.
export const BODY = 'M50 27 C67 27 81 36 84.5 53 C88 71 77 88.5 51 89 C25 89.5 12 74 15.5 55 C18.5 37 33 27 50 27 Z';

const ink = '#26302A';

function eyes(mood, uid) {
  const L = { x: 40.5, y: 59 }, R = { x: 59.5, y: 59 };
  const open = (cx, cy, s = 1) => `
    <ellipse cx="${cx}" cy="${cy}" rx="${3.3 * s}" ry="${4.3 * s}" fill="${ink}"/>
    <circle cx="${cx + 1.1 * s}" cy="${cy - 1.6 * s}" r="${1.25 * s}" fill="#fff"/>
    <circle cx="${cx - 1.2 * s}" cy="${cy + 1.6 * s}" r="${0.55 * s}" fill="#fff" opacity=".7"/>`;
  const arcUp = (cx, cy) => `<path d="M${cx - 3.6} ${cy + 1.2} Q${cx} ${cy - 3.6} ${cx + 3.6} ${cy + 1.2}" stroke="${ink}" stroke-width="2.1" stroke-linecap="round" fill="none"/>`;
  const arcDown = (cx, cy) => `<path d="M${cx - 3.6} ${cy - 0.6} Q${cx} ${cy + 3.2} ${cx + 3.6} ${cy - 0.6}" stroke="${ink}" stroke-width="2" stroke-linecap="round" fill="none"/>`;
  switch (mood) {
    case 'happy': case 'cheering': case 'proud': return arcUp(L.x, L.y) + arcUp(R.x, R.y);
    case 'sleepy': case 'meditating': return arcDown(L.x, L.y + 1) + arcDown(R.x, R.y + 1);
    case 'curious': return open(L.x, L.y, 0.92) + open(R.x, R.y - 0.5, 1.12);
    case 'supportive': return open(L.x, L.y + 0.5, 0.95) + open(R.x, R.y + 0.5, 0.95) +
      `<path d="M${L.x - 3.8} ${L.y - 6.2} Q${L.x - 0.4} ${L.y - 7.4} ${L.x + 3.2} ${L.y - 8.6}" stroke="${ink}" stroke-width="1.5" stroke-linecap="round" fill="none" opacity=".75"/>
       <path d="M${R.x + 3.8} ${R.y - 6.2} Q${R.x + 0.4} ${R.y - 7.4} ${R.x - 3.2} ${R.y - 8.6}" stroke="${ink}" stroke-width="1.5" stroke-linecap="round" fill="none" opacity=".75"/>`;
    default: return open(L.x, L.y) + open(R.x, R.y);
  }
}

function mouth(mood) {
  switch (mood) {
    case 'cheering': return `<path d="M45 66.2 Q50 66.2 55 66.2 Q54.2 72.6 50 72.6 Q45.8 72.6 45 66.2 Z" fill="${ink}"/><path d="M47 70.4 Q50 72.4 53 70.4 Q51.6 71.9 50 71.9 Q48.4 71.9 47 70.4Z" fill="#F08F94"/>`;
    case 'happy': case 'proud': return `<path d="M45.2 66 Q50 71.4 54.8 66" stroke="${ink}" stroke-width="2" stroke-linecap="round" fill="none"/>`;
    case 'sleepy': return `<ellipse cx="50" cy="68" rx="1.9" ry="2.3" fill="${ink}" opacity=".85"/>`;
    case 'curious': return `<ellipse cx="50.5" cy="67.6" rx="1.7" ry="2" fill="${ink}"/>`;
    case 'supportive': return `<path d="M46.4 67.4 Q50 69.6 53.6 67.4" stroke="${ink}" stroke-width="1.8" stroke-linecap="round" fill="none"/>`;
    default: return `<path d="M46.2 66.2 Q50 69.8 53.8 66.2" stroke="${ink}" stroke-width="1.9" stroke-linecap="round" fill="none"/>`;
  }
}

function arms(mood, uid) {
  const f = `url(#arm${uid})`;
  const arm = (cx, cy, rot) => `<ellipse cx="${cx}" cy="${cy}" rx="4.4" ry="6.4" transform="rotate(${rot} ${cx} ${cy})" fill="${f}" stroke="rgba(52,70,58,.20)" stroke-width=".7"/>`;
  switch (mood) {
    case 'cheering': return arm(19, 47, 40) + arm(81, 47, -40);
    case 'wave': return arm(17.5, 70, -18) + arm(83, 47, -36);
    case 'meditating': return arm(23, 77, -64) + arm(77, 77, 64);
    case 'proud': return arm(19, 71, 30) + arm(81, 71, -30);
    default: return arm(17.5, 70, -18) + arm(82.5, 70, 18);
  }
}

function sprout(leaves, mood) {
  const sway = mood === 'cheering' ? -6 : mood === 'sleepy' ? 10 : 0;
  const stem = `<path d="M50 28.5 C50 23 49 19.5 ${50 + sway * 0.25} 15.5" stroke="#5E9B6A" stroke-width="1.7" stroke-linecap="round" fill="none"/>`;
  const leaf = (d, fill) => `<path d="${d}" fill="${fill}" stroke="#4E8A5C" stroke-width=".5"/>`;
  const out = [];
  if (leaves <= 0) return `<ellipse cx="50" cy="26.8" rx="2.6" ry="1.9" fill="#7DB487"/>`;
  out.push(stem);
  if (leaves >= 1) out.push(leaf('M49.6 21.4 C43.4 23.4 37.6 20.4 36.2 14 C42.6 12.8 48.4 15.4 49.6 21.4 Z', 'url(#leafA)'));
  if (leaves >= 2) out.push(leaf('M50.2 17.6 C54 11.6 60.8 9.8 65.4 12.4 C62.4 18.4 55.8 20.2 50.2 17.6 Z', 'url(#leafB)'));
  if (leaves >= 3) out.push(leaf('M49.8 24.2 C54.6 24.6 58 22.2 58.8 18.6 C54.6 18.4 51 20.6 49.8 24.2 Z', 'url(#leafA)'));
  if (leaves >= 4) out.push(`<circle cx="${50 + sway * 0.25}" cy="14" r="2.7" fill="#F6C6D0" stroke="#E79CAD" stroke-width=".6"/><circle cx="${50 + sway * 0.25}" cy="14" r="1.1" fill="#F9E3A6"/>`);
  return `<g transform="rotate(${sway} 50 28)">${out.join('')}</g>`;
}

function extras(mood) {
  switch (mood) {
    case 'sleepy': return `<g fill="#7F9A88" font-family="Instrument Serif, Georgia, serif" font-style="italic"><text x="76" y="30" font-size="9">z</text><text x="83" y="22" font-size="6.5" opacity=".7">z</text></g>`;
    case 'proud': case 'cheering': return `<g fill="#F3D78A"><path d="M84 25 l1.4 3.4 3.4 1.4 -3.4 1.4 -1.4 3.4 -1.4 -3.4 -3.4 -1.4 3.4 -1.4z"/><path d="M15 30 l1 2.4 2.4 1 -2.4 1 -1 2.4 -1 -2.4 -2.4 -1 2.4 -1z" opacity=".8"/></g>`;
    case 'meditating': return `<ellipse cx="50" cy="58" rx="44" ry="40" fill="url(#halo)" opacity=".9"/>`;
    default: return '';
  }
}

export function miloSVG({ mood = 'idle', leaves = 2, size = 200, uid = 'm', shadow = true, bg = null } = {}) {
  const tilt = mood === 'curious' ? -7 : mood === 'supportive' ? 3 : 0;
  const lift = mood === 'meditating' ? -4 : mood === 'cheering' ? -3 : 0;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="${size}" height="${size}">
  <defs>
    <radialGradient id="body${uid}" cx="38%" cy="32%" r="78%">
      <stop offset="0" stop-color="#FFFFFF"/>
      <stop offset=".42" stop-color="#F6F3EE"/>
      <stop offset="1" stop-color="#E2E4DC"/>
    </radialGradient>
    <radialGradient id="mint${uid}" cx="22%" cy="78%" r="45%"><stop offset="0" stop-color="#BFE8D6" stop-opacity=".95"/><stop offset="1" stop-color="#BFE8D6" stop-opacity="0"/></radialGradient>
    <radialGradient id="lav${uid}" cx="86%" cy="50%" r="42%"><stop offset="0" stop-color="#D9CCFA" stop-opacity=".9"/><stop offset="1" stop-color="#D9CCFA" stop-opacity="0"/></radialGradient>
    <radialGradient id="peach${uid}" cx="62%" cy="96%" r="40%"><stop offset="0" stop-color="#FBD6C2" stop-opacity=".9"/><stop offset="1" stop-color="#FBD6C2" stop-opacity="0"/></radialGradient>
    <radialGradient id="sky${uid}" cx="70%" cy="22%" r="30%"><stop offset="0" stop-color="#CFE6FA" stop-opacity=".8"/><stop offset="1" stop-color="#CFE6FA" stop-opacity="0"/></radialGradient>
    <radialGradient id="cheek${uid}" cx="50%" cy="50%" r="50%"><stop offset="0" stop-color="#F6A9AE" stop-opacity=".75"/><stop offset="1" stop-color="#F6A9AE" stop-opacity="0"/></radialGradient>
    <radialGradient id="arm${uid}" cx="40%" cy="30%" r="80%"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#E6E7E0"/></radialGradient>
    <radialGradient id="halo" cx="50%" cy="50%" r="50%"><stop offset=".55" stop-color="#C9EBDD" stop-opacity="0"/><stop offset=".8" stop-color="#C9EBDD" stop-opacity=".55"/><stop offset="1" stop-color="#C9EBDD" stop-opacity="0"/></radialGradient>
    <linearGradient id="leafA" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#B5E0A4"/><stop offset="1" stop-color="#6DAE78"/></linearGradient>
    <linearGradient id="leafB" x1="1" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#C6E9B0"/><stop offset="1" stop-color="#78B783"/></linearGradient>
    <clipPath id="clip${uid}"><path d="${BODY}"/></clipPath>
    <filter id="soft${uid}" filterUnits="userSpaceOnUse" x="-10" y="-10" width="120" height="120"><feGaussianBlur stdDeviation="2.2"/></filter>
  </defs>
  ${bg ? `<rect width="100" height="100" fill="${bg}"/>` : ''}
  ${shadow ? `<ellipse cx="50" cy="93.5" rx="${mood === 'meditating' ? 22 : 27}" ry="3.4" fill="#3A4A3E" opacity="${mood === 'meditating' ? .07 : .11}"/>` : ''}
  ${mood === 'meditating' ? extras(mood) : ''}
  <g transform="translate(0 ${lift}) rotate(${tilt} 50 60)">
    <path d="${BODY}" fill="url(#body${uid})"/>
    <g clip-path="url(#clip${uid})">
      <rect width="100" height="100" fill="url(#mint${uid})"/>
      <rect width="100" height="100" fill="url(#lav${uid})"/>
      <rect width="100" height="100" fill="url(#peach${uid})"/>
      <rect width="100" height="100" fill="url(#sky${uid})"/>
      <path d="M20 47 C34 40 46 49 60 43 C70 39 78 42 86 47" stroke="#fff" stroke-width="3.2" fill="none" opacity=".55" filter="url(#soft${uid})"/>
      <ellipse cx="35" cy="38" rx="11" ry="6.5" transform="rotate(-24 35 38)" fill="#fff" opacity=".9" filter="url(#soft${uid})"/>
      <ellipse cx="31.5" cy="36" rx="3.2" ry="1.9" transform="rotate(-24 31.5 36)" fill="#fff"/>
      <path d="M18 76 C28 90 70 93 84 74 L90 100 L10 100Z" fill="#9FB2A4" opacity=".16" filter="url(#soft${uid})"/>
    </g>
    <path d="${BODY}" fill="none" stroke="rgba(52,70,58,.17)" stroke-width=".8"/>
    ${arms(mood, uid)}
    <ellipse cx="32.5" cy="66.5" rx="6" ry="3.6" fill="url(#cheek${uid})"/>
    <ellipse cx="67.5" cy="66.5" rx="6" ry="3.6" fill="url(#cheek${uid})"/>
    ${eyes(mood, uid)}
    ${mouth(mood)}
    ${sprout(leaves, mood)}
  </g>
  ${mood !== 'meditating' ? extras(mood) : ''}
</svg>`;
}
