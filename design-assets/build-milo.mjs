// Writes Milo SVGs for every mood + a review sheet, then renders PNGs.
// node design-assets/build-milo.mjs
import { writeFileSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import { miloSVG, MOODS } from './milo.mjs';

const dir = new URL('.', import.meta.url).pathname;
mkdirSync(dir + 'svg/milo', { recursive: true });
mkdirSync(dir + 'png', { recursive: true });

for (const mood of MOODS) writeFileSync(`${dir}svg/milo/milo-${mood}.svg`, miloSVG({ mood, leaves: 2, size: 200, uid: mood }));
for (let l = 0; l <= 4; l++) writeFileSync(`${dir}svg/milo/milo-sprout-${l}.svg`, miloSVG({ mood: 'happy', leaves: l, size: 200, uid: 's' + l }));

const cell = (svg, label, bg, fg) => `<div style="background:${bg};border-radius:28px;padding:14px;display:flex;flex-direction:column;align-items:center;gap:6px">${svg}<span style="font:600 12px -apple-system,Inter,sans-serif;color:${fg}">${label}</span></div>`;
const row = (bg, fg) => MOODS.map((m) => cell(miloSVG({ mood: m, leaves: 2, size: 150, uid: m + bg.slice(1, 4) }), m, bg, fg)).join('');
const small = (bg) => MOODS.map((m) => `<div style="background:${bg};padding:6px;border-radius:12px">${miloSVG({ mood: m, size: 48, uid: 'x' + m + bg.slice(1, 4) })}</div>`).join('');
const sprouts = [0, 1, 2, 3, 4].map((l) => cell(miloSVG({ mood: 'happy', leaves: l, size: 120, uid: 'sp' + l }), `streak stage ${l}`, '#F5F6F2', '#26302A')).join('');
const html = `<html><body style="margin:0;padding:24px;background:#E9ECE6;font-family:sans-serif">
<div style="display:grid;grid-template-columns:repeat(9,1fr);gap:10px">${row('#F5F6F2', '#26302A')}</div>
<div style="display:grid;grid-template-columns:repeat(9,1fr);gap:10px;margin-top:10px">${row('#14211A', '#fff')}</div>
<div style="display:flex;gap:10px;margin-top:14px">${small('#F5F6F2')}</div>
<div style="display:flex;gap:10px;margin-top:8px">${small('#0E1311')}</div>
<div style="display:grid;grid-template-columns:repeat(5,1fr);gap:10px;margin-top:14px;width:900px">${sprouts}</div>
</body></html>`;
writeFileSync(dir + 'svg/milo/sheet.html', html);

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1700, height: 900 } });
await page.setContent(html);
await page.screenshot({ path: dir + 'png/milo-sheet.png', fullPage: true });
await browser.close();
console.log('ok');
