// Render SVG/HTML to PNG with headless Chromium (Playwright).
// node scripts/render.mjs svg <in.svg> <out.png> <width> [height]
// node scripts/render.mjs html <in.html> <out.png> <width> <height> [scale]
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const [mode, input, output, w, h, scale] = process.argv.slice(2);
const width = parseInt(w, 10), height = parseInt(h || w, 10);
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: parseFloat(scale || '1') });
if (mode === 'svg') {
  const svg = readFileSync(input, 'utf8');
  await page.setContent(`<html><body style="margin:0;background:transparent">${svg.replace(/width="\d+" height="\d+"/, `width="${width}" height="${height}"`)}</body></html>`);
  await page.screenshot({ path: output, omitBackground: true, clip: { x: 0, y: 0, width, height } });
} else {
  await page.goto('file://' + resolve(input));
  await page.waitForTimeout(400);
  await page.screenshot({ path: output, fullPage: true });
}
await browser.close();
