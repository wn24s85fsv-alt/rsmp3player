'use strict';
/* Starts the real app with a throwaway music folder and clicks through it.
   RSMP3_EXE = path of a built RSMP3.exe tests that instead of the source. RSMP3_SHOTS = folder for screenshots. */
const { _electron } = require('playwright-core');
const fs = require('fs'), os = require('os'), path = require('path'), assert = require('assert');
const tags = require('../tags');

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'rsmp3-app-')), music = path.join(tmp, 'Müsic & more'), shots = process.env.RSMP3_SHOTS;
const src = path.join(__dirname, '../../web/songs'), icon = path.join(__dirname, '../ui/icon.png');
const until = async (what, fn, ms = 15000) => { const end = Date.now() + ms; for (;;) { const v = await fn(); if (v) return v; if (Date.now() > end) throw new Error('Timed out: ' + what); await new Promise(r => setTimeout(r, 100)); } };

(async () => {
  for (const [dir, songs] of [['döner nights', ['extra-scharf', 'mit-alles']], ['neon #1 100%', ['neon-drive', 'last-exit', 'slow-rain']]]) {
    fs.mkdirSync(path.join(music, dir), { recursive: true });
    for (const s of songs) fs.copyFileSync(path.join(src, s + '.mp3'), path.join(music, dir, s + '.mp3'));
  }
  fs.copyFileSync(icon, path.join(music, 'döner nights', 'cover.png'));
  const env = { ...process.env, RSMP3_DATA: path.join(tmp, 'data') };
  const exe = process.env.RSMP3_EXE;
  const launch = () => _electron.launch(exe ? { executablePath: exe, env } : { args: [...(process.platform === 'linux' ? ['--no-sandbox'] : []), path.join(__dirname, '..')], executablePath: require('electron'), env });
  let app = await launch(), page = await app.firstWindow();
  const problems = [];
  const listen = () => { page.on('pageerror', e => problems.push(e.message)); page.on('console', m => m.type() === 'error' && problems.push(m.text())); };
  listen();
  const choose = p => app.evaluate(({ dialog }, p) => { dialog.showOpenDialog = async () => ({ canceled: false, filePaths: [p] }); }, p);
  const shot = async n => { if (shots) { await page.waitForTimeout(500); await page.screenshot({ path: path.join(shots, n + '.png') }); } };

  // library
  await page.getByText('pick your music folder.').waitFor(); await shot('0-first-start');
  await choose(music); await page.getByRole('button', { name: 'Choose folder' }).click();
  await page.getByRole('button', { name: /döner nights/ }).waitFor();
  await shot('1-home');

  // playing
  await page.getByRole('button', { name: /neon #1/ }).click();
  await page.getByRole('button', { name: 'Play', exact: true }).click();
  await until('sound', () => page.evaluate(() => player.playing && player.time > 0.4));
  await shot('2-playlist');
  await page.keyboard.press('Space'); assert.equal(await page.evaluate(() => player.deck.el.paused), true);
  await page.keyboard.press('Space');

  // gapless change, then a crossfade with both decks running
  const first = await page.evaluate(() => player.path);
  await page.evaluate(() => player.seek(player.duration - 2));
  await until('next song', () => page.evaluate(p => player.path !== p && player.time > 0.2, first));
  const second = await page.evaluate(() => { prefs.fade = 3; player.seek(player.duration - 4); return player.path; });
  await until('crossfade', () => page.evaluate(p => player.path !== p && player.decks.every(d => !d.el.paused), second));
  await page.waitForTimeout(1500);
  const mid = await page.evaluate(() => [player.deck.gain.gain.value, player.other.gain.gain.value]);
  assert.ok(mid.every(g => g > 0.3 && g < 0.98), 'both songs fading: ' + mid);
  await until('fade done', () => page.evaluate(() => !player.other.url && player.deck.gain.gain.value === 1));
  // end of the list with repeat off stops
  await page.evaluate(() => { prefs.fade = 0; prefs.repeat = 'off'; player.settle(); player.seek(player.duration - 1); });
  await until('stop at the end', () => page.evaluate(() => !player.playing));
  await page.evaluate(() => { prefs.repeat = 'all'; player.play(); });
  await page.getByRole('button', { name: 'Open the player' }).click(); await page.waitForTimeout(500); await shot('3-player');
  await page.keyboard.press('Escape');

  // settings
  await page.getByRole('button', { name: 'Settings' }).click();
  assert.deepEqual(await page.locator('.card h2').allTextContents(), ['Themes', 'Equalizer', 'Crossfade']);
  await page.getByRole('button', { name: 'Bass Boost' }).click();
  await until('EQ', () => page.evaluate(() => Math.abs(player.fx.eq[0].gain.value - 6) < 0.1));
  await page.getByRole('button', { name: 'Liquid Glass' }).click();
  await page.getByRole('switch', { name: 'Colour from cover' }).click();
  await shot('4-settings');

  // formatter
  await page.getByRole('button', { name: 'Back' }).click();
  await page.getByRole('button', { name: /döner nights/ }).click();
  await page.getByRole('button', { name: 'Play', exact: true }).click();
  await page.getByRole('button', { name: 'Edit tags' }).first().click();
  const song = path.join(music, 'döner nights', 'extra-scharf.mp3');
  await page.getByRole('textbox', { name: 'Title' }).fill('Cops and robbers');
  await page.getByRole('textbox', { name: 'Artist', exact: true }).fill('AC/DC');
  await page.getByRole('textbox', { name: 'Track number' }).fill('1x');
  await choose(icon); await page.getByRole('button', { name: 'Change the cover' }).click();
  await page.locator('.t-cover img').waitFor();
  await page.getByRole('button', { name: 'Next song' }).click();
  await page.locator('.t-name span', { hasText: 'mit-alles.mp3' }).waitFor();
  await page.getByRole('button', { name: 'Previous song' }).click();
  await page.locator('.t-name span', { hasText: 'extra-scharf.mp3' }).waitFor();
  assert.equal(await page.getByRole('textbox', { name: 'Title' }).inputValue(), 'Cops and robbers');
  await page.keyboard.press('Control+s');
  await page.getByText('Saved', { exact: true }).waitFor();
  let t = tags.read(song);
  assert.deepEqual([t.title, t.artist, t.track, t.hasCover], ['Cops and robbers', 'AC/DC', '1', true]);
  assert.equal(await page.evaluate(() => player.playing && !player.deck.el.error), true, 'still playing after saving');
  await until('new title in the player', () => page.evaluate(() => player.track.title === 'Cops and robbers'));
  await shot('5-formatter');
  // several songs at once
  await page.locator('.t-file').nth(1).click({ modifiers: ['Shift'] });
  await page.getByRole('textbox', { name: 'Album', exact: true }).fill('Wallsocket');
  await page.getByRole('button', { name: 'Save 2 songs' }).click();
  await page.getByText('Saved 2 songs').waitFor();
  t = tags.read(path.join(music, 'döner nights', 'mit-alles.mp3'));
  assert.equal(t.album, 'Wallsocket'); assert.notEqual(t.title, 'Cops and robbers');
  await shot('6-formatter-many');

  // a song added in Explorer shows up by itself; search; the last song comes back after a restart
  fs.copyFileSync(path.join(src, 'onion-tears.mp3'), path.join(music, 'döner nights', 'onion-tears.mp3'));
  await until('new song', () => page.evaluate(() => Object.keys(lib.tracks).length === 6));
  await page.getByRole('textbox', { name: 'Search songs' }).fill('cops');
  assert.equal(await page.locator('.track').count(), 1);
  await app.close();
  app = await launch(); page = await app.firstWindow(); listen();
  await until('resume', () => page.evaluate(() => player.track?.title === 'Cops and robbers' && !player.playing && prefs.theme === 'glass'));
  await app.close();
  assert.deepEqual(problems, []);
  fs.rmSync(tmp, { recursive: true, force: true, maxRetries: 5 });
  console.log('smoke test passed');
})().catch(e => { console.error(e); process.exit(1); });
