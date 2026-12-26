'use strict';
/* The app itself: home and its gestures, playlist, player, search, settings, stats, Wrapped, games screen. */

const app = $('#app');
const VERSION = '8.4';

/* ---------- theme ---------- */
const TINTS = ['#CF6B55', '#E0A34A', '#5FAF6B', '#4A9FC9', '#5E6BD8', '#9A5FD0', '#D8609A'];
function applyTheme() {
  app.className = 'app-shell' + (prefs.theme === 'glass' ? ' glass' : prefs.theme === 'image' ? ' glass image' : '');
  const auto = prefs.autoGlass && player.track ? player.track.tint : null, t = auto || prefs.tint;
  const set = (k, v) => v ? app.style.setProperty(k, v) : app.style.removeProperty(k);
  set('--b1', t); set('--b2', t && `color-mix(in srgb, ${t} 60%, #000)`); set('--b3', t && `color-mix(in srgb, ${t} 85%, #000)`);
  set('--surface', prefs.theme === 'oled' ? null : t ? `color-mix(in srgb, ${t} 34%, rgba(255,255,255,.12))` : 'rgba(255,255,255,.13)');
  set('--surface-line', prefs.theme === 'oled' ? null : 'rgba(255,255,255,.2)');
  app.style.setProperty('--title-color', prefs.titleColor);
}
on('track', app, applyTheme);

/* ---------- home ---------- */
const covers = h('div.covers'), homeScroll = h('div.scroll', covers);
const wrappedBtn = h('button.heartbtn.plop', { 'aria-label': 'RSMP3 Wrapped', onclick: () => openWrapped() }, '❤️');
const home = h('div.layer.home', bg(), homeScroll, wrappedBtn);
const mini = h('div.mini.surface.row', { hidden: true });
let ghost = false, gravity = null, lastHold = 0, moved = false;

const noCover = l => h('div.nocover.surface', icon(l.mine && !l.tracks.length ? 'plus' : 'note'), h('span', l.name));
const coverTile = l => l.cover ? h('img', { src: l.cover, alt: l.name, draggable: 'false' }) : noCover(l);
function drawHome() {
  covers.replaceChildren(...(ghost || gravity ? [] : playlists.map(l => h('button.tile', { 'aria-label': l.name, onclick: () => { if (!moved && Date.now() - lastHold > 1000) openList(l); } }, coverTile(l)))));
}
on('library', home, drawHome);

function flash(e) { $('.flash', app)?.remove(); const el = h('div.flash', e); app.append(el); setTimeout(() => el.remove(), 1250); }
function toggleGhost() { closeAll(); setGravity(false); ghost = !ghost; drawHome(); flash('👻'); }

/* gestures: drag right, drag down, hold 3 s, 3 clicks, 5 clicks, three-finger double-tap */
let press = null, holdTimer, taps = 0, tapTimer;
home.addEventListener('pointerdown', e => {
  moved = false;
  if (e.target.closest('.heartbtn')) return;
  press = { x: e.clientX, y: e.clientY, body: e.target.closest('.gbody') };
  clearTimeout(holdTimer);
  holdTimer = setTimeout(() => { if (press && !moved) { lastHold = Date.now(); press = null; buzz(20); openStats(); } }, 3000);
});
addEventListener('pointermove', e => {
  if (!press) return;
  const dx = e.clientX - press.x, dy = e.clientY - press.y;
  if (Math.hypot(dx, dy) > 9) { moved = true; clearTimeout(holdTimer); }
  if (moved && !press.body && !gravity && dy > 0 && dy > Math.abs(dx) && homeScroll.scrollTop <= 0) { covers.style.transition = 'none'; covers.style.transform = `translateY(${dy * 0.45}px)`; }
});
function endPress(e) {
  clearTimeout(holdTimer);
  covers.style.transition = covers.style.transform = '';
  if (!press) return;
  const dx = e.clientX - press.x, dy = e.clientY - press.y, body = press.body;
  press = null;
  if (body) return;
  if (dx > 90 && Math.abs(dy) < dx * 0.6) return openSettings();
  if (dy > 90 && Math.abs(dx) < dy * 0.6 && homeScroll.scrollTop <= 0 && !gravity && !ghost) return openSearch();
}
addEventListener('pointerup', endPress);
addEventListener('pointercancel', e => { clearTimeout(holdTimer); covers.style.transition = covers.style.transform = ''; press = null; });
homeScroll.addEventListener('scroll', () => { if (homeScroll.scrollTop < -70 && !$('.search', app)) openSearch(); });
home.addEventListener('click', e => {
  if (moved || e.target.closest('.heartbtn, .tile')) return;
  taps++; clearTimeout(tapTimer);
  if (taps >= 5) { taps = 0; return setGravity(!gravity); }
  tapTimer = setTimeout(() => { if (taps === 3) startFun(); taps = 0; }, 400);
});
let three = 0;
home.addEventListener('touchstart', e => { if (e.touches.length === 3) { press = null; clearTimeout(holdTimer); if (Date.now() - three < 600) { three = 0; toggleGhost(); } else three = Date.now(); } }, { passive: true });

