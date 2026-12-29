'use strict';
/* The library in memory and the audio engine: two decks → crossfade → EQ → limiter → volume. */

const FAVS = '::favs';
const lib = {
  root: null, playlists: [], tracks: {},
  set(data) {
    // a song that was deleted while it plays keeps its title
    if (player.path && !data.tracks[player.path] && this.tracks[player.path]) data.tracks[player.path] = this.tracks[player.path];
    Object.assign(this, data);
    emit('library');
  },
  /** A song got a new name or folder: everything that points at it follows. */
  moved(from, to) {
    const swap = p => p === from ? to : p;
    if (this.tracks[from]) { this.tracks[to] = { ...this.tracks[from], path: to }; delete this.tracks[from]; }
    for (const l of this.playlists) l.tracks = l.tracks.map(swap);
    prefs.favs = prefs.favs.map(swap); prefs.save();
    player.order = player.order.map(swap); player.path = swap(player.path);
    if (player.ready) player.ready.path = swap(player.ready.path);
    player.remember(); emit('library');
  },
  list(id) {
    if (id === FAVS) return { id, name: 'favourites', fav: true, cover: null, tracks: prefs.favs.filter(p => this.tracks[p]) };
    return this.playlists.find(l => l.id === id);
  }
};
const fileURL = p => 'file?p=' + encodeURIComponent(p);
/** The picture inside the song. mtime makes a changed cover load again. */
const coverURL = t => t?.hasCover ? `cover?p=${encodeURIComponent(t.path)}&v=${t.mtime}` : null;
/** Like on the iPhone: only the picture in the playlist's folder, never a song's cover. */
const listCover = l => l.cover ? fileURL(l.cover) : null;
const trackCover = t => {
  if (!t) return null;
  const l = lib.playlists.find(x => x.tracks.includes(t.path));
  return coverURL(t) || (l?.cover ? fileURL(l.cover) : null);
};

const EQ_FREQ = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
const EQ_PRESETS = {
  'Flat': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 'Bass Boost': [6, 5, 4, 2, 0, 0, 0, 0, 0, 0], 'Bass Reducer': [-6, -5, -4, -2, 0, 0, 0, 0, 0, 0],
  'Treble Boost': [0, 0, 0, 0, 0, 1, 2, 4, 5, 6], 'Clean Voice': [-4, -3, -1, 0, 2, 3, 4, 3, 1, 0], 'Hip-Hop': [5, 4, 2, 2, -1, -1, 1, 0, 1, 2],
  'Pop': [-1, 0, 2, 3, 3, 2, 1, 0, -1, -1], 'Rock': [4, 3, 2, 0, -1, -1, 1, 3, 4, 4], 'Electronic': [5, 4, 1, 0, -2, 1, 1, 2, 4, 5],
  'Acoustic': [2, 2, 2, 1, 1, 1, 2, 3, 2, 1], 'Late Night': [3, 3, 1, 0, -1, 0, 1, 1, 2, 2], 'Lana': [2, 3, 3, 2, 0, -1, 1, -1, 2, 4], 'Juice': [6, 5, 3, 0, -2, -1, 1, 3, 2, 1]
};
const shuffled = a => { a = [...a]; for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };

