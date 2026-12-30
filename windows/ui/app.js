'use strict';
/* Screens: home, playlist, search, settings, the player bar and the big player. */

const app = $('#app');
const background = h('div.bg', h('i'), h('i'), h('i'), scenes.el);
const head = h('header.top'), view = h('main.view.scroll'), bar = h('footer.bar.surface', { hidden: true }), big = h('section.np', { 'aria-label': 'Player' });
app.append(background, head, view, clawd.strip, bar, big);
let version = '';
let page = { name: 'home' }, query = '', loading = true;

/* ---------- theme ---------- */
const TINTS = { Coral: '#CF6B55', Rose: '#E84393', Crimson: '#C0392B', Peach: '#FAB1A0', Gold: '#F1C40F', Lime: '#A3CB38', Forest: '#27AE60', Mint: '#1ABC9C', Ice: '#74B9FF', Ocean: '#2E86DE', Violet: '#8E44AD', Lavender: '#A29BFE', Midnight: '#2C3E50', Silver: '#B2BEC3' };
let coverTint = null, photo = Date.now();
function applyTheme() {
  const scene = ['aurora', 'city', 'video'].includes(prefs.theme), glass = scene || prefs.theme === 'glass' || prefs.theme === 'image', pet = prefs.theme === 'clawd', t = prefs.theme === 'glass' ? (prefs.autoGlass && coverTint) || prefs.tint : null;
  app.classList.toggle('glass', glass); app.classList.toggle('clawd-look', pet); app.classList.toggle('image', prefs.theme === 'image');
  app.classList.toggle('scene', scene); for (const n of ['aurora', 'city', 'video']) app.classList.toggle(n + '-look', prefs.theme === n);
  const set = (k, v) => v ? app.style.setProperty(k, v) : app.style.removeProperty(k);
  set('--b1', t); set('--b2', t && `color-mix(in srgb, ${t} 60%, #000)`); set('--b3', t && `color-mix(in srgb, ${t} 85%, #000)`);
  set('--surface', pet ? '#2f2d29' : !glass ? null : prefs.theme === 'aurora' ? 'rgba(150,235,225,.12)' : prefs.theme === 'city' ? 'rgba(40,18,60,.5)' : t ? `color-mix(in srgb, ${t} 34%, rgba(255,255,255,.12))` : 'rgba(255,255,255,.13)');
  set('--surface-line', glass ? 'rgba(255,255,255,.2)' : null);
  set('--photo', prefs.theme === 'image' ? `url("background?v=${photo}")` : null);
  clawd.show(pet); scenes.show(prefs.theme);
}
/** The main colour of the playing cover, for "Color from cover". */
let tintFor = null;
async function readTint() {
  const src = trackCover(player.track);
  if (src === tintFor) return;
  tintFor = src; coverTint = null;
  if (src) try {
    const img = new Image(); img.src = src; await img.decode();
    const c = h('canvas', { width: 24, height: 24 }), g = c.getContext('2d');
    g.drawImage(img, 0, 0, 24, 24);
    const d = g.getImageData(0, 0, 24, 24).data, sum = [0, 0, 0]; let all = 0;
    for (let i = 0; i < d.length; i += 4) {
      const w = (Math.max(d[i], d[i + 1], d[i + 2]) - Math.min(d[i], d[i + 1], d[i + 2])) ** 1.5 + 1;
      for (let k = 0; k < 3; k++) sum[k] += d[i + k] * w;
      all += w;
    }
    if (tintFor === src) coverTint = `rgb(${sum.map(v => Math.round(v / all)).join(',')})`;
  } catch { /* no colour then */ }
  applyTheme();
}

/* ---------- small pieces ---------- */
const round = (name, label, onclick, cls = '') => h('button.round.plop' + cls, { 'aria-label': label, title: label, onclick }, icon(name));
function art(src, cls = '') {
  const box = h('div.art' + cls, icon('note'));
  if (src) box.append(h('img', { src, alt: '', loading: 'lazy', draggable: 'false', onerror: e => e.target.remove() }));
  return box;
}
const songs = n => n === 1 ? '1 song' : n + ' songs';
function go(name, arg) {
  page = { name, arg };
  if (name !== 'search') query = '';
  big.classList.remove('open');
  draw(); view.scrollTop = 0;
}
function goBack() { page.name === 'search' ? (query = '', go('home')) : go('home'); }

