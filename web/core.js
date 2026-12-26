'use strict';
/* Helpers, icons, saved data, coins and listening stats. */

const $ = (sel, root = document) => root.querySelector(sel);

/** h('div.a.b', {onclick, style, …}, children…) */
function h(tag, props, ...kids) {
  const [name, ...classes] = tag.split('.');
  const el = document.createElement(name || 'div');
  if (classes.length) el.className = classes.join(' ');
  if (props != null && (props.nodeType || typeof props !== 'object' || Array.isArray(props))) { kids.unshift(props); props = null; }
  for (const [k, v] of Object.entries(props || {})) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) el[k] = v;
    else if (k === 'style') el.style.cssText = v;
    else if (k === 'html') el.innerHTML = v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  el.append(...kids.flat().filter(k => k != null && k !== false));
  return el;
}

const ICONS = {
  play: '<path d="M6 4.2v15.6c0 1 1 1.6 1.9 1.1l13-7.8c.8-.5.8-1.7 0-2.2l-13-7.8C7 2.6 6 3.200 6 4.200z"/>',
  pause: '<rect x="5" y="3.500" width="5" height="17" rx="1.500"/><rect x="14" y="3.500" width="5" height="17" rx="1.500"/>',
  next: '<path d="M2 6v12c0 .8.900 1.300 1.600.8L12 13v5c0 .8.900 1.300 1.600.8l8-6c.5-.4.5-1.200 0-1.600l-8-6C12.900 4.700 12 5.200 12 6v5L3.600 5.200C2.900 4.700 2 5.200 2 6z"/>',
  prev: '<path d="M22 6v12c0 .8-.9 1.300-1.600.8L12 13v5c0 .8-.9 1.300-1.600.8l-8-6c-.5-.4-.5-1.200 0-1.600l8-6c.7-.5 1.600 0 1.600.8v5l8.400-5.800c.7-.5 1.600 0 1.600.8z"/>',
  stop: '<rect x="5" y="5" width="14" height="14" rx="2.500"/>',
  heart: '<path d="M12 21C6 16.500 2.500 13 2.500 8.800A5.200 5.200 0 0 1 7.700 3.500c1.800 0 3.300.9 4.300 2.300 1-1.400 2.500-2.300 4.300-2.300a5.200 5.200 0 0 1 5.200 5.300C21.500 13 18 16.500 12 21z"/>',
  heartline: 'L<path d="M12 20C6.500 15.800 3.500 12.600 3.500 8.900A4.300 4.300 0 0 1 7.800 4.500c1.800 0 3.200 1 4.200 2.700 1-1.700 2.400-2.700 4.200-2.700a4.300 4.300 0 0 1 4.300 4.400C20.500 12.600 17.500 15.800 12 20z"/>',
  shuffle: 'L<path d="M2 7h3.500c5 0 7 10 12 10H21M2 17h3.500c2 0 3.500-1.600 4.700-3.500M13 10c1.200-1.800 2.700-3 4.500-3H21M18.500 4 21.500 7l-3 3M18.500 14l3 3-3 3"/>',
  sparkles: '<path d="M10 3l1.800 5.200L17 10l-5.200 1.800L10 17l-1.800-5.200L3 10l5.200-1.800zM18.500 14l.9 2.600 2.600.9-2.600.9-.9 2.600-.9-2.600-2.600-.9 2.600-.9z"/>',
  repeat: 'L<path d="M4 11V9.500A3.500 3.500 0 0 1 7.500 6H20M17 3l3 3-3 3M20 13v1.500a3.500 3.500 0 0 1-3.500 3.500H4M7 21l-3-3 3-3"/>',
  repeat1: 'L<path d="M4 11V9.500A3.500 3.500 0 0 1 7.500 6H20M17 3l3 3-3 3M20 13v1.500a3.500 3.500 0 0 1-3.500 3.500H4M7 21l-3-3 3-3M11 10.500l1.500-1v5"/>',
  quote: 'L<path d="M4 4h16a1.500 1.500 0 0 1 1.500 1.500v10A1.500 1.500 0 0 1 20 17h-8l-4.500 4v-4H4a1.500 1.500 0 0 1-1.500-1.500v-10A1.500 1.500 0 0 1 4 4zM8 9.500h.01M8 12h2M14 9.500h.01M14 12h2"/>',
  down: 'L<path d="M5 9l7 7 7-7"/>', left: 'L<path d="M20 12H4M11 5l-7 7 7 7"/>', order: 'L<path d="M4 12h16M13 5l7 7-7 7"/>',
  check: 'L<path d="M4 13l5 5L20 6"/>', x: 'L<path d="M5 5l14 14M19 5L5 19"/>',
  search: 'L<circle cx="10.500" cy="10.500" r="6.500"/><path d="M15.500 15.500L21 21"/>',
  note: 'L<path d="M9 18V5l11-2v13"/><circle cx="6.500" cy="18" r="2.500"/><circle cx="17.500" cy="16" r="2.500"/>',
  sound: 'L<path d="M4 9.500v5h3.500L12 19V5L7.500 9.500zM15.500 9a4 4 0 0 1 0 6M18.500 6a8.500 8.500 0 0 1 0 12"/>',
  palette: 'L<path d="M12 3a9 9 0 0 0 0 18c1.500 0 2-1 1.600-2.200-.5-1.500.4-2.800 2-2.800H18a3 3 0 0 0 3-3c0-5.500-4-10-9-10zM7.500 12h.01M10 7.500h.01M15 7.500h.01"/>',
  sliders: 'L<path d="M6 3v6M6 13v8M12 3v10M12 17v4M18 3v3M18 10v11M3.500 11h5M9.500 15h5M15.500 8h5"/>',
  slow: 'L<path d="M3 15c0-5 3.500-8 8-8s7 3 7 8zM18 12c2-1 3.500 0 3.500 1.500S20 15 18 15M6 15v3M14 15v3"/>',
  fast: 'L<path d="M3 5l7 7-7 7M11.500 5l7 7-7 7M21 5v14"/>', moon: 'L<path d="M20 14.500A8.500 8.500 0 1 1 9.500 4a7 7 0 0 0 10.500 10.500z"/>',
  phones: 'L<path d="M4 17v-4a8 8 0 0 1 16 0v4M4 15h3v6H5.500A1.500 1.500 0 0 1 4 19.500zM20 15h-3v6h1.500a1.500 1.500 0 0 0 1.500-1.500z"/>',
  record: 'L<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="3"/>', text: 'L<path d="M3 18L8 6l5 12M5 14h6M15 18l3-7 3 7M16 16h4"/>',
  plus: 'L<path d="M12 4v16M4 12h16"/>', lock: 'L<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>', update: 'L<circle cx="12" cy="12" r="9"/><path d="M12 7v9M8.500 13l3.500 3.500 3.500-3.500"/>',
  help: 'L<circle cx="12" cy="12" r="9"/><path d="M9.500 9.500a2.500 2.500 0 1 1 3.500 2.300c-.7.4-1 .8-1 1.700M12 16.500h.01"/>'
};
function icon(name) {
  let d = ICONS[name], line = d[0] === 'L';
  const t = document.createElement('template');
  t.innerHTML = `<svg class="i${line ? ' line' : ''}" viewBox="0 0 24 24" aria-hidden="true">${line ? d.slice(1) : d}</svg>`;
  return t.content.firstChild;
}