const player = {
  decks: [0, 1].map(() => ({ el: new Audio(), gain: null, url: null, stop: 0 })),
  cur: 0, path: null, listId: null, order: [], pos: 0, token: 0, prep: 0, ready: null, preparing: false, wanted: false, fx: null, ears: null,

  get deck() { return this.decks[this.cur]; },
  get other() { return this.decks[this.cur ^ 1]; },
  get track() { return this.path ? lib.tracks[this.path] || null : null; },
  get playing() { return !!this.path && this.wanted; },
  get time() { return this.deck.el.currentTime || 0; },
  get duration() { const d = this.deck.el.duration; return Number.isFinite(d) ? d : this.track?.seconds || 0; },

  setup() {
    if (this.fx) { if (this.fx.ctx.state !== 'running') this.fx.ctx.resume(); return; }
    const ctx = new AudioContext();
    const mix = ctx.createGain(), pre = ctx.createGain(), limit = ctx.createDynamicsCompressor(), out = ctx.createGain();
    const eq = EQ_FREQ.map((f, i) => {
      const b = ctx.createBiquadFilter();
      b.type = i === 0 ? 'lowshelf' : i === 9 ? 'highshelf' : 'peaking';
      b.frequency.value = f; b.Q.value = 1.1;
      return b;
    });
    for (const d of this.decks) { d.gain = ctx.createGain(); ctx.createMediaElementSource(d.el).connect(d.gain).connect(mix); }
    let node = mix;
    for (const x of [pre, ...eq, limit, out]) { node.connect(x); node = x; }
    out.connect(ctx.destination);
    // the Clawd theme listens here, before EQ and volume
    this.ears = ctx.createAnalyser(); this.ears.fftSize = 1024; this.ears.smoothingTimeConstant = 0.3; this.ears.minDecibels = -60; this.ears.maxDecibels = -5;
    mix.connect(this.ears);
    limit.threshold.value = -1.5; limit.knee.value = 0; limit.ratio.value = 20; limit.attack.value = 0.003; limit.release.value = 0.15;
    this.fx = { ctx, eq, pre, out };
    this.apply();
  },
  /** Push EQ and volume into the audio chain. */
  apply() {
    if (!this.fx) return;
    const { ctx, eq, pre, out } = this.fx, set = (p, v) => p.setTargetAtTime(v, ctx.currentTime, 0.03);
    eq.forEach((b, i) => set(b.gain, prefs.eqOn ? prefs.eq[i] : 0));
    set(pre.gain, 10 ** (-(prefs.eqOn ? Math.max(0, ...prefs.eq) : 0) * 0.6 / 20));
    set(out.gain, prefs.muted ? 0 : prefs.volume ** 1.6);
  },

  /* ---------- decks ---------- */
  async blob(path) {
    const r = await fetch(fileURL(path));
    if (!r.ok) throw new Error('missing');
    return URL.createObjectURL(await r.blob());
  },
  fill(d, url) { this.clear(d); d.url = url; d.el.src = url; },
  clear(d) {
    clearTimeout(d.stop); d.stop = 0;
    d.el.pause();
    if (d.url) { d.el.removeAttribute('src'); d.el.load(); URL.revokeObjectURL(d.url); d.url = null; }
  },
  level(d, v) { const g = d.gain?.gain; if (g) { g.cancelScheduledValues(0); g.setValueAtTime(v, this.fx.ctx.currentTime); } },
  /** Forget the prepared next song, and cut a running crossfade short. */
  settle() {
    this.prep++; this.ready = null; this.preparing = false;
    this.clear(this.other); this.level(this.deck, 1);
  },

  /* ---------- choosing songs ---------- */
  start(path, listId, shuffle) {
    if (shuffle != null) { prefs.shuffle = shuffle; prefs.save(); }
    this.listId = listId;
    const all = lib.list(listId)?.tracks || [path];
    path ??= shuffle ? all[Math.floor(Math.random() * all.length)] : all[0];
    this.sort(all, path);
    this.load(path, true);
  },
  sort(all, first) {
    this.order = prefs.shuffle ? [first, ...shuffled(all.filter(p => p !== first))] : [...all];
    this.pos = Math.max(0, this.order.indexOf(first));
  },
  async load(path, play, at = 0) {
    const my = ++this.token;
    this.setup(); this.settle(); this.clear(this.deck);
    this.path = path; this.wanted = play;
    this.changed();
    try {
      const url = await this.blob(path);
      if (my !== this.token) return URL.revokeObjectURL(url);
      this.fill(this.deck, url); this.level(this.deck, 1);
      if (at) this.deck.el.currentTime = at;
      if (this.wanted) await this.deck.el.play();
    } catch (e) {
      if (my !== this.token || e.name === 'AbortError') return;
      this.wanted = false; emit('state');
      toast("This song can't be played");
    }
  },
  /** The next song's place in the order, or -1 at the end. */
  after() {
    for (let i = 1; i <= this.order.length; i++) {
      const p = this.pos + i;
      if (p >= this.order.length && prefs.repeat === 'off') return -1;
      if (lib.tracks[this.order[p % this.order.length]]) return p % this.order.length;
    }
    return -1;
  },
  async prepare() {
    if (this.ready || this.preparing || this.other.stop) return;
    const pos = this.after();
    if (pos < 0) return;
    this.preparing = true;
    const my = ++this.prep, path = this.order[pos];
    try {
      const url = await this.blob(path);
      if (my !== this.prep) return URL.revokeObjectURL(url);
      this.fill(this.other, url);
      this.ready = { pos, path };
    } catch { /* next() deals with it when the time comes */ }
  },
  /** Change over to the prepared song, blending for `fade` seconds. */
  swap(fade) {
    const old = this.deck, { pos, path } = this.ready;
    this.ready = null; this.preparing = false; this.token++;
    this.cur ^= 1; this.pos = pos; this.path = path; this.wanted = true;
    const now = this.deck;
    if (fade > 0.1) {
      const t = this.fx.ctx.currentTime, n = 64, up = new Float32Array(n), down = new Float32Array(n), from = prefs.fadeStart;
      for (let i = 0; i < n; i++) {
        const x = i / (n - 1);
        up[i] = from + (1 - from) * (prefs.fadeSmooth ? Math.sin(x * Math.PI / 2) : x);
        down[i] = prefs.fadeSmooth ? Math.cos(x * Math.PI / 2) : 1 - x;
      }
      for (const [d, curve] of [[now, up], [old, down]]) { d.gain.gain.cancelScheduledValues(0); d.gain.gain.setValueCurveAtTime(curve, t, fade); }
      old.stop = setTimeout(() => this.clear(old), fade * 1000 + 80);
    } else { this.level(now, 1); this.clear(old); }
    now.el.play().catch(() => this.next(true));
    this.changed();
  },
  next(auto) {
    if (!this.path) return;
    const pos = this.after();
    if (pos < 0) { if (auto) { this.wanted = false; this.deck.el.currentTime = 0; } else toast('That was the last song'); return emit('state'); }
    if (this.ready?.pos === pos) return this.swap(0);
    this.pos = pos; this.load(this.order[pos], true);
  },
  previous() {
    if (!this.path) return;
    if (this.time > 3 || !this.order.length) return this.seek(0);
    for (let i = 1; i <= this.order.length; i++) {
      const p = (this.pos - i + this.order.length) % this.order.length;
      if (lib.tracks[this.order[p]]) { this.pos = p; return this.load(this.order[p], true); }
    }
  },

  /* ---------- buttons ---------- */
  play() { if (!this.path) return; this.setup(); this.wanted = true; if (this.deck.url) this.deck.el.play().catch(() => {}); emit('state'); },
  pause() { this.wanted = false; if (this.other.stop) this.settle(); this.deck.el.pause(); emit('state'); },
  toggle() { this.playing ? this.pause() : this.play(); },
  seek(t) { if (this.deck.url && this.duration) { this.deck.el.currentTime = clamp(t, 0, Math.max(0, this.duration - 0.2)); emit('time'); } },
  volume(v) { prefs.volume = clamp(v, 0, 1); prefs.muted = false; prefs.save(); this.apply(); emit('volume'); },
  mute() { prefs.muted = !prefs.muted; prefs.save(); this.apply(); emit('volume'); },
  shuffle() {
    prefs.shuffle = !prefs.shuffle; prefs.save();
    if (this.path) { this.sort(lib.list(this.listId)?.tracks || this.order, this.path); this.settle(); }
    emit('state');
  },
  repeat() { prefs.repeat = { all: 'one', one: 'off', off: 'all' }[prefs.repeat]; prefs.save(); if (!this.other.stop) this.settle(); emit('state'); },
  isFav: p => prefs.favs.includes(p),
  fav(p) { prefs.favs = this.isFav(p) ? prefs.favs.filter(x => x !== p) : [...prefs.favs, p]; prefs.save(); emit('fav'); },

  /* ---------- telling the rest ---------- */
  changed() {
    const t = this.track;
    if (t) {
      navigator.mediaSession.metadata = new MediaMetadata({ title: t.title, artist: t.artist, album: t.album });
      const src = trackCover(t), path = this.path;
      // Windows' media panel only takes data links
      if (src) fetch(src).then(r => r.ok ? r.blob() : null).then(b => { if (!b) return; const f = new FileReader(); f.onload = () => { if (this.path === path) navigator.mediaSession.metadata = new MediaMetadata({ title: t.title, artist: t.artist, album: t.album, artwork: [{ src: f.result }] }); }; f.readAsDataURL(b); }).catch(() => {});
    }
    this.remember(); emit('track'); emit('state');
  },
  remember() { if (this.path) { prefs.resume = { path: this.path, listId: this.listId, at: this.time }; prefs.save(); } },
  resume() {
    const r = prefs.resume;
    if (!r || this.path || !lib.tracks[r.path]) return;
    this.listId = r.listId;
    this.sort(lib.list(r.listId)?.tracks || [r.path], r.path);
    this.load(r.path, false, r.at);
  },
  tick() {
    if (!this.playing || this.deck.el.paused || !Number.isFinite(this.deck.el.duration)) return;
    const d = this.deck.el.duration, left = d - this.time;
    if (prefs.repeat === 'one') return;
    const fade = prefs.fade >= 1 ? Math.min(prefs.fade, d / 2) : 0;
    if (left < fade + 12) this.prepare();
    if (fade && left <= fade && this.ready) this.swap(Math.min(left, fade));
  }
};