/* ---------- top bar ---------- */
const searchBox = h('input', { type: 'text', placeholder: 'Search', 'aria-label': 'Search songs', spellcheck: 'false' });
searchBox.oninput = () => { query = searchBox.value; page = { name: query.trim() ? 'search' : 'home' }; draw(); };
const title = h('div.grow.serif.hello');
const backBtn = round('left', 'Back', goBack);
/** Only there while an update is loading or waiting. */
const updateBtn = h('button.update.plop', { hidden: true, onclick: () => { updateBtn.disabled = true; pc.installUpdate().finally(() => { updateBtn.disabled = false; }); } });
function drawUpdate(u) {
  updateBtn.hidden = !u; updateBtn.classList.toggle('ready', u?.state === 'ready');
  updateBtn.disabled = u?.state !== 'ready';
  updateBtn.textContent = !u ? '' : u.state === 'ready' ? 'Update & restart' : `Updating ${u.percent} %`;
}
head.append(backBtn, title, updateBtn, h('label.find.surface', icon('search'), searchBox),
  round('tag', 'Formatter', () => pc.openFormatter([]), '.surface'), round('folder', 'Add music folder', chooseFolder, '.surface'), round('gear', 'Settings', () => go('settings'), '.surface'));

async function chooseFolder() {
  const old = page.name;
  const l = await pc.chooseFolder();
  if (l) { loading = false; lib.set(l); if (old !== 'home') go('home'); }
}

/* ---------- screens ---------- */
function drawTitle() { title.textContent = { home: clawd.hello(), settings: 'settings', search: 'search' }[page.name] || ''; }
function draw() {
  drawTitle();
  backBtn.hidden = page.name === 'home';
  if (searchBox.value !== query) searchBox.value = query;
  view.className = 'view scroll ' + page.name;
  view.replaceChildren(...[({ home, playlist, search, settings }[page.name])()].flat());
  marks();
}
function home() {
  if (!lib.root) return loading ? [] : h('div.pick.surface', h('p.serif', 'pick your music folder.'), h('p.dim', 'Every folder inside it is a playlist. Put one picture in a folder to use it as the cover.'), h('button.main', { onclick: chooseFolder }, 'Choose folder'));
  if (loading && !lib.playlists.length) return h('p.serif.empty', 'looking for music…');
  if (!lib.playlists.length) return h('p.serif.empty', 'no playlists yet. put songs in a folder inside your music folder.');
  const favs = lib.list(FAVS);
  return h('div.covers', [...(favs.tracks.length ? [favs] : []), ...lib.playlists].map(l => h('button.tile.plop', { onclick: () => go('playlist', l.id) },
    l.fav ? h('div.art.favs', icon('heart')) : art(listCover(l)), h('b.clip', l.name), h('span.dim', songs(l.tracks.length)))));
}
function row(path, listId, n) {
  const t = lib.tracks[path];
  const el = h('div.track', { 'data-path': path, ondblclick: () => player.start(path, listId) },
    h('button.num', { 'aria-label': 'Play ' + t.title, onclick: () => player.path === path ? player.toggle() : player.start(path, listId) }, h('span', n), icon('play'), icon('pause')),
    art(trackCover(t), '.s'), h('div.grow', h('div.clip.bold', t.title), h('div.clip.dim.foot', t.artist || 'Unknown artist')),
    h('button.icon.edit', { 'aria-label': 'Edit tags', title: 'Edit tags', onclick: () => pc.openFormatter([path]) }, icon('pencil')),
    h('button.icon.fav', { 'aria-label': 'Favourite', title: 'Favourite', onclick: () => player.fav(path) }, icon('heart')),
    h('span.dim.foot.time', t.seconds ? mmss(t.seconds) : ''));
  return el;
}
function playlist() {
  const l = lib.list(page.arg);
  if (!l) return h('p.serif.empty', 'this playlist is gone.');
  const paths = l.tracks.filter(p => lib.tracks[p]), total = paths.reduce((s, p) => s + lib.tracks[p].seconds, 0);
  return [h('div.pl-head', l.fav ? h('div.art.favs', icon('heart')) : art(listCover(l)), h('div.grow', h('h1.clip', l.name), h('p.dim', `${songs(paths.length)}, ${Math.max(1, Math.round(total / 60))} min`),
    h('div.pl-btns', h('button.main', { disabled: !paths.length, onclick: () => player.start(paths[0], l.id, false) }, icon('play'), 'Play'),
      h('button.main.surface', { disabled: !paths.length, onclick: () => player.start(null, l.id, true) }, icon('shuffle'), 'Shuffle'),
      h('button.main.surface', { disabled: !paths.length, onclick: () => pc.openFormatter(paths) }, icon('tag'), 'Edit tags'),
      !l.fav && h('button.icon', { 'aria-label': 'Take out of the app', title: 'Take out of the app', onclick: async () => { const now = await pc.removeFolder(l.id); if (now) { lib.set(now); go('home'); } } }, icon('trash'))))),
  h('div', paths.map((p, i) => row(p, l.id, i + 1)))];
}
function search() {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  const hits = lib.playlists.flatMap(l => l.tracks.map(p => [p, l.id])).filter(([p]) => { const t = lib.tracks[p], s = `${t.title} ${t.artist} ${t.album}`.toLowerCase(); return words.every(w => s.includes(w)); }).slice(0, 200);
  return hits.length ? h('div', hits.map(([p, id], i) => row(p, id, i + 1))) : h('p.serif.empty', 'nothing found.');
}