/* gravity mode: covers fall, bounce and roll */
const tilt = { x: 0, y: 1 }, held = new Set();
function setGravity(yes) {
  if (!!gravity === yes) return;
  if (!yes) { gravity.end = true; gravity.bodies.forEach(b => b.el.remove()); gravity = null; drawHome(); flash('📐'); return; }
  ghost = false;
  if (window.DeviceMotionEvent?.requestPermission) DeviceMotionEvent.requestPermission().catch(() => {});
  const W = home.clientWidth, H = home.clientHeight, size = clamp(Math.sqrt(W * H * 0.3 / playlists.length), 64, 140);
  const world = gravity = { end: false, bodies: playlists.map((l, i) => {
    const el = h('div.gbody', { style: `width:${size}px;height:${size}px` }, coverTile(l));
    const b = { el, x: rnd(size / 2, W - size / 2), y: size / 2 + (i % 4) * size * 0.3, vx: rnd(-80, 80), vy: 0, a: rnd(-25, 25), s: rnd(-2, 2), held: false };
    el.onpointerdown = e => { b.held = true; b.lx = e.clientX; b.ly = e.clientY; b.vx = b.vy = 0; b.lt = performance.now(); el.setPointerCapture(e.pointerId); };
    el.onpointermove = e => { if (!b.held) return; const now = performance.now(), dt = Math.max(0.008, (now - b.lt) / 1000), dx = e.clientX - b.lx, dy = e.clientY - b.ly; b.x += dx; b.y += dy; b.vx = clamp(dx / dt, -2500, 2500); b.vy = clamp(dy / dt, -2500, 2500); b.lx = e.clientX; b.ly = e.clientY; b.lt = now; };
    el.onpointerup = el.onpointercancel = () => { if (b.held) { b.held = false; b.s = b.vx / 60; if (performance.now() - b.lt > 90) b.vx = b.vy = 0; } };
    el.onclick = () => { if (!moved && Date.now() - lastHold > 1000) openList(l); };
    return b;
  }) };
  drawHome(); flash('🌍'); home.append(...world.bodies.map(b => b.el));
  let last = performance.now();
  (function step(now) {
    if (world.end) return;
    const dt = Math.min(1 / 30, (now - last) / 1000) / 2, W = home.clientWidth, H = player.track ? mini.offsetTop - 6 : home.clientHeight, r = size / 2; last = now;
    const gx = ((held.has('ArrowRight') ? 1 : 0) - (held.has('ArrowLeft') ? 1 : 0) || tilt.x) * 2600, gy = (held.has('ArrowUp') ? -1 : tilt.y) * 2600;
    for (let k = 0; k < 2; k++) {
      for (const b of world.bodies) {
        if (b.held) continue;
        b.vx = (b.vx + gx * dt) * 0.998; b.vy = (b.vy + gy * dt) * 0.998; b.x += b.vx * dt; b.y += b.vy * dt;
        if (b.y > H - r) { b.y = H - r; if (b.vy > 0) b.vy *= -0.42; b.vx *= 0.985; b.s = b.vx / r; }
        if (b.y < r) { b.y = r; if (b.vy < 0) b.vy *= -0.42; }
        if (b.x < r) { b.x = r; if (b.vx < 0) b.vx *= -0.42; b.s = -b.vy / r; }
        if (b.x > W - r) { b.x = W - r; if (b.vx > 0) b.vx *= -0.42; b.s = b.vy / r; }
      }
      const B = world.bodies;
      for (let i = 0; i < B.length; i++) for (let j = i + 1; j < B.length; j++) {
        const p = B[i], q = B[j], dx = q.x - p.x, dy = q.y - p.y, d = Math.hypot(dx, dy) || 1, over = size - d;
        if (over <= 0) continue;
        const nx = dx / d, ny = dy / d, wp = p.held ? 0 : q.held ? 1 : 0.5;
        p.x -= nx * over * wp; p.y -= ny * over * wp; q.x += nx * over * (1 - wp); q.y += ny * over * (1 - wp);
        const v = (q.vx - p.vx) * nx + (q.vy - p.vy) * ny;
        if (v < 0) { const im = -v * 0.68; if (!p.held) { p.vx -= im * nx; p.vy -= im * ny; } if (!q.held) { q.vx += im * nx; q.vy += im * ny; } }
      }
    }
    for (const b of world.bodies) { if (!b.held) { b.a += b.s * dt * 2 * 57.3; b.s *= 0.985; } b.el.style.transform = `translate(${b.x - r}px,${b.y - r}px) rotate(${b.a}deg)`; }
    requestAnimationFrame(step);
  })(last);
}
addEventListener('devicemotion', e => {
  const g = e.accelerationIncludingGravity;
  if (!g || g.x == null || Math.hypot(g.x, g.y) < 1.5) return;
  const s = /iPhone|iPad/.test(navigator.userAgent) ? 1 : -1;
  tilt.x = clamp(s * g.x / 9.8, -1, 1); tilt.y = clamp(-s * g.y / 9.8, -1, 1);
});

/* ---------- mini player ---------- */
function drawMini() {
  mini.hidden = !player.track; mini.style.display = player.track ? '' : 'none';
  if (!player.track) return;
  const btn = (name, label, fn, cls = '') => h('button' + cls, { 'aria-label': label, onclick: e => { e.stopPropagation(); fn(); } }, icon(name));
  mini.replaceChildren(player.track.cover ? h('img', { src: player.track.cover, alt: '' }) : h('div', { style: 'width:44px;height:44px;border-radius:8px;background:rgba(255,255,255,.1);display:grid;place-items:center' }, icon('note')),
    h('b.sub.grow.clip', player.track.title), btn('prev', 'Previous song', () => player.previous()), btn(player.playing ? 'pause' : 'play', player.playing ? 'Pause' : 'Play', () => player.toggle(), '.mid'), btn('next', 'Next song', () => player.next()));
}
mini.onclick = () => openPlayer();
for (const e of ['track', 'state']) on(e, mini, drawMini);

/* ---------- playlist ---------- */
const filePick = h('input', { type: 'file', multiple: true, accept: 'audio/*,.mp3,.m4a,.flac,.wav', hidden: true });
filePick.onchange = () => { if (player.addFiles(filePick.files)) openList(mySongs); filePick.value = ''; };

function openList(l) {
  $('.push', app)?.remove();
  const body = h('div.scroll');
  const el = h('div.layer.push', { 'data-back': 1 }, bg(), body);
  const play = (t, shuffled) => { if (t) { player.start(t, l, shuffled); openPlayer(); } };
  const draw = () => {
    const y = body.scrollTop, favs = l.tracks.filter(t => player.isFav(t)), none = !l.tracks.length;
    const act = (label, ic, fn, off) => h('button.surface.plop', { onclick: fn, disabled: off, 'aria-label': label }, icon(ic), label);
    const heart = h('button.surface.plop', { 'aria-label': 'Play favourites', style: 'color:var(--red)', disabled: !favs.length, onclick: () => play(pick(favs)) }, icon('heart'));
    body.replaceChildren(
      h('button.back.surface.plop', { 'aria-label': 'Back', onclick: () => back() }, icon('left')),
      h('div.pl-cover.tile', coverTile(l)), h('h2', { style: 'font-size:20px;font-weight:600;text-align:center' }, l.name),
      h('div.pl-actions', act('Play', 'play', () => play(l.tracks[0]), none), act('Shuffle', 'shuffle', () => play(pick(l.tracks), true), none), heart),
      ...l.tracks.map((t, i) => h('div.track', { role: 'button', tabindex: 0, onclick: () => play(t), onkeydown: e => { if (e.key === 'Enter' && e.target === e.currentTarget) play(t); } }, h('small', i + 1), h('span.grow.clip', { style: t === player.track ? 'font-weight:600' : '' }, t.title),
        t === player.track ? icon('sound') : null,
        h('button.fav' + (player.isFav(t) ? '.on' : ''), { 'aria-label': 'Favourite', onclick: e => { e.stopPropagation(); player.fav(t); } }, icon('heart')))),
      ...(l.mine ? [h('div', { style: 'text-align:center;padding:22px 10px;display:grid;gap:12px;justify-items:center' }, h('button.gbtn.surface.plop', { style: 'max-width:240px', onclick: () => filePick.click() }, icon('plus'), 'Add your own songs'), h('p.foot.dim', 'MP3, M4A, FLAC or WAV. They stay on this computer, nothing is uploaded, and they are gone when you reload the page.'))] : []));
    body.scrollTop = y;
  };
  app.append(el); draw();
  for (const e of ['track', 'fav', 'library']) on(e, el, draw);
}

