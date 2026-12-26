'use strict';
/* The games that run in the preview. Rules, odds and pay-outs follow the app.
   Every game: play(root) fills the screen and may return { key(e), end() }. */

const EMOJI = '"Apple Color Emoji","Segoe UI Emoji","Noto Color Emoji",sans-serif';

/** The open game's screen; bet bars listen for coin changes as long as it is there. */
let gameRoot = null;

function betBar(bet) {
  const el = h('div.betbar.surface');
  const draw = () => {
    if (bet.v > eco.balance) bet.v = Math.max(10, eco.balance);
    const chip = (label, on, v) => h('button.chip.plop' + (on ? '.on' : ''), { onclick: () => { bet.v = Math.max(10, Math.floor(v())); draw(); } }, label);
    const x = $('.hscroll', el)?.scrollLeft || 0;
    el.replaceChildren(
      h('div.row', { style: 'justify-content:space-between' }, amount(eco.balance), h('span.row', { style: 'gap:8px' }, h('span.cap.dim', 'bet'), amount(bet.v, 15))),
      h('div.hscroll', [10, 50, 100, 500, 1000, 5000].filter(c => c <= Math.max(10, eco.balance)).map(c => chip(c >= 1000 ? c / 1000 + 'k' : c, bet.v === c, () => c)),
        chip('½', false, () => bet.v / 2), chip('×2', false, () => Math.min(Math.max(10, eco.balance), bet.v * 2)), chip('All in', eco.balance > 0 && bet.v === eco.balance, () => eco.balance)));
    $('.hscroll', el).scrollLeft = x;
  };
  draw();
  on('coins', gameRoot, draw);
  el.busy = b => el.classList.toggle('off', b);
  return el;
}
const gbtn = (label, onclick, disabled) => h('button.gbtn.surface.plop', { onclick, disabled }, label);
/** Enter or space presses the first big button. */
const pressMain = root => e => {
  if (e.key !== 'Enter' && e.key !== ' ') return false;
  const b = [...root.querySelectorAll('.gbtn')].find(x => !x.disabled);
  b?.click();
  return !!b;
};

/** Full-size canvas with a draw loop that ends when the game closes. */
function board(root, draw) {
  const c = h('canvas.play'), g = c.getContext('2d');
  root.prepend(c);
  let last = 0, w = 0, ht = 0;
  const frame = now => {
    if (!c.isConnected) return;
    const dpr = Math.min(3, devicePixelRatio || 1);
    if (c.clientWidth !== w || c.clientHeight !== ht || c.width !== Math.round(w * dpr)) {
      w = c.clientWidth; ht = c.clientHeight; c.width = Math.round(w * dpr); c.height = Math.round(ht * dpr);
    }
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.clearRect(0, 0, w, ht);
    const dt = last ? Math.min((now - last) / 1000, 1 / 30) : 0;
    last = now;
    if (w && ht) draw(g, w, ht, dt, now / 1000);
    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame);
  return c;
}
function emoji(g, text, x, y, size) {
  g.font = `${size}px ${EMOJI}`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillStyle = '#fff';
  g.fillText(text, x, y + size * 0.05);
}
function rr(g, x, y, w, ht, r, fill) { g.beginPath(); g.roundRect(x, y, Math.max(0, w), ht, Math.min(r, Math.max(0, w) / 2)); g.fillStyle = fill; g.fill(); }

/* ---------- casino ---------- */

function slots(root) {
  const bet = { v: 20 }, REEL = ['🍒', '🍋', '🍊', '🍇', '🍉', '🔔', '⭐', '💎', '♿'];
  const multi = r => r.every(x => x === r[0]) ? ({ '♿': 100, '💎': 50, '⭐': 25, '🔔': 15 }[r[0]] || 10) : new Set(r).size === 2 ? 1.2 : 0;
  const plain = () => { let o; do o = [pick(REEL), pick(REEL), pick(REEL)]; while (o.every(x => x === '♿')); return o; };
  const reels = ['🍒', '🔔', '💎'].map(s => h('div.reel', h('div', s)));
  const lever = h('div.lever'), result = h('div', { style: 'height:32px' });
  const machine = h('div.machine', { role: 'button', tabindex: 0, 'aria-label': 'Pull the lever', onclick: pull }, lever, h('div.body'), h('div.top', 'SLOTS'), h('div.reels', reels), h('div.tray'));
  const bar = betBar(bet);
  let busy = false;
  async function pull() {
    if (busy || !eco.bet(bet.v, 'Slots')) return;
    busy = true; bar.busy(true); result.replaceChildren(); buzz(15);
    const stake = bet.v;
    let out = plain();
    if (Luck.win(1 / 220)) out = ['♿', '♿', '♿'];
    else if (!multi(out) && Luck.retry(0.4)) out = plain();
    lever.classList.add('down'); await wait(0.3);
    reels.forEach(r => { r.className = 'reel spin'; r.replaceChildren(h('div', { style: 'white-space:pre-line' }, [...REEL, REEL[0]].map(s => h('span', { style: 'display:block;height:72px' }, s)))); });
    lever.classList.remove('down');
    for (let i = 0; i < 3; i++) { await wait(i ? 0.5 : 1.1); reels[i].className = 'reel'; reels[i].replaceChildren(h('div.pop', out[i])); buzz(8); }
    const total = Math.floor(stake * multi(out)), paid = total ? eco.payout(total, stake, out[0] === '♿' && out[1] === '♿' && out[2] === '♿' ? 'Slots JACKPOT' : 'Slots') : 0;
    result.replaceChildren(paid > stake ? h('div.pop', amount(paid, 22, true)) : h('div.serif.pop', { style: 'font-size:20px' }, 'no luck.'));
    if (multi(out) === 100) { await wait(0.7); machine.classList.add('boom'); toast('♿♿♿ JACKPOT'); await wait(2.2); machine.classList.remove('boom'); }
    busy = false; bar.busy(false);
  }
  root.append(h('div.center', result, machine, h('div.cap.dim', 'click the machine')), bar,
    h('div.dim', { style: 'font-size:11px;text-align:center' }, 'pair ×1.2 · 🍒🍋🍊🍇🍉 ×10 · 🔔 ×15 · ⭐ ×25 · 💎 ×50 · ♿♿♿ ×100'));
  return { key: e => (e.key === ' ' || e.key === 'Enter') && (pull(), true) };
}