const wait = s => new Promise(r => setTimeout(r, s * 1000));
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const rnd = (a, b) => a + Math.random() * (b - a);
const pick = list => list[Math.floor(Math.random() * list.length)];
const fmt = n => Math.round(n).toLocaleString('en-US');
const mmss = t => { const s = Math.max(0, Math.floor(t)); return Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0'); };
const dayKey = (d = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const buzz = ms => { try { navigator.vibrate && navigator.vibrate(ms); } catch { /* not allowed yet */ } };

/** One small saved object in this browser. Works without storage too (private windows). */
function store(key, defaults) {
  let data = structuredClone(defaults);
  try { Object.assign(data, JSON.parse(localStorage.getItem('rsmp3.' + key) || '{}')); } catch { /* start fresh */ }
  data.save = () => { try { localStorage.setItem('rsmp3.' + key, JSON.stringify(data)); } catch { /* storage is off or full */ } };
  Object.defineProperty(data, 'save', { enumerable: false });
  return data;
}

const prefs = store('prefs', {
  theme: 'oled', tint: null, autoGlass: false, titleColor: '#FFFFFF', vinyl: false, volume: 0.8,
  eqOn: true, eq: Array(10).fill(0), eqName: 'Flat', slowed: false, speed: 0.85, reverb: 0.5,
  nightcore: false, ncSpeed: 1.3, sparkle: 0.5, eightD: false, eightPeriod: 8,
  shuffle: 'off', repeat: 'all', favs: [], seenTips: false, lastOpen: 0
});

const stats = store('stats', { since: Date.now(), songs: {}, daily: {} });
Object.assign(stats, {
  song(t) { return stats.songs[t.id] ||= { title: t.title, artist: t.artist, list: t.list, plays: 0, seconds: 0 }; }
});
Object.defineProperty(stats, 'song', { enumerable: false });

/* ---------- coins (same numbers as the app) ---------- */

const events = new EventTarget();
const emit = name => events.dispatchEvent(new Event(name));
/** Listen while `el` is on the page. */
function on(name, el, fn) {
  const run = () => el.isConnected ? fn() : events.removeEventListener(name, run);
  events.addEventListener(name, run);
}

const RANKS = [[1, 'Imbiss trainee', '🧽'], [5, 'Sauce apprentice', '🧴'], [10, 'Döner cutter', '🔪'], [15, 'Spit master', '🍖'],
  [20, 'Imbiss owner', '🏪'], [25, 'Kebab baron', '🎩'], [30, 'Döner tycoon', '💼'], [40, 'Sauce sensei', '🥋'], [50, 'Döner god', '🔱'],
  [75, '♿ Legend', '🐐'], [100, 'Eternal habibi', '♾️']];
const PAY = { big: 25000, boost: 70 };

const eco = {
  s: store('coins', { balance: 500, xp: 0, history: [], best: {}, lastDaily: '', streak: 0 }),
  get balance() { return this.s.balance; },
  progress() {
    let lv = 1, rest = this.s.xp;
    while (rest >= 100 + (lv - 1) * 60) { rest -= 100 + (lv - 1) * 60; lv++; }
    return { level: lv, have: rest, need: 100 + (lv - 1) * 60 };
  },
  get rank() { const l = this.progress().level; return RANKS.filter(r => l >= r[0]).pop(); },
  move(amount, text) {
    if (!amount) return;
    this.s.balance += amount;
    this.s.history.unshift({ amount, text, at: Date.now() });
    this.s.history.length = Math.min(this.s.history.length, 60);
    this.s.save(); emit('coins');
  },
  addXP(n) {
    const before = this.progress().level;
    this.s.xp += Math.max(1, Math.round(n * 0.6));
    const now = this.progress().level;
    this.s.save(); emit('coins');
    if (now > before) toast(`⭐ Level ${now} · ${this.rank[2]} ${this.rank[1]}`);
  },
  bet(amount, game) {
    if (amount > this.s.balance) { toast('Not enough ♿ coins'); return false; }
    this.move(-amount, game + ' bet');
    this.addXP(2 + Math.min(20, Math.floor(amount / 100)));
    return true;
  },
  /** total includes the stake; wins pay 5 % more */
  payout(total, bet, game) {
    if (total > bet) total = Math.round(total * 1.05);
    this.move(Math.floor(total), game + (total > bet ? ' win' : ' refund'));
    return Math.floor(total);
  },
  earn(amount, text, won) { this.move(amount, text); this.addXP(won ? 15 : 5); },
  best(game, score) {
    if (score > (this.s.best[game] || 0)) { this.s.best[game] = score; this.s.save(); }
    return this.s.best[game] || 0;
  },
  get daily() {
    if (this.s.lastDaily === dayKey()) return 0;
    const streak = this.s.lastDaily === dayKey(new Date(Date.now() - 864e5)) ? this.s.streak + 1 : 1;
    return Math.min(300, 50 + (streak - 1) * 25);
  },
  claim() {
    const amount = this.daily;
    if (!amount) return;
    this.s.streak = this.s.lastDaily === dayKey(new Date(Date.now() - 864e5)) ? this.s.streak + 1 : 1;
    this.s.lastDaily = dayKey();
    this.move(amount, `Daily bonus (day ${this.s.streak})`);
    this.addXP(20);
  }
};

/** House luck: a win chance p becomes about 10 % more likely. */
const Luck = {
  chance: p => p <= 0 ? 0 : p >= 1 ? 1 : Math.min(p * 1.1, 1 - (1 - p) / 1.1),
  win: p => Math.random() < Luck.chance(p),
  retry: p => p > 0 && p < 1 && Math.random() < Math.min(1, (Luck.chance(p) - p) / (p * (1 - p))),
  rescue: p => p > 0 && p < 1 && Math.random() < (Luck.chance(p) - p) / (1 - p)
};

const coin = (size = 18, tails) => h('i.coin' + (tails ? '.tails' : ''), { style: `--c:${size}px` });
const amount = (n, size = 16, signed) => h('span.amt', { style: `font-size:${size}px` }, coin(size + 2), (signed && n > 0 ? '+' : '') + fmt(n));

let toastTimer;
function toast(text) {
  const app = $('#app');
  $('.toast', app)?.remove();
  app.append(h('div.toast', { role: 'status' }, text));
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => $('.toast', app)?.remove(), 2600);
}

function slider(min, max, step, value, onInput, label) {
  const el = h('input', { type: 'range', min, max, step, 'aria-label': label });
  el.value = value;
  const paint = () => el.style.setProperty('--p', ((el.value - el.min) / (el.max - el.min || 1)) * 100 + '%');
  el.oninput = () => { paint(); onInput(+el.value); };
  el.set = v => { el.value = v; paint(); };
  paint();
  return el;
}
function toggle(label, value, onChange) {
  const el = h('button.switch', { role: 'switch', 'aria-label': label, 'aria-checked': String(value) });
  el.onclick = () => { value = !value; el.setAttribute('aria-checked', String(value)); onChange(value); };
  return el;
}
const bg = (...extra) => h('div.bg', ...extra, h('i'), h('i'), h('i'));
