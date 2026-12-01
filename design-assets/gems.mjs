// Milo's gem collection — original shapes + palettes. 100×100 unit space.
// Polygons use only straight segments (rounded at render time with stroke-linejoin round),
// so the SwiftUI port (App/Components/GemShapes.swift) is a direct point list.

export const GEMS = [
  { id: 'firstStep',  name: 'First Step',  colors: ['#DDF3E4', '#9ED7B4', '#5FAF8A', '#E8F7C9'], shape: 'pebble' },
  { id: 'steady',     name: 'Steady',      colors: ['#EEE8FF', '#BFAEF7', '#8C74E6', '#F6D8F2'], shape: 'cushion' },
  { id: 'deepDiver',  name: 'Deep Diver',  colors: ['#D4F0F4', '#6FC2CF', '#2E7C93', '#A9C9F6'], shape: 'drop' },
  { id: 'weekWon',    name: 'Week Won',    colors: ['#FFF5CF', '#F6D77A', '#D9A93E', '#FBE6C2'], shape: 'hex' },
  { id: 'earlyBird',  name: 'Early Bird',  colors: ['#FFEADB', '#FBC3A0', '#EE8F74', '#FFE3A8'], shape: 'oval' },
  { id: 'nightOwl',   name: 'Night Owl',   colors: ['#DCDDFB', '#8E92E3', '#4A4FA8', '#C9B2F2'], shape: 'moon' },
  { id: 'tenHours',   name: '10 Hours',    colors: ['#FFE4EA', '#F5AFC0', '#D9728E', '#FBD3C8'], shape: 'trillion' },
  { id: 'fiftyHours', name: '50 Hours',    colors: ['#D9F5E2', '#6FCB95', '#23855A', '#B9EBD8'], shape: 'emerald' },
  { id: 'goalGetter', name: 'Goal Getter', colors: ['#F2FBFF', '#C9E8F8', '#E9D3FA', '#FBE3CF'], shape: 'marquise', opal: true },
  { id: 'ironWill',   name: 'Iron Will',   colors: ['#E7EBEE', '#A9B4BD', '#5D6A75', '#C8D2E0'], shape: 'shard' },
  { id: 'cleanSweep', name: 'Clean Sweep', colors: ['#E0F8FB', '#9BE2EA', '#4BB3C4', '#D6F2E2'], shape: 'round' },
  { id: 'comeback',   name: 'Comeback',    colors: ['#FFE9D6', '#F9B88A', '#E5775A', '#F7D78E'], shape: 'kite' },
];

const poly = (pts) => pts.map(([x, y], i) => `${i ? 'L' : 'M'}${x} ${y}`).join(' ') + ' Z';
const circlePts = (cx, cy, rx, ry, n, rot = 0) => Array.from({ length: n }, (_, i) => {
  const a = rot + (i / n) * Math.PI * 2; return [+(cx + rx * Math.cos(a)).toFixed(2), +(cy + ry * Math.sin(a)).toFixed(2)];
});

// Outline points (clockwise) for each shape
export const SHAPES = {
  pebble:   circlePts(50, 54, 34, 30, 14, 0.2).map(([x, y], i) => [x + (i % 3 === 0 ? 1.5 : 0), y]),
  cushion:  [[28, 22], [72, 22], [84, 34], [84, 72], [72, 84], [28, 84], [16, 72], [16, 34]],
  drop:     [[50, 12], [64, 34], [76, 54], [74, 72], [62, 86], [38, 86], [26, 72], [24, 54], [36, 34]],
  hex:      [[50, 14], [82, 32], [82, 72], [50, 90], [18, 72], [18, 32]],
  oval:     circlePts(50, 52, 28, 36, 12, Math.PI / 12),
  moon:     circlePts(50, 52, 34, 34, 16, 0),
  trillion: [[50, 16], [64, 34], [86, 74], [78, 84], [22, 84], [14, 74], [36, 34]],
  emerald:  [[34, 12], [66, 12], [78, 24], [78, 80], [66, 92], [34, 92], [22, 80], [22, 24]],
  marquise: [[50, 10], [66, 26], [76, 50], [66, 74], [50, 92], [34, 74], [24, 50], [34, 26]],
  shard:    [[46, 10], [66, 22], [80, 48], [72, 82], [44, 90], [24, 70], [22, 38]],
  round:    circlePts(50, 52, 35, 35, 16, Math.PI / 16),
  kite:     [[50, 10], [78, 40], [64, 88], [36, 88], [22, 40]],
};