function blackjack(root) {
  const bet = { v: 50 }, NAMES = { 1: 'A', 11: 'J', 12: 'Q', 13: 'K' };
  let deck = [], me = [], dealer = [], hidden = true, busy = false, outcome = null, note = '', stake = 0, seen = new Set(), flipped = false;
  const total = cards => { let t = 0, aces = 0; for (const c of cards) { t += Math.min(10, c.rank); if (c.rank === 1) aces++; } const soft = aces && t + 10 <= 21; return { t: soft ? t + 10 : t, soft }; };
  const table = h('div.table'), controls = h('div', { style: 'display:grid;gap:10px;grid-template-columns:minmax(0,1fr)' });
  const draw = () => deck.pop();
  const bar = betBar(bet);

  const face = (c, i, n, down) => {
    const el = down ? h('div.pcard.dn') : h('div.pcard' + ('♥♦'.includes(c.suit) ? '.red' : ''), h('small', NAMES[c.rank] || c.rank, h('br'), c.suit), c.rank > 10 ? NAMES[c.rank] : c.suit);
    el.style.rotate = (i - Math.floor(n / 2)) * 3 + 'deg';
    if (!seen.has(c)) { el.classList.add('new'); seen.add(c); }
    return el;
  };
  function render() {
    const hand = (cards, hide) => h('div.hand' + (cards.length > 4 ? '.many' : ''), cards.map((c, i) => { const el = face(c, i, cards.length, hide && i === 1); if (flipped && cards === dealer && i === 1) el.classList.add('flip'); return el; }));
    const m = total(me);
    table.replaceChildren(
      h('div', { style: 'display:grid;gap:6px' }, h('div.cap.bold', dealer.length ? 'Dealer · ' + total(hidden ? dealer.slice(0, 1) : dealer).t : 'Dealer'), hand(dealer, hidden)),
      outcome ? h('div.pop', h('div.res.' + { win: 'win', lose: 'lose', push: 'p' }[outcome], { win: 'you won!!!', lose: 'you lost.', push: 'push.' }[outcome]), h('div.cap', note))
        : h('div', { style: 'font:600 11px var(--serif);letter-spacing:3px;opacity:.45' }, me.length ? 'DEALER STANDS ON 17' : 'PLACE YOUR BET'),
      h('div', { style: 'display:grid;gap:6px' }, hand(me), h('div.cap.bold', me.length ? `You · ${m.t}${m.soft && m.t < 21 ? ' (soft)' : ''}` : 'You')));
    flipped = false;
    if (me.length && !outcome) controls.replaceChildren(h('div.btns', gbtn('Hit', hit, busy), gbtn('Stand', stand, busy)));
    else controls.replaceChildren(bar, gbtn(me.length ? 'Deal again' : 'Deal', deal, busy));
  }
  function finish(o, text) {
    outcome = o; note = text;
    if (o === 'win') eco.payout(text === 'Blackjack!' ? Math.floor(stake * 2.5) : stake * 2, stake, 'Blackjack');
    if (o === 'push') eco.payout(stake, stake, 'Blackjack');
    buzz(o === 'win' ? [20, 40, 20] : 40);
  }
  async function deal() {
    if (busy || !eco.bet(bet.v, 'Blackjack')) return;
    stake = bet.v; busy = true; outcome = null; me = []; dealer = []; hidden = true; seen = new Set();
    deck = [...'♠♥♦♣'].flatMap(suit => Array.from({ length: 13 }, (_, i) => ({ suit, rank: i + 1 })));
    for (let i = deck.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [deck[i], deck[j]] = [deck[j], deck[i]]; }
    for (let i = 0; i < 4; i++) { (i % 2 ? dealer : me).push(draw()); render(); await wait(0.35); }
    const p = total(me).t === 21, d = total(dealer).t === 21;
    if (d && (dealer[0].rank === 1 || dealer[0].rank >= 10)) { hidden = false; flipped = true; finish(p ? 'push' : 'lose', 'Dealer has blackjack'); }
    else if (p) { hidden = false; flipped = true; finish(d ? 'push' : 'win', d ? 'Both blackjack' : 'Blackjack!'); }
    busy = false; render();
  }
  function hit() {
    if (busy || outcome) return;
    let c = draw();
    if (total([...me, c]).t > 21 && Luck.retry(0.43)) { deck.unshift(c); c = draw(); }
    me.push(c);
    const t = total(me).t;
    if (t > 21) { hidden = false; flipped = true; finish('lose', 'Bust'); }
    render();
    if (t === 21) stand();
  }
  async function stand() {
    if (busy || outcome) return;
    busy = true; render(); await wait(0.2);
    hidden = false; flipped = true; render(); await wait(0.7);
    while (total(dealer).t < 17) {
      let c = draw(); const a = total([...dealer, c]).t;
      if (a >= 17 && a <= 21 && a > total(me).t && Luck.retry(0.43)) { deck.unshift(c); c = draw(); }
      dealer.push(c); render(); await wait(0.65);
    }
    const p = total(me).t, d = total(dealer).t;
    if (d > 21) finish('win', 'Dealer busts'); else if (p > d) finish('win', `${p} beats ${d}`); else if (p < d) finish('lose', `${d} beats ${p}`); else finish('push', `Both ${p}`);
    busy = false; render();
  }
  root.append(table, controls);
  render();
  return { key: pressMain(controls) };
}

function coinFlip(root) {
  const bet = { v: 50 }, SIZE = innerHeight < 780 ? 140 : 200, flipper = h('div.flipper', { style: `width:${SIZE}px;height:${SIZE}px` }, coin(SIZE), coin(SIZE, true)), text = h('div', { style: 'height:74px' });
  let angle = 0, busy = false;
  const bar = betBar(bet), btns = h('div.btns', gbtn('Bet heads ♿', () => flip(true)), gbtn('Bet tails 7', () => flip(false)));
  async function flip(call) {
    if (busy || (call != null && !eco.bet(bet.v, 'Coin flip'))) return;
    busy = true; bar.busy(true); text.replaceChildren(); buzz(15);
    const stake = bet.v, heads = call == null ? Math.random() < 0.5 : Luck.win(0.5) ? call : !call;
    const isHeads = Math.round(angle / 180) % 2 === 0;
    const from = angle; angle += 1080 + (heads === isHeads ? 0 : 180);
    flipper.animate([{ transform: `translateY(0) rotateX(${from}deg)`, easing: 'cubic-bezier(.2,.6,.5,1)' }, { transform: `translateY(${-SIZE * 0.55}px) rotateX(${(from + angle) / 2 + 120}deg)`, easing: 'cubic-bezier(.5,0,.8,.6)' }, { transform: `translateY(0) rotateX(${angle}deg)` }], { duration: 1300, fill: 'forwards' });
    await wait(1.35); buzz(20);
    text.replaceChildren(h('div.serif', { style: 'font-size:30px;letter-spacing:1.5px' }, heads ? 'heads' : 'tails'));
    if (call != null) {
      const won = call === heads;
      if (won) eco.payout(stake * 1.95, stake, 'Coin flip');
      text.append(h('div.res.pop.' + (won ? 'win' : 'lose'), { style: 'font-size:22px' }, won ? 'you won!!!' : 'you lost.'));
    } else eco.addXP(1);
    busy = false; bar.busy(false);
  }
  root.append(h('div.center', { style: 'gap:34px' }, h('div.bigcoin', { onclick: () => flip(null) }, flipper), text), bar, btns, h('div.cap.dim', { style: 'text-align:center' }, 'wins pay ×1.95 · click the coin for a free flip'));
}