/* ---------- full player ---------- */
const sheet = h('div.sheet', { 'aria-hidden': 'true' });
app.append(home, mini, sheet, filePick);
let showLyrics = false, npDraw = () => {};
function openPlayer() { if (!player.track) return; npDraw(); sheet.classList.add('open'); sheet.removeAttribute('aria-hidden'); }
function closePlayer() { sheet.classList.remove('open'); sheet.setAttribute('aria-hidden', 'true'); $('.menu', sheet)?.remove(); }

(function buildPlayer() {
  const artBg = h('img.art', { alt: '' }), art = h('div.np-art'), title = h('h2.clip'), artist = h('div.dim.clip');
  let scrub = false;
  const bar = slider(0, 1000, 1, 0, v => { scrub = true; times(v / 1000 * player.duration); }, 'Song position');
  bar.addEventListener('change', () => { player.seek(bar.value / 1000 * player.duration); scrub = false; });
  const t1 = h('span'), t2 = h('span');
  const times = t => { t1.textContent = mmss(t / player.speed); t2.textContent = '-' + mmss((player.duration - t) / player.speed); };
  const b = (cls, label, ic, fn) => h('button' + cls, { 'aria-label': label, onclick: fn }, icon(ic));
  const swap = (el, ic) => el.replaceChildren(icon(ic));
  const shuf = b('.small.plop', 'Shuffle', 'shuffle', () => menu('Shuffle', 'left:20px', [['off', 'order', 'Off', 'Play in order'], ['shuffle', 'shuffle', 'Shuffle', 'Completely random'], ['smart', 'sparkles', 'Smart shuffle', 'More of what you love, less of what you skip']], 'shuffle'));
  const rep = b('.small.plop', 'Repeat', 'repeat', () => menu('Repeat', 'right:20px', [['off', 'order', 'Off', 'Stop at the end of the playlist'], ['all', 'repeat', 'Repeat all', 'Start the playlist again'], ['one', 'repeat1', 'Repeat one', 'Play this song on loop']], 'repeat'));
  const playB = b('.play.surface.plop', 'Play or pause', 'play', () => player.toggle());
  const favB = b('.surface.plop', 'Favourite', 'heartline', () => fav()), lyrB = b('.surface.plop', 'Lyrics', 'quote', () => { showLyrics = !showLyrics; drawArt(); });
  function menu(name, side, opts, key) {
    const open = $('.menu', sheet); open?.remove(); if (open?.dataset.key === key) return;
    sheet.append(h('div.menu.pop', { 'data-key': key, style: side }, h('h3', name.toUpperCase()), opts.map(([id, ic, t, d]) => h('button' + (prefs[key] === id ? '.on' : ''), { onclick: () => { prefs[key] = id; prefs.save(); $('.menu', sheet)?.remove(); draw(); } }, icon(ic), h('span.grow', h('b', t), h('span.cap.dim', d)), prefs[key] === id && icon('check')))));
  }
  sheet.addEventListener('pointerdown', e => { if (!e.target.closest('.menu, .small')) $('.menu', sheet)?.remove(); });
  function fav() {
    player.fav(player.track); buzz(15); $('.bigheart', art)?.remove();
    const el = h('div.bigheart' + (player.isFav(player.track) ? '' : '.off'), icon('heart')); art.append(el); setTimeout(() => el.remove(), 950);
  }
  let lines = [], active = -1;
  function drawArt() {
    const t = player.track; if (!t) return;
    lyrB.disabled = !t.lyrics; if (!t.lyrics) showLyrics = false;
    lyrB.classList.toggle('ring', showLyrics); active = -1; lines = [];
    if (showLyrics) { lines = t.lyrics.map(([at, text]) => h('button', { onclick: () => player.seek(at + 0.02) }, text || '♪')); art.replaceChildren(h('div.lyrics.scroll.fade', lines)); follow(); return; }
    art.replaceChildren(h('div.np-cover' + (prefs.vinyl ? '.vinyl' : ''), { ondblclick: fav }, t.cover ? h('img', { src: t.cover, alt: '', draggable: 'false' }) : icon('note')));
  }
  function follow() {
    if (!lines.length) return;
    const i = player.track.lyrics.findLastIndex(l => l[0] <= player.el.currentTime + 0.15);
    if (i === active) return; active = i;
    lines.forEach((l, k) => l.classList.toggle('on', k === i));
    const box = lines[0].parentNode; if (lines[i]) box.scrollTop = lines[i].offsetTop - box.clientHeight / 2 + lines[i].offsetHeight / 2;
  }
  function tick() { if (!scrub && player.track) { bar.set(player.duration ? player.el.currentTime / player.duration * 1000 : 0); times(player.el.currentTime); } if (showLyrics) follow(); }
  function draw() {
    const t = player.track; if (!t) return closePlayer();
    title.textContent = t.title; artist.textContent = t.artist || t.list;
    t.cover ? artBg.setAttribute('src', t.cover) : artBg.removeAttribute('src');
    swap(playB, player.playing ? 'pause' : 'play'); swap(favB, player.isFav(t) ? 'heart' : 'heartline'); favB.style.color = player.isFav(t) ? 'var(--red)' : '';
    swap(shuf, prefs.shuffle === 'smart' ? 'sparkles' : 'shuffle'); shuf.classList.toggle('off', prefs.shuffle === 'off');
    swap(rep, prefs.repeat === 'one' ? 'repeat1' : 'repeat'); rep.classList.toggle('off', prefs.repeat === 'off');
    sheet.classList.toggle('playing', player.playing); tick();
  }
  npDraw = () => { draw(); drawArt(); };
  sheet.append(h('div.bg', artBg, h('i'), h('i'), h('i')), h('div.np', b('.np-top', 'Close player', 'down', closePlayer), art, h('div', title, artist), h('div', bar, h('div.np-times', t1, t2)),
    h('div.np-ctl', shuf, b('.plop', 'Previous song', 'prev', () => player.previous()), playB, b('.plop', 'Next song', 'next', () => player.next()), rep),
    h('div.np-sub', b('.surface.plop', 'Stop', 'stop', () => player.stop()), favB, lyrB)));
  on('track', sheet, npDraw); on('state', sheet, draw); on('fav', sheet, draw); on('time', sheet, tick);
  /* drag the player down to close it */
  let y0 = null;
  sheet.addEventListener('pointerdown', e => { y0 = e.target.closest('input, button, .lyrics') ? null : e.clientY; });
  sheet.addEventListener('pointerup', e => { if (y0 != null && e.clientY - y0 > 90) closePlayer(); y0 = null; });
})();

