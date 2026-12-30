'use strict';
const { app, BrowserWindow, dialog, ipcMain, net, protocol, session, shell } = require('electron');
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const tags = require('./tags');
const Library = require('./library');

// Tests use their own folder, so they never touch the real settings.
if (process.env.RSMP3_DATA) app.setPath('userData', process.env.RSMP3_DATA);
app.setAppUserModelId('com.rsmp3.windows');
protocol.registerSchemesAsPrivileged([{ scheme: 'rsmp3', privileges: { standard: true, secure: true, supportFetchAPI: true } }]);

const UI = path.join(__dirname, 'ui');
/** The MP3 encoder's files, as the formatter page loads them. */
const LAME = { '/lame.js': 'dist/umd/WasmMediaEncoder.min.js', '/lame.wasm': 'wasm/mp3.wasm' };
const data = name => path.join(app.getPath('userData'), name);
let win, tagWin, library, config = {}, watchers = [], scanTimer, scanning = null, unsaved = 0, waiting = [], current = { playlists: [], tracks: {} };

const saveConfig = () => fs.writeFileSync(data('config.json'), JSON.stringify(config));

/* ---------- pages, songs and covers: rsmp3://app/… ---------- */
const notFound = () => new Response('', { status: 404 });
async function serve(req) {
  const url = new URL(req.url), file = url.searchParams.get('p');
  try {
    if (url.pathname === '/file') {
      if (!file || !(tags.isAudio(file) || tags.isImage(file) || tags.isVideo(file))) return notFound();
      return await net.fetch(pathToFileURL(file).toString());
    }
    if (url.pathname === '/cover') {
      if (!file || !tags.isAudio(file)) return notFound();
      const c = tags.cover(file);
      return c ? new Response(c.data, { headers: { 'content-type': c.type, 'cache-control': 'max-age=3600' } }) : notFound();
    }
    if (url.pathname === '/background') return await net.fetch(pathToFileURL(data('background')).toString());
    if (url.pathname === '/video') return await net.fetch(pathToFileURL(data('video')).toString());
    if (LAME[url.pathname]) return await net.fetch(pathToFileURL(path.join(__dirname, 'node_modules/wasm-media-encoders', LAME[url.pathname])).toString());
    const page = path.join(UI, path.normalize(decodeURIComponent(url.pathname)));
    return page.startsWith(UI + path.sep) ? await net.fetch(pathToFileURL(page).toString()) : notFound();
  } catch { return notFound(); }
}

/* ---------- library ---------- */
async function scan() {
  if (!config.roots.length) return { root: null, playlists: [], tracks: {} };
  if (scanning) await scanning;
  scanning = library.scan(config.roots);
  try { return current = await scanning; } finally { scanning = null; }
}
async function push() { const lib = await scan(); if (win && !win.isDestroyed()) win.webContents.send('library', lib); }
function watch() {
  for (const w of watchers) w.close();
  watchers = [];
  for (const root of config.roots) try {
    const w = fs.watch(root, { recursive: true }, (_, name) => {
      if (name && path.basename(String(name)).startsWith('.rsmp3-')) return;
      clearTimeout(scanTimer); scanTimer = setTimeout(push, 1500);
    });
    w.on('error', () => { /* folder went away, e.g. a USB stick */ });
    watchers.push(w);
  } catch { /* no live updates for this folder */ }
}
/** Is `p` the folder `root` or somewhere inside it? */
const within = (p, root) => { const r = path.relative(root, p); return !r || (r !== '..' && !r.startsWith('..' + path.sep) && !path.isAbsolute(r)); };

/** Files and folders → the songs in them. */
async function expand(paths) {
  const out = [];
  const visit = async (p, depth) => {
    let st; try { st = await fs.promises.stat(p); } catch { return; }
    if (st.isFile()) { if (tags.isAudio(p)) out.push(p); return; }
    if (depth > 5) return;
    const names = (await fs.promises.readdir(p).catch(() => [])).filter(n => !n.startsWith('.'));
    names.sort(new Intl.Collator(undefined, { numeric: true }).compare);
    for (const n of names) if (n !== tags.ORIGINALS) await visit(path.join(p, n), depth + 1);
  };
  for (const p of paths) await visit(p, 0);
  return [...new Set(out)];
}
const pick = async options => { const r = await dialog.showOpenDialog(BrowserWindow.getFocusedWindow() || win, options); return r.canceled ? null : r.filePaths; };
const songFilter = [{ name: 'Songs', extensions: tags.AUDIO.map(e => e.slice(1)) }];
const imageFilter = [{ name: 'Pictures', extensions: tags.IMAGE.map(e => e.slice(1)) }];
const videoFilter = [{ name: 'Videos', extensions: tags.VIDEO.map(e => e.slice(1)) }];

