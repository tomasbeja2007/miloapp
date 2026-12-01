// Inlines Milo + gem SVGs into the prototype and screenshots each row.
// node design-prototype/build.mjs
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import { miloSVG, MOODS } from '../design-assets/milo.mjs';
import { GEMS, gemSVG, pedestalSVG } from '../design-assets/gems.mjs';

const dir = new URL('.', import.meta.url).pathname;
let n = 0;
const milo = {};
for (const m of MOODS) { milo[m] = miloSVG({ mood: m, size: 100, uid: 'p' + n++ }); for (let l = 0; l <= 4; l++) milo[`${m}_${l}`] = miloSVG({ mood: m, leaves: l, size: 100, uid: 'p' + n++ }); }
const gems = {};
for (const g of GEMS) { gems[g.id] = gemSVG(g, { size: 100, uid: 'pg' + n++ }); gems[g.id + '_locked'] = gemSVG(g, { size: 100, locked: true, uid: 'pg' + n++ }); }
const assets = { milo, gems, pedestal: pedestalSVG(100) };
// milo SVGs reused many times on a page need unique ids per instance -> uniquify at runtime
const src = readFileSync(dir + 'src.html', 'utf8')
  .replace('/*ASSETS*/{}', JSON.stringify(assets))
  .replace("const M = (mood, size, leaves) => ASSETS.milo[mood + (leaves !== undefined ? '_' + leaves : '')]", "let __u=0; const uniq = (s) => { const k = 'u' + (__u++); return s.replace(/id=\"([^\"]+)\"/g, 'id=\"$1' + k + '\"').replace(/url\\(#([^)]+)\\)/g, 'url(#$1' + k + ')'); };\nconst M = (mood, size, leaves) => uniq(ASSETS.milo[mood + (leaves !== undefined ? '_' + leaves : '')])")
  .replace("const G = (id, size, locked) => ASSETS.gems[id + (locked ? '_locked' : '')]", "const G = (id, size, locked) => uniq(ASSETS.gems[id + (locked ? '_locked' : '')])");
writeFileSync(dir + 'index.html', src);

mkdirSync(dir + 'screenshots', { recursive: true });
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1800, height: 1000 }, deviceScaleFactor: parseFloat(process.env.SCALE || '1') });
const names = ['1-day', '2-dusk', '3-onboarding-paywall', '4-night'];
for (let i = 0; i < names.length; i++) {
  await page.goto('file://' + dir + 'index.html?row=' + i);
  await page.waitForTimeout(500);
  const w = await page.evaluate(() => document.querySelector('.rowwrap').scrollWidth + 80);
  await page.setViewportSize({ width: Math.max(w, 900), height: 1000 });
  await page.screenshot({ path: `${dir}screenshots/${names[i]}.png`, fullPage: true });
}
await browser.close();
console.log('ok');
