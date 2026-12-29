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
const data = name => path.join(app.getPath('userData'), name);
let win, library, config = {}, watcher, scanTimer, scanning = null, unsaved = 0;

const saveConfig = () => fs.writeFileSync(data('config.json'), JSON.stringify(config));

/* ---------- pages, songs and covers: rsmp3://app/… ---------- */
const notFound = () => new Response('', { status: 404 });
async function serve(req) {
  const url = new URL(req.url), file = url.searchParams.get('p');
  try {
    if (url.pathname === '/file') {
      if (!file || !(tags.isAudio(file) || tags.isImage(file))) return notFound();
      return await net.fetch(pathToFileURL(file).toString());
    }
    if (url.pathname === '/cover') {
      if (!file || !tags.isAudio(file)) return notFound();
      const c = tags.cover(file);
      return c ? new Response(c.data, { headers: { 'content-type': c.type, 'cache-control': 'max-age=3600' } }) : notFound();
    }
    if (url.pathname === '/background') return await net.fetch(pathToFileURL(data('background')).toString());
    const page = path.join(UI, path.normalize(decodeURIComponent(url.pathname)));
    return page.startsWith(UI + path.sep) ? await net.fetch(pathToFileURL(page).toString()) : notFound();
  } catch { return notFound(); }
}

/* ---------- library ---------- */
async function scan() {
  if (!config.root) return { root: null, playlists: [], tracks: {} };
  if (scanning) await scanning;
  scanning = library.scan(config.root);
  try { return await scanning; } finally { scanning = null; }
}
async function push() { const lib = await scan(); if (win && !win.isDestroyed()) win.webContents.send('library', lib); }
function watch() {
  watcher?.close(); watcher = null;
  if (!config.root) return;
  try {
    watcher = fs.watch(config.root, { recursive: true }, (_, name) => {
      if (name && path.basename(String(name)).startsWith('.rsmp3-')) return;
      clearTimeout(scanTimer); scanTimer = setTimeout(push, 1500);
    });
    watcher.on('error', () => { /* folder went away, e.g. a USB stick */ });
  } catch { /* no live updates for this folder */ }
}

/** Files and folders → the songs in them. */
async function expand(paths) {
  const out = [];
  const visit = async (p, depth) => {
    let st; try { st = await fs.promises.stat(p); } catch { return; }
    if (st.isFile()) { if (tags.isAudio(p)) out.push(p); return; }
    if (depth > 5) return;
    const names = (await fs.promises.readdir(p).catch(() => [])).filter(n => !n.startsWith('.'));
    names.sort(new Intl.Collator(undefined, { numeric: true }).compare);
    for (const n of names) await visit(path.join(p, n), depth + 1);
  };
  for (const p of paths) await visit(p, 0);
  return [...new Set(out)];
}
const pick = async options => { const r = await dialog.showOpenDialog(win, options); return r.canceled ? null : r.filePaths; };
const songFilter = [{ name: 'Songs', extensions: tags.AUDIO.map(e => e.slice(1)) }];
const imageFilter = [{ name: 'Pictures', extensions: tags.IMAGE.map(e => e.slice(1)) }];

ipcMain.handle('library', scan);
ipcMain.handle('rescan', push);
ipcMain.handle('chooseFolder', async () => {
  const r = await pick({ title: 'Pick your music folder', defaultPath: config.root || app.getPath('music'), properties: ['openDirectory'] });
  if (!r) return null;
  config.root = r[0]; saveConfig(); watch();
  return scan();
});
ipcMain.handle('pickSongs', async () => pick({ title: 'Open songs', defaultPath: config.root, filters: songFilter, properties: ['openFile', 'multiSelections'] }));
ipcMain.handle('pickSongFolder', async () => { const r = await pick({ title: 'Open a folder', defaultPath: config.root, properties: ['openDirectory'] }); return r && expand(r); });
ipcMain.handle('pickImage', async () => (await pick({ title: 'Pick a picture', defaultPath: app.getPath('pictures'), filters: imageFilter, properties: ['openFile'] }))?.[0] ?? null);
ipcMain.handle('expand', (_, paths) => expand(paths));
ipcMain.handle('readTags', (_, file) => { try { return tags.read(file); } catch (e) { return { error: String(e.message || e) }; } });
ipcMain.handle('writeTags', async (_, file, changes) => { try { await tags.write(file, changes); return null; } catch (e) { return e.code === 'EPERM' || e.code === 'EACCES' ? 'Windows says this file is read-only or in use' : String(e.message || e); } });
ipcMain.handle('setBackground', async (_, file) => { if (tags.isImage(file)) await fs.promises.copyFile(file, data('background')); });
ipcMain.on('unsaved', (_, n) => { unsaved = n; });

/* ---------- window ---------- */
function createWindow() {
  win = new BrowserWindow({
    width: 1100, height: 760, minWidth: 420, minHeight: 560, ...config.bounds, show: false,
    backgroundColor: '#000000', title: 'RSMP3', icon: path.join(UI, 'icon.png'),
    titleBarStyle: 'hidden', titleBarOverlay: { color: '#00000000', symbolColor: '#ffffff', height: 36 },
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: true, nodeIntegration: false, backgroundThrottling: false, autoplayPolicy: 'no-user-gesture-required' }
  });
  win.once('ready-to-show', () => { if (config.maximized) win.maximize(); win.show(); });
  win.webContents.setWindowOpenHandler(({ url }) => { if (url.startsWith('https://')) shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('will-navigate', e => e.preventDefault()); // a file dropped in the wrong place must not replace the app
  win.on('close', e => {
    if (unsaved && dialog.showMessageBoxSync(win, { type: 'warning', message: `You have unsaved tag changes in ${unsaved} ${unsaved === 1 ? 'song' : 'songs'}.`, buttons: ['Go back', 'Close without saving'], defaultId: 0, cancelId: 0 }) === 0) return e.preventDefault();
    config.maximized = win.isMaximized(); config.bounds = win.getNormalBounds(); saveConfig();
  });
  win.loadURL('rsmp3://app/index.html');
}

/** Looks for a new version at start, downloads it quietly and installs it when the app closes. */
function checkUpdates() {
  if (!app.isPackaged || process.env.RSMP3_DATA) return;
  const { autoUpdater } = require('electron-updater');
  autoUpdater.disableDifferentialDownload = true;
  autoUpdater.on('update-downloaded', i => win?.webContents.send('update', i.version));
  autoUpdater.on('error', () => { /* offline: try again next start */ });
  autoUpdater.checkForUpdates().catch(() => {});
}

if (!app.requestSingleInstanceLock()) app.quit();
else {
  app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
  app.whenReady().then(() => {
    try { config = JSON.parse(fs.readFileSync(data('config.json'), 'utf8')); } catch { /* first start */ }
    library = new Library(data('library.json'));
    protocol.handle('rsmp3', serve);
    session.defaultSession.setPermissionRequestHandler((_, __, done) => done(false));
    createWindow(); watch(); checkUpdates();
  });
  app.on('window-all-closed', () => app.quit());
}