ipcMain.handle('library', scan);
ipcMain.handle('rescan', push);
ipcMain.handle('chooseFolder', async () => {
  const last = config.roots.at(-1);
  const r = await pick({ title: 'Add music folders', defaultPath: last ? path.dirname(last) : app.getPath('music'), properties: ['openDirectory', 'multiSelections'] });
  if (!r) return null;
  // new folders join the old ones; a folder inside another one is already covered by it
  const all = [...new Set([...config.roots, ...r])];
  config.roots = all.filter(p => !all.some(q => q !== p && within(p, q)));
  saveConfig(); watch();
  return scan();
});
/** Takes a playlist out of the app, with everything else from the folder it was added with. Files stay. */
ipcMain.handle('removeFolder', async (_, id) => {
  const root = config.roots.find(q => within(id, q));
  if (!root) return null;
  const others = current.playlists.filter(p => p.id !== id && within(p.id, root)).length;
  const { response } = await dialog.showMessageBox(win, { type: 'question', message: `Take "${path.basename(root) || root}" out of RSMP3?`, detail: (others ? `You added this folder with ${others + 1} playlists in it, and all of them disappear from the app. ` : '') + 'Your files stay on the PC.', buttons: ['Cancel', 'Take out'], defaultId: 0, cancelId: 0 });
  if (response !== 1) return null;
  config.roots = config.roots.filter(q => q !== root); saveConfig(); watch();
  return scan();
});
ipcMain.handle('pickSongs', async () => pick({ title: 'Open songs', defaultPath: config.roots[0], filters: songFilter, properties: ['openFile', 'multiSelections'] }));
ipcMain.handle('pickSongFolder', async () => { const r = await pick({ title: 'Open a folder', defaultPath: config.roots[0], properties: ['openDirectory'] }); return r && expand(r); });
ipcMain.handle('pickImage', async () => (await pick({ title: 'Pick a picture', defaultPath: app.getPath('pictures'), filters: imageFilter, properties: ['openFile'] }))?.[0] ?? null);
ipcMain.handle('pickVideo', async () => (await pick({ title: 'Pick a short video', defaultPath: app.getPath('videos'), filters: videoFilter, properties: ['openFile'] }))?.[0] ?? null);
ipcMain.handle('expand', (_, paths) => expand(paths));
ipcMain.handle('readTags', (_, file) => { try { return tags.read(file); } catch (e) { return { error: String(e.message || e) }; } });
const reason = e => ['EPERM', 'EACCES', 'EBUSY'].includes(e.code) ? 'Windows says this file is read-only or in use' : e.code === 'ENOENT' ? "This file isn't there any more" : String(e.message || e);
/** Renames the song if needed, writes its tags, and returns where it is now. */
ipcMain.handle('saveSong', async (_, file, name, changes) => {
  let now = file;
  try {
    now = await tags.rename(file, name);
    if (now !== file) win?.webContents.send('moved', file, now);
    if (Object.keys(changes).length) await tags.write(now, changes);
    return { path: now };
  } catch (e) { return { path: now, error: reason(e) }; }
});
ipcMain.handle('playlists', async () => {
  const l = await scan();
  return l.playlists.map(p => ({ id: p.id, name: p.name, count: p.tracks.length, root: config.roots.includes(p.id) && l.playlists.some(q => q !== p && within(q.id, p.id)), cover: p.cover }));
});
ipcMain.handle('moveSong', async (_, file, playlist) => {
  try {
    if (!current.playlists.some(p => p.id === playlist)) throw new Error('That playlist is gone');
    const now = await tags.move(file, playlist);
    if (now !== file) win?.webContents.send('moved', file, now);
    return { path: now };
  } catch (e) { return { path: file, error: reason(e) }; }
});
/** Why this song can't become an MP3 (asked before the slow part), or null. */
ipcMain.handle('mp3Problem', (_, file) => tags.mp3Path(file).then(() => null, reason));
/** Saves the finished MP3 next to the song. Only then the song itself goes to the recycle bin or, with `keep`, into the originals folder. */
ipcMain.handle('saveMp3', async (_, file, bytes, keep) => {
  let now;
  try { now = await tags.saveMp3(file, bytes); } catch (e) { return { path: file, error: reason(e) }; }
  win?.webContents.send('moved', file, now);
  try {
    if (keep) {
      const folder = path.join(path.dirname(file), tags.ORIGINALS);
      await fs.promises.mkdir(folder, { recursive: true });
      await tags.move(file, folder);
    } else await shell.trashItem(file);
    return { path: now };
  } catch { return { path: now, left: true }; }
});
ipcMain.handle('openFormatter', (_, paths) => openFormatter(paths));
ipcMain.handle('waitingSongs', () => waiting.splice(0));
ipcMain.handle('closeFormatter', () => tagWin?.close());
ipcMain.handle('setBackground', async (_, file) => { if (tags.isImage(file)) await fs.promises.copyFile(file, data('background')); });
ipcMain.handle('setVideo', async (_, file) => { if (tags.isVideo(file)) await fs.promises.copyFile(file, data('video')); });
ipcMain.handle('version', () => app.getVersion());
ipcMain.on('unsaved', (_, n) => { unsaved = n; });