function mines(root) {
  const bet = { v: 50 };
  let count = 3, bombs = new Set(), open = new Set(), playing = false, boom = -1, cashed = 0, stake = 0;
  const multi = n => { let m = 1; for (let i = 0; i < n; i++) m *= (25 - i) / (25 - count - i); return m * 0.97; };
  const head = h('div', { style: 'height:62px;text-align:center' }), grid = h('div.mines'), foot = h('div', { style: 'display:grid;gap:10px;grid-template-columns:minmax(0,1fr)' }), bar = betBar(bet);
  const tiles = Array.from({ length: 25 }, (_, i) => h('button.plop', { 'aria-label': 'Tile ' + (i + 1), onclick: () => tap(i) }));
  grid.append(...tiles);
  function render() {
    head.replaceChildren(h('div', { style: 'font:900 34px var(--round)' }, playing ? '×' + multi(open.size).toFixed(2) : 'mines'),
      playing ? h('div.cap.dim', open.size < 25 - count ? `next tile: ×${multi(open.size + 1).toFixed(2)}` : '') : cashed ? amount(cashed, 18, true) : boom >= 0 ? h('div.res.lose', { style: 'font-size:20px' }, 'boom. 💥') : h('div.cap.dim', 'find the döner, avoid the bombs'));
    tiles.forEach((t, i) => {
      const show = open.has(i) || (!playing && bombs.size && (boom >= 0 || cashed));
      const bomb = bombs.has(i), mark = show ? (bomb ? '💣' : '🥙') : '';
      if (t.textContent !== mark) t.replaceChildren(mark ? h('span.pop', { style: open.has(i) || i === boom ? '' : 'opacity:.45' }, mark) : '');
      t.style.background = !show ? '' : bomb ? `rgba(255,69,58,${i === boom ? 0.7 : 0.25})` : `rgba(48,209,88,${open.has(i) ? 0.35 : 0.12})`;
      t.disabled = !playing || open.has(i);
    });
    if (playing) foot.replaceChildren(gbtn('Cash out ' + fmt(Math.floor(stake * multi(open.size))), cash, !open.size));
    else foot.replaceChildren(h('div.row', { style: 'gap:6px' }, h('span.cap.dim', 'bombs'), [1, 3, 5, 10, 24].map(n => h('button.chip' + (n === count ? '.on' : ''), { onclick: () => { count = n; bombs.clear(); open.clear(); boom = -1; cashed = 0; render(); } }, n))), bar, gbtn('Start', start));
  }
  function start() {
    if (!eco.bet(bet.v, 'Mines')) return;
    stake = bet.v; bombs = new Set(); open = new Set(); boom = -1; cashed = 0; playing = true;
    while (bombs.size < count) bombs.add(Math.floor(Math.random() * 25));
    render();
  }
  function tap(i) {
    if (!playing || open.has(i)) return;
    if (bombs.has(i)) {
      const free = tiles.map((_, k) => k).filter(k => k !== i && !open.has(k) && !bombs.has(k));
      if (free.length && Luck.rescue((25 - count - open.size) / (25 - open.size))) { bombs.delete(i); bombs.add(pick(free)); }
    }
    if (bombs.has(i)) { boom = i; playing = false; buzz([60, 40, 90]); } else { open.add(i); buzz(8); if (open.size === 25 - count) return cash(); }
    render();
  }
  function cash() { if (!playing || !open.size) return; playing = false; cashed = eco.payout(Math.floor(stake * multi(open.size)), stake, 'Mines'); render(); }
  root.append(head, h('div.center', grid), foot);
  render();
  return { key: pressMain(foot) };
}

function crash(root) {
  const bet = { v: 50 }, GROW = 0.11;
  let auto = 0, running = false, start = 0, crashAt = 1, cur = 1, crashed = false, cashed = 0, paid = 0, stake = 0;
  const hist = h('div.hscroll', { style: 'height:26px;gap:6px;flex:none' }), foot = h('div', { style: 'display:grid;gap:10px;grid-template-columns:minmax(0,1fr)' }), bar = betBar(bet);
  const big = h('div', { style: 'font:900 46px var(--round);font-variant-numeric:tabular-nums' }), small = h('div');
  const graph = h('div.surface', { style: 'position:relative;border-radius:24px;flex:1;min-height:180px;overflow:hidden' }, h('div', { style: 'position:absolute;inset:0;display:grid;place-content:center;text-align:center;pointer-events:none' }, big, small));
  let cashBtn;
  board(graph, (g, w, ht) => {
    const now = performance.now();
    if (running) {
      const m = Math.exp(GROW * (now - start) / 1000);
      cur = Math.min(Math.floor(m * 100) / 100, crashAt);
      if (auto && !cashed && cur >= auto && auto <= crashAt) cash(auto);
      if (m >= crashAt) { cur = crashAt; running = false; crashed = true; buzz(60); hist.prepend(h('span.chip', { style: `height:24px;font-size:12px;line-height:24px;background:${crashAt >= 2 ? 'rgba(48,209,88,.3)' : 'rgba(255,69,58,.3)'}` }, crashAt.toFixed(2) + '×')); render(); }
      if (cashBtn?.isConnected) cashBtn.textContent = 'Cash out ' + fmt(Math.floor(stake * cur));
    }
    big.textContent = cur.toFixed(2) + '×'; big.className = crashed ? 'lose' : cashed ? 'win' : '';
    const t = Math.log(Math.max(1, cur)) / GROW, maxT = Math.max(6, t * 1.15), maxM = Math.max(2, Math.exp(GROW * maxT));
    const pt = s => [20 + (w - 40) * s / maxT, ht - 30 - (ht - 60) * (Math.exp(GROW * s) - 1) / (maxM - 1)];
    g.strokeStyle = 'rgba(255,255,255,.07)'; g.lineWidth = 1;
    for (let k = 1; k <= maxM; k += Math.max(1, Math.ceil(maxM / 8))) { const y = ht - 30 - (ht - 60) * (k - 1) / (maxM - 1); g.beginPath(); g.moveTo(20, y); g.lineTo(w - 20, y); g.stroke(); }
    g.beginPath(); g.moveTo(...pt(0)); for (let i = 1; i <= 80; i++) g.lineTo(...pt(t * i / 80));
    g.strokeStyle = crashed ? '#ff453a' : cashed ? '#30d158' : '#ffd60a'; g.lineWidth = 3; g.stroke();
    emoji(g, crashed ? '💥' : '🚀', ...pt(t), 30);
    if (cashed) emoji(g, '💰', ...pt(Math.log(cashed) / GROW), 20);
  });
  function cash(at) {
    if (!running || cashed) return;
    cashed = at || cur; paid = eco.payout(Math.floor(stake * cashed), stake, 'Crash'); render();
  }
  function render() {
    small.replaceChildren(...[crashed && h('div.res.lose', { style: 'font-size:20px' }, 'crashed.'), cashed && amount(paid, 16, true)].filter(Boolean));
    if (running) foot.replaceChildren(cashed ? h('div.cap.dim', { style: 'height:52px;text-align:center' }, 'cashed out, watching the rest…') : cashBtn = gbtn('Cash out', () => cash()));
    else foot.replaceChildren(h('div.row', { style: 'gap:6px' }, h('span.cap.dim', 'auto'), [0, 1.5, 2, 3, 5, 10].map(a => h('button.chip' + (a === auto ? '.on' : ''), { style: 'padding:0 9px;font-size:13px', onclick: () => { auto = a; render(); } }, a ? a + '×' : 'off'))), bar, gbtn('Launch 🚀', launch));
  }
  function launch() {
    if (running || !eco.bet(bet.v, 'Crash')) return;
    stake = bet.v; crashAt = Math.max(1, Math.floor(0.97 * 1.1 / (1 - Math.random()) * 100) / 100);
    cur = 1; crashed = false; cashed = 0; start = performance.now(); running = true; render();
  }
  root.append(hist, graph, foot);
  render();
  return { key: pressMain(foot) };
}

