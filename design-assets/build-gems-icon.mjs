// Builds gem SVGs/PNGs, the gem review sheet, app icon (light/dark/tinted 1024) and Milo PNG exports.
// node design-assets/build-gems-icon.mjs
import { writeFileSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import { GEMS, gemSVG, pedestalSVG } from './gems.mjs';
import { miloSVG } from './milo.mjs';

const dir = new URL('.', import.meta.url).pathname;
const root = dir + '../';
for (const d of ['svg/gems', 'svg/icon', 'png/gems', 'png/icon']) mkdirSync(dir + d, { recursive: true });
for (const g of GEMS) writeFileSync(`${dir}svg/gems/gem-${g.id}.svg`, gemSVG(g, { size: 240 }));

// --- App icon (1024) ---------------------------------------------------------
const miloInner = (mood, uid) => miloSVG({ mood, leaves: 3, size: 1024, uid, shadow: true })
  .replace(/^<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '');
const icon = (variant) => {
  const bg = {
    light: `<radialGradient id="bgL" cx="50%" cy="0%" r="110%"><stop offset="0" stop-color="#B7D9BF"/><stop offset=".5" stop-color="#DCEBDD"/><stop offset="1" stop-color="#F6F7F3"/></radialGradient>
            <radialGradient id="mintL" cx="88%" cy="90%" r="50%"><stop offset="0" stop-color="#C6E9DE"/><stop offset="1" stop-color="#C6E9DE" stop-opacity="0"/></radialGradient>
            <radialGradient id="lavL" cx="8%" cy="80%" r="45%"><stop offset="0" stop-color="#E8E1FB"/><stop offset="1" stop-color="#E8E1FB" stop-opacity="0"/></radialGradient>`,
    dark: `<radialGradient id="bgL" cx="50%" cy="0%" r="110%"><stop offset="0" stop-color="#2F4A3A"/><stop offset=".5" stop-color="#14201A"/><stop offset="1" stop-color="#0B0F0D"/></radialGradient>
           <radialGradient id="mintL" cx="88%" cy="95%" r="45%"><stop offset="0" stop-color="#1F3A33"/><stop offset="1" stop-color="#1F3A33" stop-opacity="0"/></radialGradient>
           <radialGradient id="lavL" cx="8%" cy="85%" r="40%"><stop offset="0" stop-color="#262340"/><stop offset="1" stop-color="#262340" stop-opacity="0"/></radialGradient>`,
  }[variant === 'tinted' ? 'dark' : variant];
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="1024" height="1024">
  <defs>${bg}</defs>
  <rect width="100" height="100" fill="${variant === 'tinted' ? '#000' : 'url(#bgL)'}"/>
  ${variant === 'tinted' ? '' : '<rect width="100" height="100" fill="url(#mintL)"/><rect width="100" height="100" fill="url(#lavL)"/>'}
  <g transform="translate(5 7) scale(.9)">${miloInner('happy', 'ic' + variant)}</g>
</svg>`;
};
for (const v of ['light', 'dark', 'tinted']) writeFileSync(`${dir}svg/icon/AppIcon-${v}.svg`, icon(v));

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
async function shot(svg, out, w, h, transparent = true, extraCSS = '') {
  await page.setViewportSize({ width: w, height: h });
  await page.setContent(`<html><body style="margin:0;background:transparent;${extraCSS}">${svg.replace(/width="\d+(\.\d+)?" height="\d+(\.\d+)?"/, `width="${w}" height="${h}"`)}</body></html>`);
  await page.screenshot({ path: out, omitBackground: transparent, clip: { x: 0, y: 0, width: w, height: h } });
}
// Icons (opaque)
await shot(icon('light'), `${dir}png/icon/AppIcon-light.png`, 1024, 1024, false);
await shot(icon('dark'), `${dir}png/icon/AppIcon-dark.png`, 1024, 1024, false);
await shot(icon('tinted'), `${dir}png/icon/AppIcon-tinted.png`, 1024, 1024, false, 'filter:grayscale(1)');
// Gems
for (const g of GEMS) await shot(gemSVG(g, { size: 240 }), `${dir}png/gems/gem-${g.id}.png`, 240, 240);
// Milo exports for shield icon + notification attachment + widget
await shot(miloSVG({ mood: 'sleepy', leaves: 2, size: 360, uid: 'sh', shadow: false }), `${dir}png/milo-shield.png`, 360, 360);
await shot(miloSVG({ mood: 'happy', leaves: 2, size: 360, uid: 'nt' }), `${dir}png/milo-notification.png`, 360, 360);
await shot(miloSVG({ mood: 'cheering', leaves: 3, size: 360, uid: 'ch' }), `${dir}png/milo-cheering.png`, 360, 360);

// Review sheet
const cells = GEMS.map((g) => `<div style="display:flex;flex-direction:column;align-items:center;gap:0;padding:14px;background:rgba(255,255,255,.55);border-radius:26px;border:1px solid #fff">
  ${gemSVG(g, { size: 92 })}<div style="margin-top:-14px">${pedestalSVG(92)}</div>
  <div style="font:600 13px -apple-system,Inter,sans-serif;color:#26302A">${g.name}</div></div>`).join('');
const locked = GEMS.slice(0, 4).map((g) => `<div style="padding:14px;background:rgba(255,255,255,.55);border-radius:26px">${gemSVG(g, { size: 92, locked: true })}</div>`).join('');
await page.setViewportSize({ width: 1400, height: 900 });
await page.setContent(`<html><body style="margin:0;padding:24px;background:radial-gradient(120% 80% at 50% 0,#D3E8D3,#F5F6F2 60%)">
  <div style="display:grid;grid-template-columns:repeat(6,1fr);gap:14px">${cells}</div>
  <div style="display:flex;gap:14px;margin-top:14px">${locked}
  ${['light', 'dark', 'tinted'].map((v) => `<img src="file://${dir}png/icon/AppIcon-${v}.png" style="width:200px;height:200px;border-radius:46px">`).join('')}</div></body></html>`);
await page.waitForTimeout(300);
await page.screenshot({ path: `${dir}png/gems-sheet.png`, fullPage: true });
await browser.close();

// Swift port of gem outlines
const { SHAPES } = await import('./gems.mjs');
const swift = `// GENERATED by design-assets/build-gems-icon.mjs — do not edit by hand.
import SwiftUI

/// Outline points (100×100 unit space) for each gem silhouette.
nonisolated enum GemOutline {
${Object.entries(SHAPES).map(([k, pts]) => `    static let ${k}: [CGPoint] = [${pts.map(([x, y]) => `CGPoint(x: ${x}, y: ${y})`).join(', ')}]`).join('\n')}
}
`;
writeFileSync(root + 'Shared/Design/GemOutlines.swift', swift);
console.log('ok');