/* ---------- window ---------- */
const prefs = () => ({ preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: true, nodeIntegration: false, backgroundThrottling: false, autoplayPolicy: 'no-user-gesture-required' });
/** Pages never open other pages, and a file dropped in the wrong place must not replace the app. */
function guard(w) {
  w.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  w.webContents.on('will-navigate', e => e.preventDefault());
}
function createWindow() {
  win = new BrowserWindow({
    width: 1100, height: 760, minWidth: 420, minHeight: 560, ...config.bounds, show: false,
    backgroundColor: '#000000', title: 'RSMP3', icon: path.join(UI, 'icon.ico'),
    titleBarStyle: 'hidden', titleBarOverlay: { color: '#00000000', symbolColor: '#ffffff', height: 36 },
    webPreferences: prefs()
  });
  win.once('ready-to-show', () => { if (config.maximized) win.maximize(); win.show(); });
  guard(win);
  // moving backgrounds rest while nobody can see them
  for (const [event, seen] of [['minimize', false], ['hide', false], ['restore', true], ['show', true]]) win.on(event, () => win.webContents.send('seen', seen));
  win.on('close', e => {
    if (tagWin) { if (!mayClose(tagWin)) return e.preventDefault(); tagWin.destroy(); }
    config.maximized = win.isMaximized(); config.bounds = win.getNormalBounds(); saveConfig();
  });
  win.loadURL('rsmp3://app/index.html');
}

/** The formatter is its own small window, like Ear Tag. */
function openFormatter(paths) {
  waiting.push(...(paths || []));
  if (tagWin) { if (tagWin.isMinimized()) tagWin.restore(); tagWin.focus(); return tagWin.webContents.send('songs', waiting.splice(0)); }
  tagWin = new BrowserWindow({
    width: 380, height: 700, minWidth: 340, minHeight: 480, ...config.formatter, show: false, frame: false,
    backgroundColor: '#222226', title: 'Formatter', icon: path.join(UI, 'icon.ico'), webPreferences: prefs()
  });
  tagWin.once('ready-to-show', () => tagWin.show());
  guard(tagWin);
  tagWin.on('close', e => { if (!mayClose(tagWin)) return e.preventDefault(); config.formatter = tagWin.getNormalBounds(); saveConfig(); });
  tagWin.on('closed', () => { tagWin = null; unsaved = 0; });
  tagWin.loadURL('rsmp3://app/formatter.html');
}
const mayClose = w => !unsaved || dialog.showMessageBoxSync(w, { type: 'warning', message: `You have unsaved changes in ${unsaved} ${unsaved === 1 ? 'song' : 'songs'}.`, buttons: ['Go back', 'Close without saving'], defaultId: 0, cancelId: 0 }) === 1;

/* ---------- updates ---------- */
/** What the update button at the top shows: null, { state: 'loading', percent } or { state: 'ready', version }. */
let update = null, updater = null;
function showUpdate(u) { update = u; if (win && !win.isDestroyed()) win.webContents.send('update', u); }
/** Looks for a new version at start and every hour, and downloads it. What happened is in update.log. */
function checkUpdates() {
  const feed = process.env.RSMP3_FEED; // the Windows test uses its own server
  if (!app.isPackaged || (process.env.RSMP3_DATA && !feed)) return;
  const log = level => (...a) => fs.appendFile(data('update.log'), `${new Date().toISOString()} ${level} ${a.map(x => x?.stack || String(x)).join(' ')}\n`, () => {});
  fs.rmSync(data('update.log'), { force: true });
  updater = require('electron-updater').autoUpdater;
  updater.logger = { info: log('info'), warn: log('warn'), error: log('error'), debug: () => {} };
  updater.disableDifferentialDownload = true;
  if (feed) updater.setFeedURL({ provider: 'generic', url: feed });
  updater.on('download-progress', p => showUpdate({ state: 'loading', percent: Math.floor(p.percent) }));
  updater.on('update-downloaded', i => showUpdate({ state: 'ready', version: i.version }));
  updater.on('error', () => { if (update?.state === 'loading') showUpdate(null); });
  const check = () => { if (!update) updater.checkForUpdates().catch(() => {}); };
  check(); setInterval(check, 3600e3);
}
ipcMain.handle('update', () => update);
ipcMain.handle('installUpdate', () => {
  if (update?.state !== 'ready' || (tagWin && !mayClose(tagWin))) return;
  unsaved = 0;
  updater.quitAndInstall(true, true); // no installer window, and the app opens again by itself
});

if (!app.requestSingleInstanceLock()) app.quit();
else {
  app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
  app.whenReady().then(() => {
    try { config = JSON.parse(fs.readFileSync(data('config.json'), 'utf8')); } catch { /* first start */ }
    config.roots ??= config.root ? [config.root] : []; // up to build 15 there was only one folder
    delete config.root;
    library = new Library(data('library.json'));
    protocol.handle('rsmp3', serve);
    session.defaultSession.setPermissionRequestHandler((_, __, done) => done(false));
    createWindow(); watch(); checkUpdates();
  });
  app.on('window-all-closed', () => app.quit());
}
