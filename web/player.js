'use strict';
/* Demo library and the audio engine (Web Audio). */

const LYRICS = {
  'extra-scharf': [[0, ''], [7, 'zwei Uhr nachts, the lights still on'], [13.800, 'the queue is short, the pain is long'], [20.500, 'he asks me "scharf?", I say "extra"'],
    [27.300, 'he asks again. I say "extra."'], [34, ''], [37.500, 'now I see sounds and I hear red'], [44, 'the garlic sauce went to my head'], [51, 'extra scharf, extra scharf'], [57.500, 'my mouth is gone. worth it.'], [61, '']],
  'onion-tears': [[0, ''], [11.500, "I'm not crying"], [17, "it's the onion"], [23, "it's been the onion since last June"], [31, ''], [34.500, 'I peeled it back, there was more onion'],
    [40, "that's how they get you"], [46, 'layer after layer'], [51.500, "I'm fine. it's the onion."], [58, '']],
  '3am-window': [[0, ''], [12.300, 'rain on the window'], [18.500, 'tea getting cold'], [24.600, 'one more song and then I sleep'], [31, '(that was four songs ago)'], [40, ''], [46, 'okay. last one.'], [55, '']]
};
const LISTS = [
  { name: 'döner nights', cover: 'covers/doner-nights.svg', tint: '#E8622E', tracks: [['extra-scharf', 'Extra scharf', 'Imbiss 24h'], ['mit-alles', 'Mit alles', 'Imbiss 24h']] },
  { name: 'neon drive', cover: 'covers/neon-drive.svg', tint: '#C04BB8', tracks: [['neon-drive', 'Neon drive', 'Tape Runner'], ['last-exit', 'Last exit', 'Tape Runner']] },
  { name: 'rainy window', cover: 'covers/rainy-window.svg', tint: '#3C8C96', tracks: [['3am-window', '3 am window', 'Slow Kettle'], ['slow-rain', 'Slow rain', 'Slow Kettle']] },
  { name: 'onion tears', cover: 'covers/onion-tears.svg', tint: '#9A6BC8', tracks: [['onion-tears', "It's the onion", 'Zwiebel Zoran'], ['one-more-slice', 'One more slice', 'Zwiebel Zoran']] }
].map(l => ({ ...l, tracks: l.tracks.map(([id, title, artist]) => ({ id, title, artist, list: l.name, url: `songs/${id}.mp3`, cover: l.cover, tint: l.tint, lyrics: LYRICS[id] })) }));
const mySongs = { name: 'My songs', cover: null, tint: '#8E8E93', mine: true, tracks: [] };
const playlists = [...LISTS, mySongs];

const EQ_FREQ = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
const EQ_PRESETS = {
  'Flat': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 'Bass Boost': [6, 5, 4, 2, 0, 0, 0, 0, 0, 0], 'Bass Reducer': [-6, -5, -4, -2, 0, 0, 0, 0, 0, 0],
  'Treble Boost': [0, 0, 0, 0, 0, 1, 2, 4, 5, 6], 'Clean Voice': [-4, -3, -1, 0, 2, 3, 4, 3, 1, 0], 'Hip-Hop': [5, 4, 2, 2, -1, -1, 1, 0, 1, 2],
  'Pop': [-1, 0, 2, 3, 3, 2, 1, 0, -1, -1], 'Rock': [4, 3, 2, 0, -1, -1, 1, 3, 4, 4], 'Electronic': [5, 4, 1, 0, -2, 1, 1, 2, 4, 5],
  'Acoustic': [2, 2, 2, 1, 1, 1, 2, 3, 2, 1], 'Late Night': [3, 3, 1, 0, -1, 0, 1, 1, 2, 2], 'Lana': [2, 3, 3, 2, 0, -1, 1, -1, 2, 4], 'Juice': [6, 5, 3, 0, -2, -1, 1, 3, 2, 1]
};