for (const d of player.decks) {
  d.el.addEventListener('timeupdate', () => { if (d === player.deck) emit('time'); });
  d.el.addEventListener('ended', () => {
    if (d !== player.deck) return;
    if (prefs.repeat === 'one') { d.el.currentTime = 0; d.el.play(); return; }
    player.next(true);
  });
  d.el.addEventListener('error', () => {
    if (d !== player.deck || !d.url) return;
    toast("This song can't be played"); player.wanted = false; emit('state');
  });
}
setInterval(() => player.tick(), 150);
setInterval(() => { if (player.playing) player.remember(); }, 5000);
on('library', () => {
  if (!player.path) return player.resume();
  // songs may have been added, renamed or removed
  const all = lib.list(player.listId)?.tracks;
  if (all) {
    const has = new Set(player.order), now = new Set(all);
    player.order = prefs.shuffle ? [...player.order.filter(p => now.has(p) || p === player.path), ...all.filter(p => !has.has(p))] : [...all];
    player.pos = Math.max(0, player.order.indexOf(player.path));
    if (!player.other.stop) { player.prep++; player.ready = null; player.preparing = false; }
  }
  emit('track');
});
for (const [k, fn] of Object.entries({
  play: () => player.play(), pause: () => player.pause(), nexttrack: () => player.next(), previoustrack: () => player.previous(), seekto: d => player.seek(d.seekTime)
})) navigator.mediaSession.setActionHandler(k, fn);