/* ---------- settings: themes, EQ, crossfade ---------- */
function settings() {
  const save = redraw => { prefs.save(); applyTheme(); player.apply(); if (redraw) { const y = view.scrollTop; draw(); view.scrollTop = y; } };
  const line = (label, el) => h('div.line', h('span', label), el);
  const chip = (label, active, fn) => h('button.chip' + (active ? '.on' : ''), { onclick: () => { fn(); save(true); } }, label);
  const card = (ic, name, ...body) => h('section.card.surface', h('h2', icon(ic), name), ...body);
  const slide = (label, min, max, step, value, text, fn) => { const v = h('b', text(value)); return h('div', line(label, v), slider(min, max, step, value, x => { fn(x); v.textContent = text(x); save(); }, label)); };
  const signed = g => (g > 0 ? '+' : '') + g;

  const theme = card('palette', 'Themes',
    h('div.chips', Object.entries({ oled: 'OLED', glass: 'Liquid Glass', image: 'Image', video: 'Video', aurora: 'Northern Lights', city: 'Neon Rain', clawd: 'Clawd' }).map(([id, n]) => h('button.chip' + (prefs.theme === id ? '.on' : ''), { onclick: () => id === 'image' && !prefs.photo ? pickPhoto() : id === 'video' && !prefs.video ? pickVideo() : (prefs.theme = id, save(true)) }, n))),
    prefs.theme === 'glass' && h('div.sw', h('button.none' + (!prefs.tint && !prefs.autoGlass ? '.on' : ''), { 'aria-label': 'No colour', title: 'No colour', onclick: () => { prefs.tint = null; prefs.autoGlass = false; save(true); } }),
      Object.entries(TINTS).map(([n, t]) => h('button' + (prefs.tint === t && !prefs.autoGlass ? '.on' : ''), { 'aria-label': n, title: n, style: 'background:' + t, onclick: () => { prefs.tint = t; prefs.autoGlass = false; save(true); } }))),
    prefs.theme === 'glass' && line('Colour from cover', toggle('Colour from cover', prefs.autoGlass, v => { prefs.autoGlass = v; save(true); })),
    prefs.theme === 'image' && h('button.main.surface', { onclick: pickPhoto }, 'Choose another picture'),
    prefs.theme === 'video' && h('button.main.surface', { onclick: pickVideo }, 'Choose another video'));
  async function pickPhoto() {
    const p = await pc.pickImage();
    if (!p) return;
    await pc.setBackground(p); photo = Date.now(); prefs.photo = true; prefs.theme = 'image'; save(true);
  }

  async function pickVideo() {
    const p = await pc.pickVideo();
    if (!p) return;
    try { await scenes.setVideo(p); } catch (e) { return toast(e.message); }
    prefs.video = true; prefs.theme = 'video'; save(true);
  }

  const cols = EQ_FREQ.map((f, i) => {
    const v = h('span', signed(prefs.eq[i])), s = h('input', { type: 'range', min: -12, max: 12, step: 1, 'aria-label': f + ' Hz' });
    s.value = prefs.eq[i];
    s.oninput = () => { prefs.eq[i] = +s.value; prefs.eqName = 'Custom'; v.textContent = signed(+s.value); save(); };
    s.onchange = () => save(true);
    return h('div', v, s, h('span', f >= 1000 ? f / 1000 + 'k' : f));
  });
  const eq = card('sliders', 'Equalizer', line('On', toggle('Equalizer', prefs.eqOn, v => { prefs.eqOn = v; save(true); })),
    h('div.chips', Object.entries(EQ_PRESETS).map(([n, g]) => chip(n, prefs.eqName === n, () => { prefs.eq = [...g]; prefs.eqName = n; prefs.eqOn = true; }))), h('div.eq' + (prefs.eqOn ? '' : '.off'), cols));

  const fade = card('cross', 'Crossfade', slide('Duration', 0, 15, 1, prefs.fade, v => v < 1 ? 'Off' : v + ' s', v => { prefs.fade = v; }),
    slide('Next song starts at', 0, 1, 0.05, prefs.fadeStart, v => Math.round(v * 100) + ' %', v => { prefs.fadeStart = v; }),
    line('Smooth curve', toggle('Smooth curve', prefs.fadeSmooth, v => { prefs.fadeSmooth = v; save(); })));
  return h('div.cards', theme, eq, fade, h('p.dim.foot.version', version && 'Version ' + version));
}