/* ---------- search ---------- */
const fold = s => (s || '').normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
function openSearch() {
  if ($('.search', app)) return;
  const input = h('input', { type: 'text', placeholder: 'Songs, artists, playlists', autocomplete: 'off', spellcheck: 'false', 'aria-label': 'Search' }), out = h('div.scroll', { style: 'flex:1;padding:0 16px 30px' });
  const hit = (img, t, sub, fn) => h('button.hit.row', { onclick: fn }, img ? h('img', { src: img, alt: '' }) : h('span', { style: 'width:44px;display:grid;place-items:center;font-size:24px' }, icon('note')), h('span.grow', h('b.clip', { style: 'display:block;font-weight:600' }, t), h('span.cap.dim', sub)));
  const draw = () => {
    const w = fold(input.value).split(/\s+/).filter(Boolean), ok = s => w.every(x => fold(s).includes(x));
    if (!w.length) return out.replaceChildren(h('div.sub.dim', { style: 'text-align:center;padding-top:40px' }, 'Search songs, artists and playlists'));
    const res = [...playlists.filter(l => ok(l.name)).map(l => hit(l.cover, l.name, `Playlist · ${l.tracks.length} songs`, () => { el.remove(); openList(l); })),
      ...playlists.flatMap(l => l.tracks.filter(t => ok([t.title, t.artist, l.name].join(' '))).map(t => hit(t.cover, t.title, [t.artist, l.name].filter(Boolean).join(' · '), () => { player.start(t, l); el.remove(); })))];
    out.replaceChildren(...(res.length ? res : [h('div.sub.dim', { style: 'text-align:center;padding-top:40px' }, 'Nothing found')]));
  };
  input.oninput = draw;
  const el = h('div.layer.search', { 'data-back': 1 }, bg(), h('div.row', { style: 'gap:12px;padding:0 16px' }, h('div.field.surface.row', icon('search'), input), h('button', { onclick: () => el.remove() }, 'Cancel')), out);
  app.append(el); draw(); input.focus({ preventScroll: true });
}

