// node shoot.js <outdir> <t1,t2,...|all>
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const [out, which] = process.argv.slice(2);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: 1 });
  page.on('console', m => { if (m.type() === 'error') console.log('console:', m.text()); });
  page.on('pageerror', e => console.log('pageerror:', e.message));
  await page.goto('file://' + path.resolve('promo.html'));
  await page.waitForFunction(() => window.ready === true, null, { timeout: 60000 });
  const fps = 30;
  const times = which === 'all' ? [...Array(30 * fps).keys()].map(i => i / fps) : which.split(',').map(Number);
  for (const [i, t] of times.entries()) {
    await page.evaluate(t => render(t), t);
    const name = which === 'all' ? `f${String(i).padStart(4, '0')}.png` : `t${t}.png`;
    await page.screenshot({ path: path.join(out, name) });
    if (which === 'all' && i % 90 === 0) console.log('frame', i);
  }
  await browser.close();
})();