function double(root) {
  const bet = { v: 50 };
  let value = 0, streak = 0, state = 'idle';
  const mid = h('div.center'), foot = h('div', { style: 'display:grid;gap:10px;grid-template-columns:minmax(0,1fr)' }), bar = betBar(bet);
  function render(bump) {
    mid.replaceChildren(h('div.sub.dim.bold', `streak ${streak} · best ${eco.best('double', streak)}`),
      h('div.h84' + (state === 'lost' ? '.lose' : bump ? '.win.pop' : ''), { style: value > 99999 ? 'font-size:52px' : '' }, state === 'lost' ? '0' : fmt(state === 'idle' ? bet.v : value)), coin(34),
      h('div.serif', { style: 'font-size:20px' }, { idle: 'double or nothing?', on: 'double or nothing?', roll: '…', lost: 'nothing.', cashed: 'cashed out.' }[state]),
      state === 'lost' ? h('div.pop', { style: 'position:absolute;font-size:240px;pointer-events:none' }, '🖕') : '');
    if (state === 'idle') foot.replaceChildren(bar, gbtn('Start', () => { if (eco.bet(bet.v, 'Double or nothing')) { value = bet.v; state = 'on'; render(); } }));
    else if (state === 'on' || state === 'roll') foot.replaceChildren(h('div.btns', gbtn('Double', roll, state === 'roll'), gbtn('Cash out', () => { value = eco.payout(value, bet.v, 'Double or nothing'); state = 'cashed'; render(); }, state === 'roll')));
    else foot.replaceChildren(gbtn('Again', () => { state = 'idle'; streak = 0; render(); }));
  }
  async function roll() {
    state = 'roll'; render();
    $('.h84', mid).animate([{ transform: 'translateX(-6px)' }, { transform: 'translateX(6px)' }], { duration: 90, iterations: 6, direction: 'alternate' });
    await wait(0.6);
    if (Luck.win(0.5)) { value *= 2; streak++; state = 'on'; buzz(15); } else { state = 'lost'; buzz(80); }
    render(true);
  }
  on('coins', root, () => { if (state === 'idle') render(); });
  bar.addEventListener('click', () => { if (state === 'idle') $('.h84', mid).textContent = fmt(bet.v); });
  root.append(mid, foot);
  render();
}

/* ---------- skill ---------- */

function drawSpit(g, x, y, w, ht, plateDown) {
  const cx = x + w / 2, top = plateDown ? y : y + 10, bot = plateDown ? y + ht - 10 : y + ht;
  rr(g, cx - 4, y, 8, ht, 3, '#b3b3b3');
  const wide = w * 0.5, thin = w * 0.36, a = plateDown ? thin : wide, b = plateDown ? wide : thin;
  g.save(); g.beginPath(); g.moveTo(cx - a, top); g.lineTo(cx + a, top); g.lineTo(cx + b, bot); g.lineTo(cx - b, bot); g.closePath();
  const gr = g.createLinearGradient(cx - wide, 0, cx + wide, 0);
  [['0', '#6b3312'], ['.33', '#d18538'], ['.66', '#9e571f'], ['1', '#5c290d']].forEach(([o, c]) => gr.addColorStop(+o, c));
  g.fillStyle = gr; g.fill(); g.clip();
  g.strokeStyle = 'rgba(77,31,8,.55)'; g.lineWidth = 1.4;
  for (let yy = top + 6, i = 0; yy < bot; yy += 9, i++) {
    g.beginPath(); g.moveTo(x, yy); g.quadraticCurveTo(cx, yy + (i % 2 ? -2 : 4), x + w, yy + 2); g.stroke();
    if (i % 3 === 0) { g.fillStyle = 'rgba(51,20,5,.7)'; g.fillRect(cx + (i * 37) % 30 - 15, yy + 1, 4, 3); }
  }
  g.restore();
  const py = plateDown ? y + ht - 10 : y, pg = g.createLinearGradient(0, py, 0, py + 10);
  pg.addColorStop(0, '#ebebeb'); pg.addColorStop(1, '#8c8c8c');
  rr(g, cx - wide - 4, py, (wide + 4) * 2, 10, 4, pg);
}

function overCard(title, coins, best, again) {
  return h('div.overcard.surface.pop', h('div.res', { style: 'font-size:36px' }, title), coins > 0 && amount(coins, 20, true), h('div.bold.dim', 'best ' + best), again);
}