const player = {
  el: new Audio(), track: null, list: null, queue: [], sleepAt: 0, sleepEnd: false, counted: false, fx: null,

  get playing() { return !!this.track && !this.el.paused; },
  get speed() { return prefs.nightcore ? prefs.ncSpeed : prefs.slowed ? prefs.speed : 1; },
  get duration() { return Number.isFinite(this.el.duration) ? this.el.duration : 0; },

  /** Built on the first tap, because browsers only allow sound after one. */
  setup() {
    if (this.fx) { if (this.fx.ctx.state !== 'running') this.fx.ctx.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    const ctx = new AC();
    const eq = EQ_FREQ.map((f, i) => {
      const b = ctx.createBiquadFilter();
      b.type = i === 0 ? 'lowshelf' : i === 9 ? 'highshelf' : 'peaking';
      b.frequency.value = f; b.Q.value = 1.1;
      return b;
    });
    const spark = ctx.createBiquadFilter(); spark.type = 'highshelf'; spark.frequency.value = 6500;
    const pre = ctx.createGain(), dry = ctx.createGain(), wet = ctx.createGain(), room = ctx.createConvolver(), pan = ctx.createStereoPanner();
    const lfo = ctx.createOscillator(), depth = ctx.createGain(), limit = ctx.createDynamicsCompressor(), out = ctx.createGain(), sleep = ctx.createGain();
    const n = ctx.sampleRate * 3, ir = ctx.createBuffer(2, n, ctx.sampleRate);
    for (let c = 0; c < 2; c++) {
      const d = ir.getChannelData(c);
      for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.exp(-4.8 * i / n) * Math.min(1, i / 600);
    }
    room.buffer = ir;
    limit.threshold.value = -3; limit.ratio.value = 14; limit.attack.value = 0.003; limit.release.value = 0.15;
    let node = ctx.createMediaElementSource(this.el);
    for (const x of [...eq, spark, pre]) { node.connect(x); node = x; }
    pre.connect(dry); pre.connect(room); room.connect(wet);
    dry.connect(pan); wet.connect(pan);
    pan.connect(limit).connect(sleep).connect(out).connect(ctx.destination);
    lfo.connect(depth).connect(pan.pan); lfo.start();
    this.fx = { ctx, eq, spark, pre, dry, wet, lfo, depth, out, sleep };
    ctx.resume();
    this.apply();
  },

  /** Push every sound setting into the audio chain. */
  apply() {
    const el = this.el;
    el.preservesPitch = el.webkitPreservesPitch = el.mozPreservesPitch = false;
    el.defaultPlaybackRate = el.playbackRate = this.speed;
    if (!this.fx) return;
    const { ctx, eq, spark, pre, dry, wet, lfo, depth, out } = this.fx;
    const set = (p, v) => p.setTargetAtTime(v, ctx.currentTime, 0.04);
    eq.forEach((b, i) => set(b.gain, prefs.eqOn ? prefs.eq[i] : 0));
    set(spark.gain, prefs.nightcore ? prefs.sparkle * 8 : 0);
    const peak = prefs.eqOn ? Math.max(0, ...prefs.eq) : 0;
    set(pre.gain, 10 ** (-peak * 0.6 / 20));
    const rev = prefs.slowed && !prefs.nightcore ? prefs.reverb : 0;
    set(wet.gain, rev * 0.35); set(dry.gain, 1 - rev * 0.35);
    set(lfo.frequency, 1 / prefs.eightPeriod); set(depth.gain, prefs.eightD ? 0.9 : 0);
    set(out.gain, prefs.volume ** 1.6);
  },

  start(track, list, shuffled) {
    this.list = list;
    if (shuffled) prefs.shuffle = prefs.shuffle === 'smart' ? 'smart' : 'shuffle';
    this.load(track, true);
  },
  load(track, play) {
    this.setup();
    this.track = track; this.counted = false; this.heard = 0;
    this.el.src = track.url;
    this.apply();
    if (play) this.play();
    if ('mediaSession' in navigator && window.MediaMetadata) {
      navigator.mediaSession.metadata = new MediaMetadata({ title: track.title, artist: track.artist || 'RSMP3', artwork: [{ src: track.cover || 'icon.png' }] });
    }
    emit('track');
  },
  play() {
    if (!this.track) return;
    this.setup();
    this.el.play().catch(e => { if (e.name !== 'AbortError') toast(e.name === 'NotSupportedError' ? "This file can't be played here" : 'Tap play to start the music'); });
  },
  toggle() { this.playing ? this.el.pause() : this.play(); },
  stop() { this.el.pause(); this.track = null; this.el.removeAttribute('src'); this.el.load(); emit('track'); },
  seek(t) { if (this.duration) { this.el.currentTime = clamp(t, 0, this.duration - 0.05); emit('time'); } },

  next(auto) {
    if (!this.track) return;
    const list = this.list.tracks, i = list.indexOf(this.track);
    if (auto && prefs.repeat === 'one') { this.el.currentTime = 0; this.counted = false; this.heard = 0; return this.play(); }
    let next;
    if (prefs.shuffle !== 'off' && list.length > 1) {
      const pool = list.filter(t => t !== this.track);
      const weight = t => prefs.shuffle === 'smart' ? 1 + (prefs.favs.includes(t.id) ? 3 : 0) + Math.min(3, (stats.songs[t.id]?.plays || 0) / 3) : 1;
      let r = Math.random() * pool.reduce((s, t) => s + weight(t), 0);
      next = pool.find(t => (r -= weight(t)) <= 0) || pool[0];
    } else {
      if (auto && i === list.length - 1 && prefs.repeat === 'off') { this.el.currentTime = 0; return emit('state'); }
      next = list[(i + 1) % list.length];
    }
    this.load(next, true);
  },
  previous() {
    if (!this.track) return;
    if (this.el.currentTime > 3) return this.seek(0);
    const list = this.list.tracks;
    this.load(list[(list.indexOf(this.track) - 1 + list.length) % list.length], true);
  },

  isFav: t => prefs.favs.includes(t.id),
  fav(t) { prefs.favs = this.isFav(t) ? prefs.favs.filter(x => x !== t.id) : [...prefs.favs, t.id]; prefs.save(); emit('fav'); },

  sleep(minutes) { this.sleepEnd = minutes === 'song'; this.sleepAt = minutes > 0 ? Date.now() + minutes * 60000 : 0; this.fx?.sleep.gain.setTargetAtTime(1, this.fx.ctx.currentTime, 0.1); },

  addFiles(files) {
    const good = [...files].filter(f => /^audio\//.test(f.type) || /\.(mp3|m4a|aac|wav|flac|ogg)$/i.test(f.name));
    for (const f of good) {
      const name = f.name.replace(/\.[^.]+$/, ''), cut = name.split(' - ');
      mySongs.tracks.push({ id: 'my:' + f.name, title: cut.length > 1 ? cut.slice(1).join(' - ') : name, artist: cut.length > 1 ? cut[0] : null, list: mySongs.name, url: URL.createObjectURL(f), cover: null, tint: mySongs.tint });
    }
    toast(good.length ? `${good.length} ${good.length === 1 ? 'song' : 'songs'} added to My songs` : 'Those files are not songs');
    emit('library');
    return good.length;
  }
};

for (const ev of ['play', 'pause']) player.el.addEventListener(ev, () => emit('state'));
for (const ev of ['timeupdate', 'loadedmetadata', 'seeked']) player.el.addEventListener(ev, () => emit('time'));
player.el.addEventListener('ended', () => {
  if (player.sleepEnd) { player.sleepEnd = false; return emit('state'); }
  player.next(true);
});
player.el.addEventListener('error', () => { if (player.track) toast("This song couldn't be loaded"); });
if ('mediaSession' in navigator) {
  const act = { play: () => player.play(), pause: () => player.el.pause(), nexttrack: () => player.next(), previoustrack: () => player.previous(), seekto: d => player.seek(d.seekTime) };
  for (const [k, fn] of Object.entries(act)) try { navigator.mediaSession.setActionHandler(k, fn); } catch { /* not supported */ }
}

/* once a second: listening stats, 1 coin a minute, sleep timer */
let coinSeconds = 0;
setInterval(() => {
  if (player.sleepAt) {
    const left = (player.sleepAt - Date.now()) / 1000;
    if (left <= 0) { player.el.pause(); player.sleep(0); emit('sleep'); }
    else if (left < 10) player.fx?.sleep.gain.setTargetAtTime(left / 10, player.fx.ctx.currentTime, 0.4);
  }
  if (!player.playing) return;
  const s = stats.song(player.track);
  s.seconds++; stats.daily[dayKey()] = (stats.daily[dayKey()] || 0) + 1;
  if (!player.counted && ++player.heard >= 10) { player.counted = true; s.plays++; }
  if (++coinSeconds >= 60) { coinSeconds = 0; eco.move(1, 'Listening'); eco.addXP(1); }
  if (coinSeconds % 5 === 0) stats.save();
}, 1000);