/* ---------- settings ---------- */
const setSheet = h('div.sheet', { 'aria-hidden': 'true' }); app.append(setSheet);
let openCard = null, setBody;
const closeSettings = () => { setSheet.classList.remove('open'); setSheet.setAttribute('aria-hidden', 'true'); };
function openSettings() { drawSettings(); setSheet.classList.add('open'); setSheet.removeAttribute('aria-hidden'); }
function drawSettings() {
  const y = setBody?.scrollTop || 0;
  const save = redraw => { prefs.save(); player.apply(); applyTheme(); if (redraw) drawSettings(); };
  const cardEl = (id, ic, name, value, body) => h('div.card.surface' + (openCard === id ? '.open' : ''), h('button', { 'aria-expanded': String(openCard === id), onclick: () => { openCard = openCard === id ? null : id; drawSettings(); } }, icon(ic), name, h('span', value), h('i.chev', icon('down'))), openCard === id && h('div.body', body()));
  const chip = (name, sel, fn) => h('button.chip' + (sel ? '.on' : ''), { onclick: () => { fn(); save(true); } }, name);
  const line = (name, control) => h('div.row.sub.bold', { style: 'justify-content:space-between' }, name, control);
  const slide = (name, min, max, step, val, show, fn) => { const v = h('span.dim', { style: 'font-weight:400' }, show(val)); return h('div', line(name, v), slider(min, max, step, val, x => { fn(x); v.textContent = show(x); save(); }, name)); };
  const note = t => h('p.cap.dim', t), x = v => v.toFixed(2) + '×', pc = v => Math.round(v * 100) + ' %';
  const near = (a, b) => Math.abs(a - b) < 0.001;
  const slowed = (s, r) => { prefs.slowed = true; prefs.nightcore = false; prefs.speed = s; prefs.reverb = r; };
  const nc = (s, k) => { prefs.nightcore = true; prefs.slowed = false; prefs.ncSpeed = s; prefs.sparkle = k; };
  const theme = { oled: 'OLED', glass: 'Liquid Glass', image: 'Image' }, names = { White: '#FFFFFF', Pink: '#FF8FC8', Gold: '#FFD166', Mint: '#7BE0B5', Sky: '#7CC8FF', Lilac: '#C3A6FF' };

  setBody = h('div.set.scroll',
    h('header', h('span', { style: 'width:60px' }), h('b', 'Settings'), h('button', { onclick: closeSettings }, 'Done')),
    cardEl('tips', 'help', 'How to use this', '', () => [tipList(), note('The real app has no buttons on the home screen, so everything is a gesture.')]),
    cardEl('themes', 'palette', 'Themes', theme[prefs.theme], () => [
      h('div', Object.entries(theme).map(([id, n]) => h('button.opt', { onclick: () => { prefs.theme = id; save(true); } }, n, prefs.theme === id && icon('check')))),
      prefs.theme === 'glass' && line('Color from cover', toggle('Color from cover', prefs.autoGlass, v => { prefs.autoGlass = v; save(); })),
      prefs.theme === 'glass' && h('div.sw', h('button' + (prefs.tint ? '' : '.on'), { 'aria-label': 'No color', style: 'border:1.5px solid var(--dim)', onclick: () => { prefs.tint = null; save(true); } }), TINTS.slice(0, 6).map(t => h('button' + (prefs.tint === t ? '.on' : ''), { 'aria-label': 'Color ' + t, style: 'background:' + t, onclick: () => { prefs.tint = t; prefs.autoGlass = false; save(true); } }))),
      prefs.theme === 'image' && h('button.gbtn.surface', { onclick: pickPhoto }, 'Choose a picture')]),
    cardEl('eq', 'sliders', 'Equalizer', prefs.eqOn ? prefs.eqName : 'Off', () => {
      const vals = [], inputs = [];
      const cols = EQ_FREQ.map((f, i) => { const v = h('span', (prefs.eq[i] > 0 ? '+' : '') + prefs.eq[i]); vals.push(v); const s = h('input', { type: 'range', min: -12, max: 12, step: 1, orient: 'vertical', 'aria-label': f + ' Hz' }); s.value = prefs.eq[i]; inputs.push(s); s.oninput = () => { prefs.eq = prefs.eq.map((g, k) => k === i ? +s.value : g); prefs.eqName = 'Custom'; v.textContent = (s.value > 0 ? '+' : '') + s.value; save(); }; s.onchange = () => save(true); return h('div', v, s, h('span', f >= 1000 ? f / 1000 + 'k' : f)); });
      return [line('Equalizer', toggle('Equalizer', prefs.eqOn, v => { prefs.eqOn = v; save(true); })), h('div.chips', Object.entries(EQ_PRESETS).map(([n, g]) => chip(n, prefs.eqName === n, () => { prefs.eq = [...g]; prefs.eqName = n; prefs.eqOn = true; }))), h('div.eq', cols)];
    }),
    cardEl('slowed', 'slow', 'Slowed + reverb', prefs.slowed ? x(prefs.speed) : 'Off', () => [line('On', toggle('Slowed + reverb', prefs.slowed, v => { prefs.slowed = v; if (v) prefs.nightcore = false; save(true); })),
      h('div.chips', chip('Slowed', prefs.slowed && near(prefs.speed, 0.85) && prefs.reverb < 0.01, () => slowed(0.85, 0)), chip('Slowed + reverb', prefs.slowed && near(prefs.speed, 0.85) && near(prefs.reverb, 0.5), () => slowed(0.85, 0.5)), chip('Sped up', prefs.slowed && near(prefs.speed, 1.2), () => slowed(1.2, 0))),
      slide('Speed', 0.7, 1.25, 0.01, prefs.speed, x, v => { prefs.speed = v; }), slide('Reverb', 0, 1, 0.01, prefs.reverb, pc, v => { prefs.reverb = v; })]),
    cardEl('nc', 'fast', 'Nightcore', prefs.nightcore ? x(prefs.ncSpeed) : 'Off', () => [line('On', toggle('Nightcore', prefs.nightcore, v => { prefs.nightcore = v; if (v) prefs.slowed = false; save(true); })),
      h('div.chips', [['Light', 1.15, 0.3], ['Classic', 1.3, 0.5], ['Extreme', 1.45, 0.8]].map(([n, s, k]) => chip(n, prefs.nightcore && near(prefs.ncSpeed, s) && near(prefs.sparkle, k), () => nc(s, k)))),
      slide('Speed', 1.1, 1.5, 0.01, prefs.ncSpeed, x, v => { prefs.ncSpeed = v; }), slide('Sparkle', 0, 1, 0.01, prefs.sparkle, pc, v => { prefs.sparkle = v; })]),
    cardEl('sleep', 'moon', 'Sleep timer', player.sleepEnd ? 'End of song' : player.sleepAt ? Math.ceil((player.sleepAt - Date.now()) / 60000) + ' min' : 'Off', () => [h('div.chips', [5, 15, 30, 45, 60].map(m => chip(m + ' min', false, () => player.sleep(m))), chip('End of song', player.sleepEnd, () => player.sleep('song')), chip('Off', !player.sleepAt && !player.sleepEnd, () => player.sleep(0))), note('The music fades out over the last 10 seconds, then pauses.')]),
    cardEl('8d', 'phones', '8D audio', prefs.eightD ? 'On' : 'Off', () => [line('On', toggle('8D audio', prefs.eightD, v => { prefs.eightD = v; save(true); })), slide('One circle every', 3, 20, 1, prefs.eightPeriod, v => v + ' s', v => { prefs.eightPeriod = v; }), note('The music slowly travels around your head. Best with headphones, and great with Slowed + reverb.')]),
    cardEl('vinyl', 'record', 'Vinyl mode', prefs.vinyl ? 'On' : 'Off', () => [line('On', toggle('Vinyl mode', prefs.vinyl, v => { prefs.vinyl = v; save(true); })), note('In the player, the cover becomes a record that spins while the music plays and stops when you pause.')]),
    cardEl('titles', 'text', 'Games titles', Object.keys(names).find(n => names[n] === prefs.titleColor) || '', () => [h('div.serif', { style: `font-size:26px;text-align:center;color:${prefs.titleColor}` }, 'have fun!!!'), h('div.chips', Object.entries(names).map(([n, c]) => chip(n, prefs.titleColor === c, () => { prefs.titleColor = c; })))]),
    cardEl('more', 'lock', 'Only in the real app', '', () => [note('Sync with the iPad and Quest, Crossfade, Volume leveling, Volume boost, Stereo width, Vocals & instrumental, Song formatter, MP4 videos and animated covers.')]),
    h('div.dim', { style: 'text-align:center;font-size:11px;padding:6px 0 14px' }, `RSMP3 ${VERSION} · web preview`));
  setSheet.replaceChildren(bg(), setBody); setBody.scrollTop = y;
}
on('sleep', setSheet, () => setSheet.classList.contains('open') && drawSettings());
function pickPhoto() {
  const f = h('input', { type: 'file', accept: 'image/*' });
  f.onchange = () => { if (f.files[0]) app.style.setProperty('--photo', `url("${URL.createObjectURL(f.files[0])}")`); };
  f.click();
}