function flappy(root) {
  let st = 'ready', y = 0, v = 0, pipes = [], score = 0, W = 0, H = 0, overAt = 0;
  const hud = h('div.hud');
  const draw = (extra) => hud.replaceChildren(h('div.num', score), ...(extra ? [extra] : []));
  const gapY = () => { const m = Math.min(120, H * 0.14) + 95; return rnd(m, Math.max(m + 1, H - m)); };
  const reset = () => { st = 'ready'; y = H * 0.45; v = 0; pipes = []; score = 0; draw(h('div.serif', { style: 'font-size:22px' }, 'click or press space to fly')); };
  function tap() {
    if (st === 'over') { if (performance.now() - overAt > 450) reset(); return; }
    if (st === 'ready') { st = 'play'; for (let i = 0; i < 4; i++) pipes.push({ x: W + 60 + i * 230, gap: gapY() }); draw(); }
    v = -540; buzz(6);
  }
  function over() {
    st = 'over'; overAt = performance.now(); buzz(70);
    const best = eco.best('flappy', score), won = score * PAY.big;
    eco.earn(won, `Flappy (${score} pipes)`, score >= 10);
    draw(overCard('ouch.', won, best, h('div.serif', 'click to try again')));
  }
  const c = board(root, (g, w, ht, dt) => {
    if (!H || (st === 'ready' && H !== ht)) { W = w; H = ht; reset(); }
    W = w; H = ht;
    const bx = w * 0.28, r = 16;
    if (st === 'play') {
      v += 1700 * dt; y += v * dt;
      for (const p of pipes) { p.x -= 165 * dt; if (!p.done && p.x + 35 < bx) { p.done = true; score++; draw(); } }
      if (pipes[0].x < -70) { pipes.shift(); pipes.push({ x: pipes.at(-1).x + 230, gap: gapY() }); }
      if (y + r > ht || y - r < 0 || pipes.some(p => Math.abs(p.x - bx) < 35 + r && (y - r < p.gap - 95 || y + r > p.gap + 95))) over();
    }
    for (const p of pipes) { drawSpit(g, p.x - 35, -20, 70, p.gap - 95 + 20, true); drawSpit(g, p.x - 35, p.gap + 95, 70, ht - p.gap - 95 + 20, false); }
    g.save(); g.translate(bx, y); g.rotate(clamp(v / 9, -25, 70) * Math.PI / 180); emoji(g, '♿', 0, 0, 40); g.restore();
  });
  c.onpointerdown = tap;
  root.append(hud);
  return { full: true, key: e => ([' ', 'ArrowUp', 'Enter'].includes(e.key)) && (e.repeat || tap(), true) };
}

function stack(root) {
  const COL = ['#8c5226', '#59bf4d', '#e64033', '#bf80d9', '#f7f2e6', '#993380'], LH = 26;
  let layers = [], st = 'ready', spawn = 0, combo = 0, falling = null, W = 0, flash = '', flashAt = 0, cam = 0;
  const hud = h('div.hud');
  const score = () => Math.max(0, layers.length - 1);
  const draw = extra => hud.replaceChildren(h('div.num', score()), h('div.cap.dim', 'best ' + (eco.s.best.stack || 0)), ...(extra ? [extra] : []), flash && performance.now() - flashAt < 700 ? h('div.pop', { style: 'font:800 18px var(--round);color:var(--yellow)' }, flash) : '');
  const reset = () => { const w = W * 0.6; layers = [{ x: (W - w) / 2, w, k: -1 }]; st = 'ready'; combo = 0; falling = null; flash = ''; draw(h('div.serif', { style: 'font-size:20px' }, 'click or press space to drop')); };
  const moving = w => { const range = W - w; if (range <= 0) return 0; const c = ((performance.now() - spawn) / 1000 * (150 + score() * 9)) % (range * 2); return c < range ? c : range * 2 - c; };
  function tap() {
    if (st === 'over') return;
    if (st === 'ready') { st = 'play'; spawn = performance.now(); return draw(); }
    const top = layers.at(-1), k = (layers.length) % COL.length;
    let x = moving(top.w), w = top.w;
    if (Math.abs(x - top.x) < 5) {
      x = top.x; combo++;
      if (combo >= 3) { w = Math.min(W * 0.6, w + 6); x = Math.max(0, top.x - 3); }
      flash = combo > 1 ? `PERFECT ×${combo}` : 'PERFECT'; flashAt = performance.now(); buzz(15); setTimeout(() => st === 'play' && draw(), 750);
    } else {
      combo = 0; flash = '';
      const l = Math.max(x, top.x), r = Math.min(x + w, top.x + top.w);
      if (r <= l) {
        falling = { x, w, k, t: performance.now() }; st = 'over'; buzz(70);
        const s = score(), best = eco.best('stack', s); eco.earn(s * PAY.big, `Döner stack (${s} layers)`, s >= 20);
        return draw(overCard('it fell.', s * PAY.big, best, gbtn('Again', reset)));
      }
      x = l; w = r - l; buzz(6);
    }
    layers.push({ x, w, k }); spawn = performance.now(); draw();
  }
  const c = board(root, (g, w, ht, dt) => {
    if (W !== w) { W = w; reset(); }
    const base = ht - 90; cam += (Math.max(0, layers.length * LH - ht * 0.42) - cam) * Math.min(1, dt * 8);
    const paint = (i, l, dy = 0) => { const yy = base - (i + 1) * LH + cam + dy; if (yy > ht || yy < -30) return; rr(g, l.x, yy, l.w, LH - 2, 8, l.k < 0 ? '#edc780' : COL[l.k]); if (l.w > 10) rr(g, l.x + 4, yy + 3, l.w - 8, 5, 2.5, 'rgba(255,255,255,.25)'); };
    rr(g, 20, base + cam, w - 40, 14, 7, 'rgba(255,255,255,.8)');
    layers.forEach((l, i) => paint(i, l));
    if (st === 'play') { const tw = layers.at(-1).w; paint(layers.length, { x: moving(tw), w: tw, k: layers.length % COL.length }); }
    if (falling) { const t = (performance.now() - falling.t) / 1000; paint(layers.length, falling, 900 * t * t); }
  });
  c.onpointerdown = tap;
  root.append(hud);
  return { full: true, key: e => ([' ', 'Enter', 'ArrowDown'].includes(e.key)) && (e.repeat || (st === 'over' ? reset() : tap()), true) };
}