/* ---------- player bar and big player ---------- */
const seekers = [];
function seekRow() {
  const now = h('span'), end = h('span');
  let held = false;
  const s = slider(0, 1000, 1, 0, v => { held = true; now.textContent = mmss(v / 1000 * player.duration); }, 'Position');
  s.addEventListener('change', () => { player.seek(s.value / 1000 * player.duration); held = false; });
  seekers.push(() => { if (held) return; const d = player.duration; s.set(d ? player.time / d * 1000 : 0); now.textContent = mmss(player.time); end.textContent = mmss(d); });
  return h('div.seek', now, s, end);
}
const drawTime = () => seekers.forEach(f => f());
function controls() {
  const b = (ic, label, fn, cls) => h('button.icon.plop' + cls, { 'aria-label': label, title: label, onclick: fn }, icon(ic));
  return h('div.ctl', b('shuffle', 'Shuffle', () => player.shuffle(), '.c-shuffle'), b('prev', 'Previous', () => player.previous(), ''), b('play', 'Play or pause', () => player.toggle(), '.c-play'), b('next', 'Next', () => player.next(), ''), b('repeat', 'Repeat', () => player.repeat(), '.c-repeat'));
}
const volumes = [];
function volumeRow() {
  const s = slider(0, 1, 0.01, prefs.volume, v => player.volume(v), 'Volume');
  volumes.push(() => s.set(prefs.muted ? 0 : prefs.volume));
  return h('div.vol', h('button.icon', { 'aria-label': 'Mute', title: 'Mute', onclick: () => player.mute() }, icon('sound')), s);
}
const favBtn = () => h('button.icon.plop.c-fav', { 'aria-label': 'Favourite', title: 'Favourite', onclick: () => player.path && player.fav(player.path) }, icon('heart'));
const barInfo = h('button.now', { 'aria-label': 'Open the player', onclick: () => big.classList.add('open') }), bigArt = h('div.np-art'), bigText = h('div.np-text');
bar.append(h('div.bar-l', barInfo, favBtn()), h('div.bar-m', controls(), seekRow()), volumeRow());
big.append(h('div.bg', h('i'), h('i'), h('i')), round('down', 'Close the player', () => big.classList.remove('open'), '.np-close'), h('div.np-in', bigArt, h('div.np-side', h('div.row', bigText, favBtn()), seekRow(), controls(), volumeRow())));