/* ---------- stats ---------- */
const dur = s => s >= 3600 ? `${Math.floor(s / 3600)} h ${Math.floor(s % 3600 / 60)} min` : s >= 60 ? `${Math.floor(s / 60)} min` : `${Math.floor(s)} s`;
const topSongs = () => Object.entries(stats.songs).map(([id, s]) => ({ id, ...s })).filter(s => s.seconds > 0).sort((a, b) => b.plays - a.plays || b.seconds - a.seconds);
const coverOf = s => playlists.find(l => l.name === s.list)?.cover;
function songRow(s, i) { return h('div.row', { style: 'gap:12px;padding:7px 0' }, h('b.dim', { style: 'width:18px' }, i + 1), coverOf(s) ? h('img', { src: coverOf(s), alt: '', style: 'width:40px;height:40px;border-radius:8px' }) : icon('note'), h('div.grow', h('div.clip.bold.sub', s.title), h('div.cap.dim.clip', s.artist || s.list)), h('b.sub', s.plays + '×')); }
function openStats() {
  const top = topSongs(), total = Object.values(stats.daily).reduce((a, b) => a + b, 0), plays = top.reduce((a, s) => a + s.plays, 0);
  let streak = 0; for (let d = new Date(); (stats.daily[dayKey(d)] || 0) > 0; d = new Date(d - 864e5)) streak++;
  const days = Array.from({ length: 7 }, (_, i) => { const d = new Date(Date.now() - (6 - i) * 864e5); return [d.toLocaleDateString('en', { weekday: 'short' }), stats.daily[dayKey(d)] || 0]; }), max = Math.max(1, ...days.map(d => d[1]));
  const tile = (n, v) => h('div.stat.surface', h('span.cap.dim', n), h('b', v));
  app.append(h('div.layer.page.fade', { 'data-back': 1 }, bg(), h('div.scroll',
    h('div.row', { style: 'gap:14px' }, h('button.back.surface.plop', { 'aria-label': 'Back', onclick: () => back() }, icon('left')), h('div', h('h2', { style: 'font-size:22px' }, 'Your stats'), h('div.cap.dim', 'Since ' + new Date(stats.since).toLocaleDateString('en', { day: 'numeric', month: 'short', year: 'numeric' })))),
    h('div.tiles', tile('Listening time', dur(total)), tile('Plays', plays), tile('Songs played', top.length), tile('Day streak', streak)),
    h('div.panel.surface', h('h3', 'Last 7 days'), h('div.bars', days.map(([n, s]) => h('div', s >= 60 ? Math.floor(s / 60) + 'm' : '', h('i', { style: `height:${Math.max(4, 90 * s / max)}px` }), n)))),
    h('div.panel.surface', h('h3', 'Most listened'), top.length ? top.slice(0, 10).map(songRow) : h('div.sub.dim', 'Play some music first.')))));
}

/* ---------- Wrapped ---------- */
function openWrapped() {
  const top = topSongs(), mins = Math.floor(Object.entries(stats.daily).filter(([d]) => d.startsWith(dayKey().slice(0, 7))).reduce((a, [, s]) => a + s, 0) / 60), hour = new Date().getHours();
  const month = new Date().toLocaleDateString('en', { month: 'long' });
  const who = top.length && top[0].plays >= 3 ? ['🔁', 'The Loyalist', `You found your song and you stayed. ${top[0].plays} times.`] : hour < 5 || hour >= 22 ? ['🦉', 'The Night Owl', 'Your music sounds best when everyone else is asleep.'] : hour < 10 ? ['🌅', 'The Early Riser', 'You start your days with a soundtrack.'] : hour >= 17 ? ['🌇', 'Golden Hour', 'Evenings are when your music comes alive.'] : ['☁️', 'The Daydreamer', 'Your days run on music.'];
  const big = (t, s = 34) => h('div.serif.pop', { style: `font-size:${s}px;line-height:1.15` }, t);
  const slides = [['#3b0f2e', () => [h('div', { style: 'font-size:60px' }, '❤️'), big(`your ${month}, wrapped.`)]]];
  if (!top.length) slides.push(['#1d1d3f', () => [big('nothing to wrap yet.'), h('div.dim', 'Play a few songs and come back.')]]);
  else {
    slides.push(['#0f2f4a', () => [h('div.dim', 'you listened for'), h('div.huge.pop', mins || '<1'), big(mins === 1 ? 'minute' : 'minutes', 28)]]);
    slides.push(['#4a1f10', () => [h('div.dim', 'your top song'), coverOf(top[0]) && h('img.pop', { src: coverOf(top[0]), alt: '', style: 'width:210px;border-radius:22px' }), big(top[0].title, 30), h('div.dim', `${top[0].plays} plays`)]]);
    if (top.length >= 3) slides.push(['#123a2a', () => [big('your top songs', 28), h('div', { style: 'width:100%;text-align:left' }, top.slice(0, 5).map(songRow))]]);
    slides.push(['#2f1a52', () => [h('div.dim', "this month you're"), h('div.pop', { style: 'font-size:80px' }, who[0]), big(who[1]), h('div.dim', who[2])]]);
  }
  let i = 0, timer;
  const prog = h('div.prog'), slide = h('div.slide'), el = h('div.layer.wrap.fade', { 'data-back': 1 }, prog, slide, h('button.close', { 'aria-label': 'Close', onclick: e => { e.stopPropagation(); clearTimeout(timer); el.remove(); } }, icon('x')));
  const show = () => {
    clearTimeout(timer); if (i >= slides.length) return el.remove();
    el.style.background = `linear-gradient(${slides[i][0]}, #050507)`; slide.replaceChildren(...slides[i][1]().filter(Boolean));
    prog.replaceChildren(...slides.map((_, k) => h('i' + (k < i ? '.done' : k === i ? '.now' : '')))); timer = setTimeout(() => { if (el.isConnected) { i++; show(); } }, 6500);
  };
  el.onclick = e => { const r = el.getBoundingClientRect(); i = e.clientX - r.left < r.width * 0.3 ? Math.max(0, i - 1) : i + 1; show(); };
  app.append(el); show();
}