function snake(root) {
  const CO = 15, RO = 21, D = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] };
  let body, prev, dir, queue, food, score, st, last;
  const scoreEl = h('div', { style: 'text-align:right;font:800 30px/1 var(--round)' }), area = h('div', { style: 'position:relative;flex:1;min-height:0;touch-action:none' }), card = h('div', { style: 'position:absolute;inset:0;display:grid;place-items:center;pointer-events:none' });
  $('.ghead', root).append(scoreEl);
  const label = () => scoreEl.replaceChildren(String(score), h('div.cap.dim', { style: 'font-weight:400' }, 'best ' + (eco.s.best.snake || 0)));
  const place = () => { const free = []; for (let y = 0; y < RO; y++) for (let x = 0; x < CO; x++) if (!body.some(b => b[0] === x && b[1] === y)) free.push([x, y]); food = pick(free) || [0, 0]; };
  function reset() {
    body = [[5, 10], [4, 10], [3, 10]]; prev = body; dir = [1, 0]; queue = []; score = 0; st = 'ready'; last = 0; place(); label();
    card.replaceChildren(h('div.overcard.surface', h('div', { style: 'font:600 24px var(--round)' }, 'press an arrow key'), h('div.cap.dim', { style: 'max-width:220px;text-align:center' }, "or swipe. eat the döner, go through the walls, don't bite yourself")));
  }
  function turn(d) {
    if (st === 'over') return;
    const l = queue.at(-1) || dir;
    if ((d[0] !== l[0] || d[1] !== l[1]) && !(d[0] === -l[0] && d[1] === -l[1]) && queue.length < 2) queue.push(d);
    if (st === 'ready') { st = 'play'; last = performance.now(); card.replaceChildren(); }
  }
  const every = () => Math.max(65, 140 - score * 2.5);
  function step() {
    if (queue.length) dir = queue.shift();
    const n = [(body[0][0] + dir[0] + CO) % CO, (body[0][1] + dir[1] + RO) % RO], eats = n[0] === food[0] && n[1] === food[1];
    if ((eats ? body : body.slice(0, -1)).some(b => b[0] === n[0] && b[1] === n[1])) {
      st = 'over'; buzz(70); const best = eco.best('snake', score); eco.earn(score * PAY.boost, `Snake (${score} eaten)`, score >= 15); label();
      const c = overCard('you crashed.', score * PAY.boost, best, gbtn('Again', reset)); c.style.pointerEvents = 'auto'; return card.replaceChildren(c);
    }
    prev = body; body = [n, ...body]; if (eats) { score++; label(); buzz(10); place(); } else body.pop();
  }
  board(area, (g, w, ht, dt, now) => {
    const c = Math.floor(Math.min(w / CO, ht / RO)), ox = (w - c * CO) / 2, oy = (ht - c * RO) / 2, t0 = performance.now();
    if (st === 'play') while (st === 'play' && t0 - last >= every()) { last += every(); step(); }
    g.save(); g.translate(ox, oy); g.beginPath(); g.roundRect(0, 0, c * CO, c * RO, 18); g.clip(); g.fillStyle = 'rgba(255,255,255,.08)'; g.fillRect(0, 0, c * CO, c * RO);
    g.fillStyle = 'rgba(255,255,255,.035)'; for (let y = 0; y < RO; y++) for (let x = y % 2; x < CO; x += 2) g.fillRect(x * c, y * c, c, c);
    emoji(g, '🥙', (food[0] + 0.5) * c, (food[1] + 0.5) * c, c * 0.85 * (0.9 + 0.12 * Math.sin(now * 5)));
    const t = st === 'play' ? clamp((t0 - last) / every(), 0, 1) : 1;
    const at = i => { const b = body[i], f = [...(prev[i] || prev.at(-1))]; if (b[0] - f[0] > 1) f[0] += CO; else if (f[0] - b[0] > 1) f[0] -= CO; if (b[1] - f[1] > 1) f[1] += RO; else if (f[1] - b[1] > 1) f[1] -= RO; return [(f[0] + (b[0] - f[0]) * t + 0.5) * c, (f[1] + (b[1] - f[1]) * t + 0.5) * c]; };
    for (let i = body.length - 1; i > 0; i--) { const [x, y] = at(i), s = c * 0.86; rr(g, x - s / 2, y - s / 2, s, s, c * 0.3, `rgba(41,107,219,${Math.max(0.45, 1 - i / body.length * 0.55)})`); }
    const [hx, hy] = at(0); g.translate(hx, hy); if (dir[0] < 0) g.scale(-1, 1); emoji(g, '♿', 0, 0, c * 0.95); g.restore();
  });
  let a = null;
  area.onpointerdown = e => { a = [e.clientX, e.clientY]; };
  area.onpointermove = e => { if (!a) return; const dx = e.clientX - a[0], dy = e.clientY - a[1]; if (Math.max(Math.abs(dx), Math.abs(dy)) < 16) return; turn(Math.abs(dx) > Math.abs(dy) ? [Math.sign(dx), 0] : [0, Math.sign(dy)]); a = [e.clientX, e.clientY]; };
  area.onpointerup = area.onpointerleave = () => { a = null; };
  area.append(card); root.append(area); reset();
  const WASD = { w: 'ArrowUp', s: 'ArrowDown', a: 'ArrowLeft', d: 'ArrowRight' };
  return { key: e => { const k = D[e.key] || D[WASD[e.key.toLowerCase()]]; if (k) { turn(k); return true; } if (st === 'over' && (e.key === ' ' || e.key === 'Enter')) { reset(); return true; } } };
}