let shown = '';
function drawTrack() {
  const t = player.track;
  bar.hidden = !t; app.classList.toggle('has-bar', !!t);
  if (!t) { big.classList.remove('open'); shown = ''; return; }
  const key = [t.path, t.mtime, trackCover(t)].join();
  if (key !== shown) {
    shown = key;
    const src = trackCover(t), who = t.artist || 'Unknown artist';
    barInfo.replaceChildren(art(src, '.s'), h('span.grow', h('span.clip.bold', t.title), h('span.clip.dim.foot', who)));
    bigArt.replaceChildren(art(src), clawd.peek); bigText.replaceChildren(h('h2.clip', t.title), h('p.clip.dim', who));
    document.title = `${t.title} · RSMP3`;
    readTint();
  }
  drawTime(); marks();
}
/** Everything that only changes a class or an icon. */
function marks() {
  const p = player.path, playing = player.playing;
  app.classList.toggle('playing', playing);
  app.querySelectorAll('.c-play').forEach(b => b.replaceChildren(icon(playing ? 'pause' : 'play')));
  app.querySelectorAll('.c-shuffle').forEach(b => b.classList.toggle('on', prefs.shuffle));
  app.querySelectorAll('.c-repeat').forEach(b => { b.classList.toggle('on', prefs.repeat !== 'off'); b.title = { all: 'Repeat all', one: 'Repeat one', off: 'Repeat off' }[prefs.repeat]; b.replaceChildren(icon(prefs.repeat === 'one' ? 'repeat1' : 'repeat')); });
  app.querySelectorAll('.c-fav').forEach(b => b.classList.toggle('on', !!p && player.isFav(p)));
  view.querySelectorAll('.track').forEach(r => { r.classList.toggle('now', r.dataset.path === p); $('.fav', r).classList.toggle('on', player.isFav(r.dataset.path)); });
}

on('track', drawTrack); on('state', () => { marks(); drawTitle(); }); on('time', drawTime); on('volume', () => volumes.forEach(f => f()));
on('fav', () => page.name === 'home' || page.arg === FAVS ? draw() : marks());
on('library', () => { if (page.name !== 'settings') draw(); });

/* ---------- keyboard and dropped files ---------- */
addEventListener('keydown', e => {
  if (e.ctrlKey && e.key.toLowerCase() === 'f') { e.preventDefault(); big.classList.remove('open'); return searchBox.focus(); }
  if (e.key === 'Escape') { if (big.classList.contains('open')) return big.classList.remove('open'); document.activeElement?.blur?.(); if (page.name !== 'home') goBack(); return; }
  if (e.target.matches('input, textarea') || e.ctrlKey || e.altKey || e.metaKey) return;
  const act = { ' ': () => player.toggle(), ArrowRight: () => player.seek(player.time + 5), ArrowLeft: () => player.seek(player.time - 5), ArrowUp: () => player.volume(prefs.volume + 0.05), ArrowDown: () => player.volume(prefs.volume - 0.05), n: () => player.next(), p: () => player.previous(), m: () => player.mute(), s: () => player.shuffle(), r: () => player.repeat() }[e.key];
  if (act) { e.preventDefault(); act(); }
});
addEventListener('dragover', e => { e.preventDefault(); e.dataTransfer.dropEffect = 'copy'; });
addEventListener('drop', e => {
  e.preventDefault();
  const paths = [...e.dataTransfer.files].map(f => pc.pathOf(f)).filter(Boolean);
  if (paths.length) pc.openFormatter(paths);
});

pc.onMoved((from, to) => lib.moved(from, to));
pc.onLibrary(l => { loading = false; lib.set(l); });
pc.onUpdate(drawUpdate); pc.update().then(drawUpdate);
pc.version().then(v => { version = v; });
applyTheme(); draw();
pc.library().then(l => { loading = false; lib.set(l); volumes.forEach(f => f()); });