/* ---------- games screen ---------- */
let funView = null, game = null;
async function startFun() {
  if (funView || $('.knock', app)) return;
  closeAll();
  const top = h('div.lid.t'), bot = h('div.lid.b'), dim = h('div', { style: 'position:absolute;inset:0;background:#000;opacity:0' }), k = h('div.layer.knock', dim, top, bot);
  app.append(k);
  const lids = (v, d, blur, s, ease) => { for (const [el, sign] of [[top, -1], [bot, 1]]) { el.style.transition = `transform ${s}s ${ease}`; el.style.transform = `translateY(${sign * (1 - v) * 100}%)`; } dim.style.transition = `opacity ${s}s ${ease}`; dim.style.opacity = d; if (blur != null) { home.style.transition = `filter ${s}s`; home.style.filter = blur ? `blur(${blur}px)` : ''; } };
  lids(0, 0, 0, 0, 'linear'); await wait(0.03);
  lids(0.6, 0.35, 6, 0.8, 'ease-in'); await wait(0.85);
  lids(0.25, 0.15, null, 0.4, 'ease-out'); await wait(0.45);
  lids(0.85, 0.55, 12, 0.5, 'ease-in'); await wait(0.55);
  lids(0.55, 0.4, null, 0.35, 'ease-out'); await wait(0.4);
  lids(1.1, 1, 20, 1, 'ease-in'); await wait(1.15);
  openHub(); home.style.filter = ''; hearts(k); await wait(0.8);
  const text = h('span', 'have fun!!!'); k.append(h('div.fun', text)); await wait(0.05);
  text.classList.add('in'); await wait(2.3); text.style.opacity = 0; await wait(0.7);
  k.style.pointerEvents = 'none'; lids(-0.3, 0, null, 1.2, 'ease-in-out'); await wait(1.4); k.remove();
}
function hearts(root) {
  const colors = ['#ff375f', '#ff453a', '#ff9f0a', '#ffd60a', '#63e6be', '#64d2ff', '#0a84ff', '#bf5af2'], W = app.clientWidth, H = app.clientHeight, path = new Path2D('M12 21C6 16.500 2.500 13 2.500 8.800A5.200 5.200 0 0 1 7.700 3.500c1.800 0 3.300.9 4.300 2.300 1-1.400 2.500-2.300 4.300-2.300a5.200 5.200 0 0 1 5.200 5.300C21.500 13 18 16.500 12 21z');
  const ps = Array.from({ length: 160 }, (_, i) => { const a = rnd(15, 80) * Math.PI / 180, v = rnd(650, 1400), s = i % 2; return { x: s * W, vx: Math.cos(a) * v * (s ? -1 : 1) * 0.8, vy: -Math.sin(a) * v, r: rnd(-0.6, 0.6), sp: rnd(-6, 6), z: rnd(9, 18) / 24, d: rnd(0, 0.7), c: pick(colors) }; });
  let t0;
  board(root, (g, w, ht, dt, now) => { t0 ??= now; for (const p of ps) { const t = now - t0 - p.d; if (t < 0) continue; g.globalAlpha = clamp(3.6 - t, 0, 1); g.save(); g.translate(p.x + p.vx * t, H + 10 + p.vy * t + 450 * t * t); g.rotate(p.r + p.sp * t); g.scale(p.z, p.z); g.translate(-12, -12); g.fillStyle = p.c; g.fill(path); g.restore(); } }).style.pointerEvents = 'none';
}
function openHub() {
  if (funView) return;
  const tile = (box, name, fn, opts = {}) => h('button.gt.plop' + (opts.locked ? '.locked' : ''), { onclick: fn, 'aria-label': opts.label || name }, h('div.box.surface', box, opts.dot && h('i.dot'), opts.locked && h('i.lock', icon('lock'))), name && h('span', name.toLowerCase(), opts.coin && coin(12)));
  const locked = () => toast('That one is only in the real app');
  const grid = (...kids) => h('div.ggrid', ...kids);
  const games = (ids, more, paid) => grid(ids.map(id => tile(GAMES[id][2](), GAMES[id][0], () => openGame(id), { coin: paid })), more.map(([e, n]) => tile(e ? h('span.em', { style: 'font-size:40px' }, e) : coin(44), n, locked, { locked: true })));
  const sec = (a, b) => h('div.sec', h('span.serif', a), b && h('span.serif.cap.dim', b));
  const appTile = (box, n, fn, o) => tile(h('div', { style: 'display:grid;justify-items:center' }, box, h('small', n)), '', fn, { ...o, label: n });
  const pill = h('button.pill.surface.plop', { onclick: () => openGame('wallet'), 'aria-label': 'Wallet' }), apps = h('div');
  const draw = () => { pill.replaceChildren(`${eco.rank[2]} ${eco.progress().level}`, h('hr'), amount(eco.balance, 15)); apps.replaceChildren(grid(appTile(coin(42), 'Wallet', () => openGame('wallet'), { dot: eco.daily > 0 }), ...ONLY_IN_APP.apps.map(([e, n]) => appTile(h('span.em', e), n, locked, { locked: true })))); };
  funView = h('div.layer.fun-view.fade', { 'data-back': 1 }, bg(), h('div.layer.hub', h('div.ghead', h('button.back.surface.plop', { 'aria-label': 'Back', onclick: () => back() }, icon('left')), pill),
    h('div.scroll', sec('🎰 casino', 'bet your coins'), games(['slots', 'blackjack', 'coin', 'mines', 'crash', 'double'], ONLY_IN_APP.casino, true), sec('🕹️ skill', 'play to earn coins'), games(['flappy', 'stack', 'snake', 'g2048'], ONLY_IN_APP.skill, true), sec('🎈 just for fun', 'no coins, just fun'), games(['eight', 'ttt'], ONLY_IN_APP.fun), sec('apps'), apps)));
  app.append(funView); draw(); on('coins', funView, draw);
}
function openGame(id) {
  closeGame();
  const root = h('div.layer.game.fade', bg(), h('div.ghead', h('button.back.surface.plop', { 'aria-label': 'Back', onclick: () => back() }, icon('left')), id === 'wallet' && h('b', 'Wallet'), id === 'wallet' && h('span', { style: 'width:44px' })));
  if (id === 'flappy' || id === 'stack') root.classList.add('full');
  funView.append(root); gameRoot = root; document.activeElement?.blur?.();
  game = { root, ...(id === 'wallet' ? wallet(root) : GAMES[id][1](root)) };
}
function closeGame() { if (!game) return; game.end?.(); game.root.remove(); game = null; }

/* ---------- going back, keyboard ---------- */
function back() {
  if ($('.knock', app) || $('.welcome', app)) return false;
  if ($('.tips', app)) { closeTips(); return true; }
  if ($('.menu', sheet)) { $('.menu', sheet).remove(); return true; }
  if (setSheet.classList.contains('open')) { closeSettings(); return true; }
  if (sheet.classList.contains('open')) { closePlayer(); return true; }
  if (game) { closeGame(); return true; }
  const el = [...app.querySelectorAll('[data-back]')].pop();
  if (!el) return false;
  if (el === funView) funView = null;
  if (el.classList.contains('push')) { el.classList.add('out'); el.removeAttribute('data-back'); setTimeout(() => el.remove(), 300); } else el.remove();
  return true;
}
function closeAll() { let n = 0; while (n++ < 12 && back()); }