function g2048(root) {
  const LAD = { 2: '🥬', 4: '🍅', 8: '🥒', 16: '🌶️', 32: '🧀', 64: '🥩', 128: '🍖', 256: '🫓', 512: '🌯', 1024: '🥙', 2048: '👑', 4096: '♿' };
  let tiles = [], score = 0, over = false, moves = 0;
  const pos = (r, c) => `left:${2.4 + c * 24.4}%;top:${2.4 + r * 24.4}%`;
  const field = h('div.b2048', Array.from({ length: 16 }, (_, i) => h('div', { style: pos(i >> 2, i % 4) }))), foot = h('div', { style: 'display:grid;gap:10px;text-align:center' }), scoreEl = h('div', { style: 'text-align:right;font:900 22px var(--round)' });
  $('.ghead', root).append(scoreEl);
  const coins = () => Math.floor(score / 10) * PAY.boost;
  const paint = t => { t.el.style.cssText = pos(t.r, t.c) + `;background:hsla(${29 + Math.log2(t.v) * 25},43%,38%,.9)`; t.el.replaceChildren(h('b', LAD[t.v] || '♿'), t.v); };
  const add = () => { const free = []; for (let i = 0; i < 16; i++) if (!tiles.some(t => t.r * 4 + t.c === i)) free.push(i); if (!free.length) return; const s = pick(free), t = { v: Math.random() < 0.9 ? 2 : 4, r: s >> 2, c: s % 4, el: h('div.t.pop') }; paint(t); tiles.push(t); field.append(t.el); };
  const label = () => { scoreEl.replaceChildren(String(score), h('div.cap.dim', { style: 'font-weight:400' }, 'best ' + Math.max(score, eco.s.best['2048'] || 0)));
    foot.replaceChildren(over ? h('div.serif', { style: 'font-size:26px' }, 'no moves left.') : h('div.cap.dim', 'arrow keys or drag to slide. same ingredients merge. paid when you finish.'), over ? h('div', amount(over, 18, true)) : '', over ? gbtn('New game', fresh) : gbtn('Finish & cash in', () => { pay(); fresh(); }, !score)); };
  const pay = () => { eco.best('2048', score); const c = coins(); if (score) eco.earn(c, `Döner 2048 (${score})`, score >= 2000); return c; };
  function fresh() { tiles.forEach(t => t.el.remove()); tiles = []; score = 0; over = false; moves++; add(); add(); label(); }
  function move(dr, dc) {
    if (over) return;
    let moved = false; const keep = [];
    for (let line = 0; line < 4; line++) {
      let cells = [0, 1, 2, 3].map(i => dr ? [i, line] : [line, i]); if (dr > 0 || dc > 0) cells.reverse();
      const row = cells.map(([r, c]) => tiles.find(t => t.r === r && t.c === c)).filter(Boolean), out = []; let merged = false;
      for (const t of row) { const l = out.at(-1); if (l && l.v === t.v && !merged) { l.v *= 2; score += l.v; merged = moved = true; l.hit = true; const [r, c] = cells[out.length - 1]; t.r = r; t.c = c; t.el.style.left = 2.4 + c * 24.4 + '%'; t.el.style.top = 2.4 + r * 24.4 + '%'; t.el.style.zIndex = 0; setTimeout(() => t.el.remove(), 120); } else { out.push(t); merged = false; } }
      out.forEach((t, i) => { const [r, c] = cells[i]; if (t.r !== r || t.c !== c) moved = true; t.r = r; t.c = c; keep.push(t); });
    }
    if (!moved) return;
    tiles = keep; for (const t of tiles) { paint(t); if (t.hit) { t.hit = false; t.el.animate([{ transform: 'scale(1.18)' }, { transform: 'none' }], 180); } }
    buzz(6); add();
    const v = Array(16).fill(0); tiles.forEach(t => { v[t.r * 4 + t.c] = t.v; });
    if (tiles.length === 16 && !v.some((x, i) => (i % 4 < 3 && v[i + 1] === x) || (i < 12 && v[i + 4] === x))) { over = pay() || 1; }
    label();
  }
  let a = null;
  field.onpointerdown = e => { a = [e.clientX, e.clientY]; try { field.setPointerCapture(e.pointerId); } catch { /* gone */ } };
  field.onpointerup = e => { if (!a) return; const dx = e.clientX - a[0], dy = e.clientY - a[1]; a = null; if (Math.max(Math.abs(dx), Math.abs(dy)) > 18) Math.abs(dx) > Math.abs(dy) ? move(0, Math.sign(dx)) : move(Math.sign(dy), 0); };
  root.append(h('div.center', h('div.serif', { style: 'font-size:28px' }, 'döner 2048'), h('div', { style: 'font-size:16px;letter-spacing:3px' }, Object.values(LAD).join('')), h('div', { style: 'width:100%' }, field)), foot);
  fresh();
  const K = { ArrowUp: [-1, 0], ArrowDown: [1, 0], ArrowLeft: [0, -1], ArrowRight: [0, 1] };
  return { key: e => K[e.key] && (move(...K[e.key]), true), end: () => { if (!over && score) pay(); } };
}

/* ---------- just for fun ---------- */

function eightBall(root) {
  const A = ['It is certain.', 'It is decidedly so.', 'Without a doubt.', 'Yes, definitely.', 'You may rely on it.', 'As I see it, yes.', 'Most likely.', 'Outlook good.', 'Yes.', 'Signs point to yes.', 'Reply hazy, try again.', 'Ask again later.', 'Better not tell you now.', 'Cannot predict now.', 'Concentrate and ask again.', "Don't count on it.", 'My reply is no.', 'My sources say no.', 'Outlook not so good.', 'Very doubtful.', 'habibi'];
  const text = h('div', { style: 'height:90px;display:grid;place-items:center' }, h('div.serif.dim', { style: 'font-size:18px' }, 'ask something, then click the ball')), eye = h('div', h('b', '8')), ball = h('button.ball', { 'aria-label': 'Shake the ball', onclick: ask }, eye);
  let busy = false, last;
  async function ask() {
    if (busy) return; busy = true; text.replaceChildren(); eye.replaceChildren(); ball.classList.add('shake'); buzz(60); await wait(1.2);
    ball.classList.remove('shake'); let a; do a = pick(A); while (a === last); last = a; eye.replaceChildren(h('s.pop')); text.replaceChildren(h('div.fade', { style: 'font:600 30px var(--serif)' }, a)); eco.addXP(1); busy = false;
  }
  root.append(h('div.center', { style: 'gap:34px' }, text, ball));
  return { key: e => (e.key === ' ' || e.key === 'Enter') && (ask(), true) };
}

function ticTacToe(root) {
  const L = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]], M = ['♿', '🥙'], wins = [0, 0];
  let turn = 0, starter = 0, done = false, cells = Array(9).fill(null);
  const score = h('div', { style: 'font:700 22px var(--round)' }), msg = h('div', { style: 'height:54px;display:grid;place-items:center' }), foot = h('div', { style: 'height:52px' }), btns = cells.map((_, i) => h('button.surface.plop', { 'aria-label': 'Cell ' + (i + 1), onclick: () => tap(i) }));
  const say = () => { score.textContent = `${M[0]} ${wins[0]}   –   ${wins[1]} ${M[1]}`; if (!done) msg.replaceChildren(h('div.serif', { style: 'font-size:22px' }, `${M[turn]}'s turn`)); };
  function tap(i) {
    if (done || cells[i] != null) return;
    cells[i] = turn; btns[i].replaceChildren(h('span.pop', { style: 'display:block' }, M[turn])); buzz(6);
    const line = L.find(l => l.every(k => cells[k] === turn));
    if (line) { done = true; wins[turn]++; line.forEach(k => btns[k].classList.add('w')); msg.replaceChildren(h('div.res.pop', { style: 'font-size:38px' }, `${M[turn]} Won!!!`)); } else if (cells.every(c => c != null)) { done = true; msg.replaceChildren(h('div.res.pop', { style: 'font-size:38px' }, 'Draw.')); } else turn = 1 - turn;
    if (done) foot.append(gbtn('Play again', () => { starter = turn = 1 - starter; done = false; cells.fill(null); btns.forEach(b => { b.replaceChildren(); b.classList.remove('w'); }); foot.replaceChildren(); say(); }));
    say();
  }
  root.append(h('div.center', { style: 'gap:18px' }, score, msg, h('div.ttt', btns), h('div.cap.dim', 'two players, one screen')), foot); say();
}

/* ---------- wallet ---------- */