function facets(pts, cx, cy) {
  // inner table = outline scaled toward center
  const inner = pts.map(([x, y]) => [cx + (x - cx) * 0.52, cy - 4 + (y - cy) * 0.52]);
  const lines = pts.map(([x, y], i) => `M${x} ${y} L${inner[i][0].toFixed(1)} ${inner[i][1].toFixed(1)}`).join(' ');
  return { inner: poly(inner), lines };
}

export function gemSVG(g, { size = 120, locked = false, uid = g.id } = {}) {
  const pts = SHAPES[g.shape];
  const cx = pts.reduce((a, p) => a + p[0], 0) / pts.length, cy = pts.reduce((a, p) => a + p[1], 0) / pts.length;
  const { inner, lines } = facets(pts, cx, cy);
  const [c0, c1, c2, c3] = g.colors;
  if (locked) {
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="${size}" height="${size}">
      <path d="${poly(pts)}" fill="rgba(255,255,255,.55)" stroke="rgba(120,135,125,.35)" stroke-width="1.2" stroke-linejoin="round"/>
      <path d="${lines}" stroke="rgba(120,135,125,.22)" stroke-width=".8"/>
      <path d="${inner}" fill="rgba(255,255,255,.4)" stroke="rgba(120,135,125,.25)" stroke-width=".8" stroke-linejoin="round"/></svg>`;
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="${size}" height="${size}">
  <defs>
    <linearGradient id="g${uid}" x1="15%" y1="5%" x2="85%" y2="95%"><stop offset="0" stop-color="${c0}"/><stop offset=".45" stop-color="${c1}"/><stop offset="1" stop-color="${c2}"/></linearGradient>
    <radialGradient id="i${uid}" cx="72%" cy="70%" r="45%"><stop offset="0" stop-color="${c3}" stop-opacity=".95"/><stop offset="1" stop-color="${c3}" stop-opacity="0"/></radialGradient>
    ${g.opal ? `<radialGradient id="o${uid}" cx="30%" cy="70%" r="40%"><stop offset="0" stop-color="#B9F0DA"/><stop offset="1" stop-color="#B9F0DA" stop-opacity="0"/></radialGradient>` : ''}
    <clipPath id="c${uid}"><path d="${poly(pts)}"/></clipPath>
    <filter id="b${uid}" filterUnits="userSpaceOnUse" x="-10" y="-10" width="120" height="120"><feGaussianBlur stdDeviation="1.6"/></filter>
  </defs>
  <path d="${poly(pts)}" fill="url(#g${uid})" stroke="${c2}" stroke-opacity=".55" stroke-width="1.4" stroke-linejoin="round"/>
  <g clip-path="url(#c${uid})">
    <rect width="100" height="100" fill="url(#i${uid})"/>
    ${g.opal ? `<rect width="100" height="100" fill="url(#o${uid})"/>` : ''}
    <path d="${lines}" stroke="#fff" stroke-opacity=".45" stroke-width=".9"/>
    <path d="${inner}" fill="#fff" fill-opacity=".22" stroke="#fff" stroke-opacity=".6" stroke-width=".9" stroke-linejoin="round"/>
    <ellipse cx="${cx - 12}" cy="${cy - 16}" rx="10" ry="5" transform="rotate(-30 ${cx - 12} ${cy - 16})" fill="#fff" opacity=".85" filter="url(#b${uid})"/>
    <circle cx="${cx - 15}" cy="${cy - 18}" r="1.8" fill="#fff"/>
  </g>
</svg>`;
}

export function pedestalSVG(size = 120) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 40" width="${size}" height="${size * 0.4}">
  <defs><linearGradient id="ped" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity=".95"/><stop offset="1" stop-color="#E3E8E1"/></linearGradient></defs>
  <ellipse cx="50" cy="30" rx="34" ry="8" fill="#3A4A3E" opacity=".08"/>
  <path d="M20 12 L80 12 L76 26 Q50 32 24 26 Z" fill="url(#ped)" stroke="rgba(80,100,85,.14)"/>
  <ellipse cx="50" cy="12" rx="30" ry="6" fill="#fff" stroke="rgba(80,100,85,.12)"/></svg>`;
}