addEventListener('keydown', e => {
  const typing = e.target.matches?.('input[type=text]');
  held.add(e.key);
  if (e.key === 'Escape') { back(); return e.preventDefault(); }
  if (typing || e.ctrlKey || e.metaKey || e.altKey || $('.knock', app) || $('.welcome', app)) return;
  const covered = sheet.classList.contains('open') || setSheet.classList.contains('open');
  const focused = e.target.closest?.('button, [role=button], input') && (e.key === ' ' || e.key === 'Enter' || (e.target.matches('input') && e.key.startsWith('Arrow')));
  if (game && !covered && !(focused && game.root.contains(e.target) && e.key === 'Enter')) { if (game.key?.(e)) return e.preventDefault(); if (e.key.startsWith('Arrow')) return; }
  if (focused || (gravity && e.key.startsWith('Arrow'))) return;
  const go = {
    ' ': () => player.track ? player.toggle() : player.start(playlists[0].tracks[0], playlists[0]), ArrowRight: () => player.next(), ArrowLeft: () => player.previous(),
    ArrowUp: () => setVolume(prefs.volume + 0.05), ArrowDown: () => setVolume(prefs.volume - 0.05),
    s: () => { if (!funView) openSettings(); }, f: () => { closeAll(); openSearch(); }, g: () => startFun(), p: openPlayer, l: () => { if (player.track) player.fav(player.track); }
  }[e.key.length === 1 ? e.key.toLowerCase() : e.key];
  if (go) { e.preventDefault(); if (!e.repeat || e.key.startsWith('Arrow')) go(); }
});
addEventListener('keyup', e => held.delete(e.key));
addEventListener('blur', () => held.clear());
document.addEventListener('contextmenu', e => { if (app.contains(e.target) && !e.target.matches('input')) e.preventDefault(); });

/* drop songs anywhere on the page */
addEventListener('dragover', e => e.preventDefault());
addEventListener('drop', e => { e.preventDefault(); if (e.dataTransfer.files.length && player.addFiles(e.dataTransfer.files)) { closeAll(); openList(mySongs); } });

/* ---------- the guide next to the phone ---------- */
const clearHome = fn => () => { closeTips(); closeAll(); fn(); };
const TRY = [
  ['Play some music', 'Click a cover, then a song', () => openList(playlists[0])],
  ['Find the hidden games', 'Click 3 times on an empty spot', () => startFun()],
  ['Open settings', 'Drag to the right (or shake the real phone)', openSettings],
  ['Search', 'Drag the home screen down', () => { if (ghost) toggleGhost(); setGravity(false); openSearch(); }],
  ['See your stats', 'Hold the mouse for 3 seconds', openStats],
  ['Turn on gravity', 'Click 5 times fast, then throw the covers', () => setGravity(!gravity)],
  ['Go ghost', 'Double-tap with 3 fingers on the real phone', toggleGhost],
  ['Your month, wrapped', 'Click the glowing heart', openWrapped]
];
const TOUCH = matchMedia('(pointer: coarse)').matches;
if (TOUCH) TRY.forEach(t => { t[1] = t[1].replace('Click', 'Tap').replace('Drag', 'Swipe').replace('the mouse', 'your finger').replace(' on the real phone', ''); });
const tipList = () => h('ul', { style: 'list-style:none;padding:0' }, TRY.map(([name, how, fn]) => h('li', h('button.try', { onclick: clearHome(fn) }, h('span', { style: 'color:#fff' }, h('b', name), h('span', how)), h('em', 'show me')))));
function closeTips() { $('.tips', app)?.remove(); prefs.seenTips = true; prefs.save(); }

let volSlider;
function setVolume(v) { prefs.volume = clamp(v, 0, 1); prefs.save(); player.apply(); volSlider.set(prefs.volume); }
$('#guide').append(h('h1', 'RSMP3 preview'), h('p', 'A quiet music player with a secret. The home screen has no buttons, so here is what you can do with the mouse.'), tipList());
volSlider = slider(0, 1, 0.01, prefs.volume, v => { prefs.volume = v; prefs.save(); player.apply(); }, 'Volume');
$('#desk').append(h('h2', 'Volume'), h('div.vol', icon('sound'), volSlider), h('h2', 'Keyboard'),
  h('dl', [['Space', 'play or pause'], ['← →', 'previous, next song'], ['↑ ↓', 'volume'], ['Esc', 'go back'], ['S', 'settings'], ['F', 'search'], ['G', 'games']].flatMap(([k, t]) => [h('dt', h('kbd', k)), h('dd', { style: 'margin:0' }, t)])),
  h('p', { style: 'margin-top:12px' }, 'Games use the arrow keys and space.'),
  h('h2', 'Your own songs'), h('p', 'Drop MP3s anywhere on this page. They stay on your computer.'), h('button.plain-btn', { onclick: () => filePick.click() }, 'Choose songs'));

const tick = () => { const d = new Date(); $('#clock').textContent = d.getHours() + ':' + String(d.getMinutes()).padStart(2, '0'); };
tick(); setInterval(tick, 5000);

/* ---------- start ---------- */
function greeting() {
  const gone = prefs.lastOpen && Date.now() - prefs.lastOpen > 3 * 864e5, d = new Date(), hr = d.getHours();
  prefs.lastOpen = Date.now(); prefs.save();
  return gone ? 'missed you.' : hr >= 5 && hr < 11 ? 'good morning.' : hr >= 11 && hr < 17 ? 'welcome back.' : hr >= 17 && hr < 22 ? (d.getDay() === 5 ? 'happy friday.' : 'good evening.') : hr >= 22 || hr < 2 ? 'good night.' : 'late again?';
}
applyTheme(); drawHome(); drawMini();
(async () => {
  const w = h('div.layer.welcome', h('span', greeting())); home.style.filter = 'blur(24px)'; app.append(w);
  await wait(2.9); w.style.opacity = 0; home.style.filter = ''; await wait(0.7); w.remove();
  if (!prefs.seenTips && matchMedia('(max-width: 760px)').matches) app.append(h('div.tips.scroll.pop', h('b', { style: 'font-size:20px' }, 'No buttons, just gestures'), tipList(), h('button.gbtn', { style: 'background:rgba(255,255,255,.16)', onclick: closeTips }, 'Got it')));
})();
addEventListener('pagehide', () => { stats.save(); eco.s.save(); });