function wallet(root) {
  const page = h('div.scroll', { style: 'flex:1;margin:0 -16px;padding:0 16px 30px' });
  const draw = () => {
    const p = eco.progress(), daily = eco.daily;
    page.replaceChildren(
      h('div.panel.surface', { style: 'text-align:center;display:grid;justify-items:center;gap:6px' }, coin(64), h('div', { style: 'font:900 44px/1.1 var(--round)' }, fmt(eco.balance)), h('div.sub.dim', '♿ coins')),
      h('div.panel.surface.row', { style: 'gap:12px' }, h('div.grow', h('b', 'Daily bonus'), h('div.cap.dim', daily ? 'Come back every day for more.' : `Claimed. Come back tomorrow (streak ${eco.s.streak}).`)), h('button.chip.plop', { style: daily ? 'background:rgba(48,209,88,.6);height:40px;border-radius:20px' : 'height:40px;border-radius:20px', disabled: !daily, onclick: () => eco.claim() }, daily ? `Claim ${daily}` : 'Done')),
      h('div.panel.surface', h('b', `Level ${p.level} · ${eco.rank[2]} ${eco.rank[1]}`), h('div', { style: 'height:8px;border-radius:4px;background:rgba(255,255,255,.15);margin:10px 0 6px;overflow:hidden' }, h('div', { style: `height:100%;width:${p.have / p.need * 100}%;background:var(--yellow)` })), h('div.cap.dim', `${fmt(p.have)} of ${fmt(p.need)} XP`)),
      h('div.panel.surface', h('h3', 'Transactions'), eco.s.history.length ? eco.s.history.slice(0, 40).map(t => h('div.row', { style: 'padding:8px 0;gap:10px' }, h('span.grow.clip.sub', t.text), h('b.sub', { style: `font-family:var(--round);color:${t.amount > 0 ? 'var(--green)' : 'var(--dim)'}` }, (t.amount > 0 ? '+' : '−') + fmt(Math.abs(t.amount))))) : h('div.sub.dim', 'Nothing yet. Play a game or listen to music: 1 coin a minute.')));
  };
  root.append(page); draw(); on('coins', root, draw);
}

/* ---------- what's on the games screen ---------- */

const em = e => h('span.em', { style: 'font-size:48px' }, e);
const card = (l, s, st) => h('i', { style: `position:absolute;width:34px;height:48px;border-radius:5px;background:#fff;color:${s === '♥' ? '#d11' : '#000'};font:700 14px/1.2 var(--serif);text-align:center;padding-top:6px;box-shadow:0 2px 5px rgba(0,0,0,.4);${st}` }, l, h('br'), s);
const GAMES = {
  slots: ['Slots', slots, () => em('🎰')],
  blackjack: ['Blackjack', blackjack, () => h('span', { style: 'position:absolute;inset:0' }, card('K', '♥', 'left:22%;top:26%;rotate:-12deg'), card('A', '♠', 'left:46%;top:26%;rotate:10deg'))],
  coin: ['Coin flip', coinFlip, () => coin(60, true)],
  mines: ['Mines', mines, () => h('span', { style: 'font-size:26px;line-height:1.2;text-align:center' }, '🥙💣', h('br'), '💣🥙')],
  crash: ['Crash', crash, () => em('🚀')],
  double: ['Double/nothing', double, () => h('span', { style: 'font:900 21px var(--round)' }, '2x/🖕')],
  flappy: ['Flappy', flappy, () => { const c = h('canvas', { width: 200, height: 200, style: 'position:absolute;inset:0;width:100%;height:100%;border-radius:24px' }), g = c.getContext('2d'); g.scale(2, 2); drawSpit(g, 60, -10, 26, 42, true); drawSpit(g, 60, 72, 26, 42, false); emoji(g, '♿', 34, 50, 32); return c; }],
  stack: ['Döner stack', stack, () => h('span', ['#e64033 44 0', '#59bf4d 52 6', '#8c5226 56 0', '#edc780 60 0'].map(s => { const [c, w, x] = s.split(' '); return h('i', { style: `display:block;height:10px;margin:2px auto;border-radius:4px;background:${c};width:${w}px;translate:${x}px` }); }))],
  snake: ['Snake', snake, () => h('span.row', { style: 'gap:2px;font-size:19px' }, h('i', { style: 'width:13px;height:13px;border-radius:4px;background:#296bdb' }), h('i', { style: 'width:13px;height:13px;border-radius:4px;background:#296bdb' }), '♿🥙')],
  g2048: ['Döner 2048', g2048, () => h('span', { style: 'display:grid;grid-template-columns:30px 30px;gap:3px;font-size:16px;text-align:center;line-height:30px' }, [...'🍅🥩🥬🥙'].map(x => h('i', { style: 'background:rgba(89,51,153,.8);border-radius:6px;font-style:normal' }, x)))],
  eight: ['8-ball', eightBall, () => em('🎱')],
  ttt: ['Tic-tac-toe', ticTacToe, () => h('span', { style: 'display:grid;grid-template-columns:repeat(3,20px);gap:1px;background:rgba(255,255,255,.35);font-size:13px;text-align:center;line-height:20px' }, ['♿', '', '🥙', '', '♿', '', '🥙', '', '♿'].map(x => h('i', { style: 'background:#141416;font-style:normal;height:20px' }, x)))]
};
/* Tiles that only work in the real app: shown dimmed. */
const ONLY_IN_APP = {
  apps: [['🛍️', 'Shop'], ['🎯', 'Missions'], ['🎖️', 'VIP'], ['🧄', 'Duel'], ['🤞', 'Bet on me'], ['🦊', 'Pet'], ['🧅', 'Boss'], ['📔', 'Diary'], ['📈', 'Stocks'], ['🏦', 'Bank'], ['🎟️', 'Lotto'], ['🏘️', 'Estate'], ['💹', 'Crypto'], ['😈', 'Rivals'], ['🏆', 'Trophies'], ['🦹', 'Heist']],
  casino: [['🎯', 'Roulette'], ['🎰', 'Giant slots'], ['🎰', 'Multi slots'], ['🔫', 'Russian roulette'], ['🃏', 'Hi-Lo'], ['🧅', 'Onion tower'], ['📶', 'Limbo'], ['🎲', 'Dice'], ['🟡', 'Plinko'], ['🂡', 'Video poker'], ['🥤', 'Shell game'], ['🔥', 'Hot potato'], ['🎡', 'Wheel'], [null, 'Coin pusher'], ['🥙', 'Döner derby'], ['🌷', 'Pachinko'], ['🎲', 'Craps'], ['🚗', 'Street crossing']],
  skill: [['💨', 'Endless roller'], ['🧱', 'Döner drop'], ['🫓', 'Döner catch'], ['🎵', 'Guess the song'], ['🥠', 'Fortune cookie'], ['🧑‍🍳', 'Döner rush'], ['🔪', 'Meat slicer'], ['❓', 'Cover memory'], ['🔐', 'Lock picker'], ['🏀', 'Basketball'], ['🧴', 'Sauce aim'], ['🧅', 'Onion juggling'], ['🌀', 'Tilt maze'], ['🍢', 'Spit spinner'], ['👾', 'Onion invaders'], ['🥛', 'Perfect pour'], ['🥙', 'Döner jumper']],
  fun: [['🔢', '123'], ['🪞', 'Magic mirror'], ['🥙', 'Döner clicker']]
};
