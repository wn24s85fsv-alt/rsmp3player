'use strict';
/* Windows only, needs the app installed: serves dist/ as a newer version and presses "Update & restart".
   The installer replaces the whole program folder, so a marker file in there must be gone afterwards. */
const { _electron } = require('playwright-core');
const { execSync } = require('child_process');
const fs = require('fs'), http = require('http'), os = require('os'), path = require('path'), assert = require('assert');
const dir = path.join(process.env.LOCALAPPDATA, 'Programs', 'rsmp3'), exe = path.join(dir, 'RSMP3.exe'), marker = path.join(dir, 'marker.txt');
const dist = path.join(__dirname, '../dist'), dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'rsmp3-upd-'));
const until = async (what, fn, ms) => { const end = Date.now() + ms; while (!await fn()) { if (Date.now() > end) throw new Error('Timed out: ' + what); await new Promise(r => setTimeout(r, 300)); } };
const running = () => execSync('tasklist /FI "IMAGENAME eq RSMP3.exe"').toString().includes('RSMP3.exe');

const server = http.createServer((q, r) => {
  const name = path.basename(new URL(q.url, 'http://x').pathname);
  if (name === 'latest.yml') return r.end(fs.readFileSync(path.join(dist, name), 'utf8').replace(/^version: .*/m, 'version: 99.0.0'));
  if (name !== 'RSMP3-Setup.exe') { r.statusCode = 404; return r.end(); }
  r.setHeader('content-length', fs.statSync(path.join(dist, name)).size);
  fs.createReadStream(path.join(dist, name)).pipe(r);
});
server.listen(0, '127.0.0.1', async () => {
  try {
    fs.writeFileSync(marker, 'old');
    const env = { ...process.env, RSMP3_DATA: dataDir, RSMP3_FEED: `http://127.0.0.1:${server.address().port}` };
    const app = await _electron.launch({ executablePath: exe, env }), page = await app.firstWindow();
    const button = page.getByRole('button', { name: 'Update & restart' });
    await button.waitFor({ timeout: 60000 });
    console.log('update offered');
    const closed = app.waitForEvent('close', { timeout: 30000 });
    await button.click(); await closed;
    await until('new version installed', () => !fs.existsSync(marker) && fs.existsSync(exe), 60000);
    await until('app opens again', running, 30000);
    console.log('update test passed');
    execSync('taskkill /F /IM RSMP3.exe');
    process.exit(0);
  } catch (e) {
    console.error(e);
    try { console.error(fs.readFileSync(path.join(dataDir, 'update.log'), 'utf8')); } catch { /* no log */ }
    process.exit(1);
  }
});
