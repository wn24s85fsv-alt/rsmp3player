'use strict';
/* Starts the real app with a throwaway music folder and clicks through it.
   `smoke.js player` and `smoke.js formatter` don't depend on each other and can run at the same time.
   RSMP3_EXE = path of a built RSMP3.exe tests that instead of the source. RSMP3_SHOTS = folder for screenshots. */
const { _electron } = require('playwright-core');
const fs = require('fs'), os = require('os'), path = require('path'), assert = require('assert');
const tags = require('../tags');

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'rsmp3-app-')), music = path.join(tmp, 'Müsic & more'), shots = process.env.RSMP3_SHOTS;
const src = path.join(__dirname, '../../web/songs'), icon = path.join(__dirname, '../ui/icon.png');
const part = process.argv[2] || 'all', runs = name => part === 'all' || part === name;
const until = async (what, fn, ms = 15000) => { const end = Date.now() + ms; for (;;) { const v = await fn(); if (v) return v; if (Date.now() > end) throw new Error('Timed out: ' + what); await new Promise(r => setTimeout(r, 100)); } };

(async () => {
  for (const [dir, songs] of [['döner nights', ['extra-scharf', 'mit-alles']], ['neon #1 100%', ['neon-drive', 'last-exit', 'slow-rain']]]) {
    fs.mkdirSync(path.join(music, dir), { recursive: true });
    for (const s of songs) fs.copyFileSync(path.join(src, s + '.mp3'), path.join(music, dir, s + '.mp3'));
  }
  fs.copyFileSync(icon, path.join(music, 'döner nights', 'cover.png'));
  const env = { ...process.env, RSMP3_DATA: path.join(tmp, 'data') };
  const exe = process.env.RSMP3_EXE, gpu = ['--enable-unsafe-swiftshader']; // the northern lights need WebGL, test machines have no graphics card
  const launch = () => _electron.launch(exe ? { executablePath: exe, args: gpu, env } : { args: [...gpu, ...(process.platform === 'linux' ? ['--no-sandbox'] : []), path.join(__dirname, '..')], executablePath: require('electron'), env });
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

  if (runs('player')) {
  // another folder joins the others, and can be taken out again
  if (runs('player')) {
    const extra = path.join(tmp, 'extra list'); fs.mkdirSync(extra); fs.copyFileSync(path.join(src, 'mit-alles.mp3'), path.join(extra, 'x.mp3'));
    const names = () => page.evaluate(() => lib.playlists.map(l => l.name).join());
    await choose(extra); await page.getByRole('button', { name: 'Add music folder' }).click();
    await until('three playlists', async () => await names() === 'döner nights,extra list,neon #1 100%');
    await app.evaluate(({ dialog }) => { dialog.showMessageBox = async () => ({ response: 1 }); });
    await page.getByRole('button', { name: /extra list/ }).click();
    await page.getByRole('button', { name: 'Take out of the app' }).click();
    await until('two playlists', async () => await names() === 'döner nights,neon #1 100%');
    assert.ok(fs.existsSync(path.join(extra, 'x.mp3')));
  }

  // a playlist's cover is only the picture in its folder, never a song's cover (iPhone rule)
  assert.deepEqual(await page.evaluate(() => {
    const [doner, neon] = ['döner', 'neon'].map(n => lib.playlists.find(l => l.name.startsWith(n)));
    lib.tracks[neon.tracks[0]].hasCover = true;
    const got = [doner, neon].map(l => !!listCover(l));
    lib.tracks[neon.tracks[0]].hasCover = false;
    return got;
  }), [true, false]);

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
  await page.evaluate(() => player.play());
  await page.getByRole('button', { name: 'Settings' }).click();
  assert.deepEqual(await page.locator('.card h2').allTextContents(), ['Themes', 'Equalizer', 'Crossfade']);
  await page.getByRole('button', { name: 'Bass Boost' }).click();
  await until('EQ', () => page.evaluate(() => Math.abs(player.fx.eq[0].gain.value - 6) < 0.1));
  // Clawd: his eyes follow the mouse, a click makes him talk, dragging him seeks
  await page.getByRole('button', { name: 'Clawd' }).click(); await shot('5-clawd-settings');
  await page.getByRole('button', { name: 'Back' }).click();
  await page.evaluate(() => player.play());
  const eyes = () => page.evaluate(() => parseFloat($('.pet').style.getPropertyValue('--ex')));
  await page.mouse.move(2, 300); await until('eyes left', async () => await eyes() < 0);
  const size = await page.evaluate(() => [innerWidth, innerHeight]);
  await page.mouse.move(size[0] - 2, 300); await until('eyes right', async () => await eyes() > 0);
  await until('hopping', () => page.evaluate(() => +app.style.getPropertyValue('--hop') > 0.2));
  const petAt = async () => { await page.waitForTimeout(400); const b = await page.locator('.pet').boundingBox(); return [b.x + b.width / 2, b.y + b.height / 2]; };
  await page.mouse.click(...await petAt()); await page.locator('.bubble.on').waitFor(); await shot('6-clawd-home');
  await page.mouse.move(...await petAt()); await page.mouse.down(); await page.mouse.move(size[0] / 2, 400, { steps: 5 }); await page.mouse.up();
  await until('dragging seeks', () => page.evaluate(() => Math.abs(player.time / player.duration - 0.5) < 0.1));
  await page.evaluate(() => player.isFav(player.path) || player.fav(player.path)); assert.equal(await page.locator('.pet').getAttribute('data-mood'), 'love');
  const [cx, cy] = await petAt();
  for (let i = 0; i <= 44; i++) await page.mouse.move(cx + 45 * Math.cos(i / 2), cy + 45 * Math.sin(i / 2));
  await until('dizzy', async () => await page.locator('.pet').getAttribute('data-mood') === 'dizzy'); await shot('8-clawd-dizzy');
  await page.getByRole('button', { name: 'Open the player' }).click(); await page.waitForTimeout(500); await shot('7-clawd-player');
  await page.keyboard.press('Escape');
  await page.getByRole('button', { name: 'Settings' }).click();
  // northern lights: they move, and the bass reaches them; they rest while minimized
  await page.getByRole('button', { name: 'Northern Lights' }).click();
  const lights = () => page.evaluate(() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(() => {
    const c = h('canvas', { width: 60, height: 40 }), g = c.getContext('2d'); g.drawImage($('.lights'), 0, 0, 60, 40);
    r([...g.getImageData(0, 0, 60, 40).data].filter((_, i) => i % 4 < 3)); }))));
  const seen = async () => { let a; await until('lights', async () => { a = await lights(); return a.some(v => v > 60); }); return a; };
  const before = await seen(); await page.waitForTimeout(1200); const after = await seen();
  assert.ok(before.filter((v, i) => Math.abs(v - after[i]) > 4).length > 100, 'the lights move');
  await shot('9-aurora-settings');
  await page.getByRole('button', { name: 'Neon Rain' }).click(); await seen(); await shot('14-city');
  await page.getByRole('button', { name: 'Northern Lights' }).click(); await seen();
  await page.getByRole('button', { name: 'Back' }).click(); await shot('10-aurora-home');
  await page.getByRole('button', { name: 'Open the player' }).click(); await page.waitForTimeout(500); await shot('11-aurora-player');
  await page.keyboard.press('Escape');
  await page.getByRole('button', { name: 'Settings' }).click();
  // own video: a broken one is refused, a good one loops without sound
  const broken = path.join(tmp, 'broken.mp4'), clip = path.join(__dirname, 'clip.mp4'), clipOn = () => page.evaluate(() => { const v = $('.clip-bg'); return !v.paused && v.muted && v.videoWidth === 1280 && v.currentTime; });
  fs.writeFileSync(broken, 'not a video');
  await choose(broken); await page.getByRole('button', { name: 'Video', exact: true }).click();
  await page.getByText("This video can't be played here").waitFor(); assert.equal(await page.evaluate(() => prefs.theme), 'aurora');
  await choose(clip); await page.getByRole('button', { name: 'Video', exact: true }).click();
  await page.getByRole('button', { name: 'Choose another video' }).waitFor();
  await until('video plays', async () => await clipOn() > 1.2); await until('video loops', async () => { const t = await clipOn(); return t && t < 0.8; });
  await shot('12-video-settings'); await page.getByRole('button', { name: 'Back' }).click(); await shot('13-video-home');
  const send = v => app.evaluate(({ BrowserWindow }, v) => BrowserWindow.getAllWindows()[0].webContents.send('seen', v), v);
  await send(false); await until('video rests', async () => !await clipOn()); await send(true); await until('video goes on', clipOn);
  await page.getByRole('button', { name: 'Settings' }).click();
  await page.getByRole('button', { name: 'OLED' }).click(); assert.equal(await page.evaluate(() => $('.clip-bg').getAttribute('src')), null);
  await page.getByRole('button', { name: 'Video', exact: true }).click(); await until('kept video', clipOn); // from the copy, without asking again
  await page.getByRole('button', { name: 'Liquid Glass' }).click();
  await page.getByRole('switch', { name: 'Colour from cover' }).click();
  await shot('4-settings');
  await page.getByRole('button', { name: 'Back' }).click();
  }

  if (runs('formatter')) {
  // formatter: its own window, opened from a song that is playing
  await page.getByRole('button', { name: /döner nights/ }).click();
  await page.getByRole('button', { name: 'Play', exact: true }).click();
  await until('sound', () => page.evaluate(() => player.playing && player.time > 0.2));
  const opened = app.waitForEvent('window');
  await page.getByRole('button', { name: 'Edit tags' }).first().click();
  let f = await opened; const main = page; page = f; listen(); page = main;
  const box = (name, p = f) => p.getByRole('textbox', { name, exact: true });
  const fshot = async n => { if (shots) { await f.waitForTimeout(400); await f.screenshot({ path: path.join(shots, n + '.png') }); } };
  const list = path.join(music, 'döner nights');
  await box('Title').waitFor();
  assert.equal(await box('Title').inputValue(), tags.read(path.join(list, 'extra-scharf.mp3')).title || 'extra-scharf');
  await box('Title').fill('Cops and robbers'); await box('Artist').fill('AC/DC'); await box('File name').fill('01 Cops: robbers');
  await choose(icon); await f.getByRole('button', { name: 'Change the cover' }).click();
  await f.locator('.cover img').waitFor();
  await fshot('5-formatter');
  await f.keyboard.press('Control+s');
  await f.getByText('Saved ✓').waitFor();
  const song = path.join(list, '01 Cops- robbers.mp3');
  let t = tags.read(song);
  assert.deepEqual([t.title, t.artist, t.hasCover], ['Cops and robbers', 'AC/DC', true]);
  assert.ok(!fs.existsSync(path.join(list, 'extra-scharf.mp3')));
  await until('player follows the renamed song', () => page.evaluate(p => player.path === p && player.track.title === 'Cops and robbers' && player.playing && !player.deck.el.error, song));

  // new songs from outside: typed text waits, artist & album to all, then into a playlist
  const inbox = path.join(tmp, 'downloads'); fs.mkdirSync(inbox);
  for (const [i, s] of ['3am-window', 'one-more-slice', 'mit-alles'].entries()) fs.copyFileSync(path.join(src, s + '.mp3'), path.join(inbox, `${i + 1}.mp3`));
  const titles = [1, 2, 3].map(i => tags.read(path.join(inbox, i + '.mp3')).title);
  await f.getByRole('button', { name: 'Song list' }).click(); await fshot('6-formatter-list');
  await f.getByRole('button', { name: 'Clear list' }).click();
  await f.getByText('No songs opened').waitFor(); await f.keyboard.press('Escape'); await fshot('7-formatter-empty');
  await choose(inbox); await f.locator('.empty').getByRole('button', { name: 'Open folder' }).click();
  await until('first song', async () => await f.locator('.head span').textContent() === '1.mp3');
  await box('Artist').fill('underscores'); await box('Album').fill('Wallsocket');
  await f.getByRole('button', { name: 'Next song', exact: true }).click();
  await until('second song', async () => await box('File name').inputValue() === '2');
  await f.getByRole('button', { name: 'Previous song', exact: true }).click();
  await until('typed text kept', async () => await box('Artist').inputValue() === 'underscores');
  await f.getByRole('button', { name: 'Artist & album to all songs' }).click(); await fshot('8-formatter-all');
  await f.getByRole('button', { name: 'Save to all' }).click();
  await f.getByText('Artist & album saved to all 3 songs ✓').waitFor();
  for (const i of [1, 2, 3]) { t = tags.read(path.join(inbox, i + '.mp3')); assert.deepEqual([t.artist, t.album, t.title], ['underscores', 'Wallsocket', titles[i - 1] || (i === 1 ? '1' : '')]); }
  await f.getByRole('button', { name: 'Add saved to playlist (3)' }).click();
  await f.getByRole('button', { name: /neon #1/ }).waitFor(); await fshot('9-formatter-playlist');
  await f.getByRole('button', { name: /neon #1/ }).click();
  await f.getByText('3 songs added to neon #1 100% ✓').waitFor();
  assert.deepEqual(fs.readdirSync(inbox), []);
  await until('songs in the library', () => page.evaluate(() => Object.keys(lib.tracks).length === 8));
  // a name that is taken is refused and nothing is lost
  await page.evaluate(p => pc.openFormatter([p]), song);
  await until('song back', async () => await box('File name').inputValue() === '01 Cops- robbers');
  await box('File name').fill('mit-alles'); await f.getByRole('button', { name: 'Save', exact: true }).click();
  await f.getByText('There is already a file called mit-alles.mp3').waitFor();
  assert.ok(fs.existsSync(song));
  await box('File name').fill('01 Cops- robbers');
  // convert to MP3: small real songs in every format, a broken one, and one whose name is taken
  const odd = path.join(tmp, 'odd ones'), samples = path.join(__dirname, 'convert'); fs.cpSync(samples, odd, { recursive: true });
  fs.writeFileSync(path.join(odd, 'broken.m4a'), 'not a song'); fs.copyFileSync(path.join(odd, 'a.m4a'), path.join(odd, 'taken.m4a')); fs.copyFileSync(song, path.join(odd, 'taken.mp3'));
  await f.getByRole('button', { name: 'Song list' }).click(); await f.getByRole('button', { name: 'Clear list' }).click(); await f.keyboard.press('Escape');
  await choose(odd); await f.locator('.empty').getByRole('button', { name: 'Open folder' }).click();
  await until('first song', async () => await box('File name').inputValue() === 'a');
  await box('Album').fill('typed'); await fshot('10-formatter-convert');
  await f.getByRole('button', { name: 'Convert to .mp3 (7)' }).click(); await fshot('11-formatter-convert-ask');
  await f.getByRole('button', { name: 'Convert and keep the old files' }).click();
  await f.getByText('2 songs not converted').waitFor({ timeout: 60000 }); await fshot('12-formatter-convert-done');
  await f.getByText('There is already a file called taken.mp3').waitFor();
  const names = fs.readdirSync(samples);
  assert.deepEqual(fs.readdirSync(odd).sort(), [...names.map(n => n.replace(/\.\w+$/, '.mp3')), 'RSMP3 originals', 'broken.m4a', 'taken.m4a', 'taken.mp3'].sort());
  assert.deepEqual(fs.readdirSync(path.join(odd, 'RSMP3 originals')).sort(), names.sort());
  t = tags.read(path.join(odd, 'a.mp3'));
  assert.deepEqual([t.title, t.artist, t.album, t.track, t.year, t.hasCover, t.bitrate, t.channels, t.sampleRate], ['Größe ♿', 'AC/DC', 'Döner', '3', '2024', true, 256, 2, 44100]);
  assert.deepEqual(tags.cover(path.join(odd, 'a.mp3')).data, tags.cover(path.join(samples, 'a.m4a')).data);
  assert.deepEqual([tags.read(path.join(odd, 'c.mp3')).sampleRate, tags.read(path.join(odd, 'd.mp3')).channels], [48000, 1]);
  // the MP3s sound like the songs: same length, same loudness, no silence at the start
  const sound = p => f.evaluate(async p => { const b = await new OfflineAudioContext(1, 1, 44100).decodeAudioData(await (await fetch(fileURL(p))).arrayBuffer()), d = b.getChannelData(0); return [b.duration, Math.sqrt(d.reduce((n, x) => n + x * x, 0) / d.length), Math.sqrt(d.slice(0, 2000).reduce((n, x) => n + x * x, 0) / 2000)]; }, p);
  for (const n of names) {
    const [was, is] = [await sound(path.join(samples, n)), await sound(path.join(odd, n.replace(/\.\w+$/, '.mp3')))];
    assert.ok(Math.abs(was[0] - is[0]) < 0.001 && was.slice(1).every((v, i) => Math.abs(v - is[i + 1]) < v * 0.1), `${n} ${was} → ${is}`);
  }
  await f.getByRole('button', { name: 'OK' }).click();
  assert.equal(await box('Album').inputValue(), 'typed'); assert.equal(await box('File name').inputValue(), 'a');
  // without keeping, the old file leaves the folder
  if (process.platform !== 'win32') await app.evaluate(({ shell }) => { shell.trashItem = async p => { process.getBuiltinModule('fs').unlinkSync(p); }; });
  fs.unlinkSync(path.join(odd, 'broken.m4a')); fs.unlinkSync(path.join(odd, 'taken.mp3'));
  await f.getByRole('button', { name: 'Convert to .mp3 (2)' }).click(); await f.getByRole('button', { name: 'Convert, old files to recycle bin' }).click();
  await f.getByText('1 song not converted').waitFor();
  await f.getByText("This file isn't there any more").waitFor();
  assert.ok(fs.existsSync(path.join(odd, 'taken.mp3')) && !fs.existsSync(path.join(odd, 'taken.m4a')));
  await f.getByRole('button', { name: 'OK' }).click();
  await box('Album').fill('Döner'); await until('nothing unsaved', () => f.evaluate(() => !files.some(edited)));
  await f.getByRole('button', { name: 'Close' }).click();
  await until('formatter closed', () => app.windows().length === 1);
  await page.getByRole('button', { name: 'Back' }).click();
  }

  // a song added in Explorer shows up by itself; search; the last song comes back after a restart
  fs.copyFileSync(path.join(src, 'onion-tears.mp3'), path.join(music, 'döner nights', 'onion-tears.mp3'));
  await until('new song', () => page.evaluate(() => Object.keys(lib.tracks).some(p => p.includes('onion-tears'))));
  await page.getByRole('textbox', { name: 'Search songs' }).fill('onion');
  assert.equal(await page.locator('.track').count(), 1);
  await page.locator('.track .num').click();
  await until('sound', () => page.evaluate(() => player.time > 0.3));
  await app.close();
  app = await launch(); page = await app.firstWindow(); listen();
  await page.waitForFunction(() => document.readyState === 'complete');
  await until('resume', () => page.evaluate(() => !!player.track && player.path.includes('onion-tears') && !player.playing));
  if (runs('player')) assert.equal(await page.evaluate(() => prefs.theme), 'glass');
  await app.close();
  assert.deepEqual(problems, []);
  fs.rmSync(tmp, { recursive: true, force: true, maxRetries: 5 });
  console.log('smoke test passed: ' + part);
})().catch(e => { console.error(e); process.exit(1); });
