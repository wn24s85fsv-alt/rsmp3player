'use strict';
/* The Clawd theme's pet. He walks along the top of the player bar as the song plays (his place is the place in the
   song, dragging him seeks), hops to the bass and watches the mouse. A second one peeks over the big cover. */

const clawd = (() => {
  // one rect per block of pixels: x, y, width, height
  const px = (list, fill) => list.map(([x, y, w, t]) => `<rect x="${x}" y="${y}" width="${w}" height="${t}"${fill ? ` fill="${fill}"` : ''}/>`).join('');
  const both = f => f(5) + f(12);
  const BODY = `<svg viewBox="0 0 18 14" shape-rendering="crispEdges" aria-hidden="true">
    <g fill="#b85c3f"><g class="leg a">${px([[4, 11, 1, 2], [11, 11, 1, 2]])}</g><g class="leg b">${px([[6, 11, 1, 2], [13, 11, 1, 2]])}</g></g>
    <g fill="#d97757">${px([[3, 3, 12, 8]])}<g class="arm l">${px([[1, 7, 2, 2]])}</g><g class="arm r">${px([[15, 7, 2, 2]])}</g></g>
    <g class="eyes"><g class="e-open" fill="#191817">${both(x => px([[x, 5, 1, 2]]))}</g>
      <g class="e-sleep" fill="#191817">${both(x => px([[x - .5, 6.5, 2, .5]]))}</g>
      <g class="e-love" fill="#ffe3d6">${both(x => px([[x - 1, 4.5, 1, 1], [x + 1, 4.5, 1, 1], [x - 1, 5.5, 3, 1], [x, 6.5, 1, 1]]))}</g>
      <g class="e-dizzy" fill="#191817">${both(x => px([[x - 1, 4.5, 1, 1], [x + 1, 4.5, 1, 1], [x, 5.5, 1, 1], [x - 1, 6.5, 1, 1], [x + 1, 6.5, 1, 1]]))}</g></g>
    <g class="phones">${px([[3, 2, 12, 1], [2, 3, 1, 1], [15, 3, 1, 1]], '#faf9f5')}${px([[1, 4, 2, 3], [15, 4, 2, 3]], '#e8e4d8')}</g></svg>`;
  const SAY = ['hey.', 'that tickles.', "i'm walking here.", 'döner break?', 'no thoughts, just bass.', 'mit alles, bitte.', 'one more song.', 'sideways is the only way.', 'did you circle me? i get dizzy.', '♿', '🧅'];
  const WORDS = ['vibing…', 'noodling…', 'scuttling…', 'marinating…', 'grooving…', 'simmering…', 'crab-walking…', 'döner-ing…', 'bopping…', 'percolating…'];
  const pick = (list, not) => { const l = list.filter(x => x !== not); return l[Math.floor(Math.random() * l.length)]; };
  const calm = matchMedia('(prefers-reduced-motion: reduce)');

  const make = cls => h('div.clawd' + cls, h('div.clawd-in', { html: BODY }));
  const pet = make('.pet'), peek = make('.peek'), bubble = h('div.bubble.serif');
  const walker = h('div.walker', bubble, pet), strip = h('div.strip', { 'aria-hidden': 'true' }, h('div.trail'), walker);
  let active = false, drag = null, moodTimer, sayTimer, napTimer, said = '', word = WORDS[0], wordFor = null;

  function mood(name, ms) {
    clearTimeout(moodTimer);
    for (const c of [pet, peek]) c.dataset.mood = name;
    if (ms) moodTimer = setTimeout(() => mood(''), ms);
  }
  function say(text, ms = 1900) {
    bubble.textContent = text; bubble.classList.add('on');
    clearTimeout(sayTimer);
    sayTimer = setTimeout(() => bubble.classList.remove('on'), ms);
  }
  const jump = () => { if (!calm.matches) pet.animate([{ transform: 'none' }, { transform: 'translateY(-20px)', easing: 'ease-in' }, { transform: 'none' }], { duration: 380, easing: 'ease-out' }); };
  /** He naps when the music is off and the mouse rests. */
  function awake() {
    if (pet.dataset.mood === 'sleep') mood('');
    clearTimeout(napTimer);
    if (active && !player.playing) napTimer = setTimeout(() => { if (!drag) mood('sleep'); }, 20000);
  }

  /* ---------- where he stands ---------- */
  const place = p => { strip.style.setProperty('--at', clamp(p, 0, 1)); };
  function walk() {
    if (!active || drag?.moved) return;
    place(player.track ? (player.duration ? player.time / player.duration : 0) : 0.5);
  }

  /* ---------- eyes ---------- */
  let mouse = null, looking = false, spin = 0, angle = null, spinAt = 0;
  function look() {
    looking = false;
    for (const c of [pet, peek]) {
      const r = c.getBoundingClientRect();
      if (!r.width) continue;
      let x = 0, y = 0;
      if (mouse) {
        const dx = mouse.x - (r.left + r.width / 2), dy = mouse.y - (r.top + r.height * .45), far = Math.hypot(dx, dy) || 1, k = Math.min(1, far / 60);
        x = Math.round(dx / far * k * 4) / 2; y = Math.round(dy / far * k * 3) / 2;
      }
      c.style.setProperty('--ex', x + 'px'); c.style.setProperty('--ey', y + 'px');
    }
  }
  const lookSoon = () => { if (!looking) { looking = true; requestAnimationFrame(look); } };
  /** Circling him with the mouse makes him dizzy. */
  function circle(e) {
    const r = pet.getBoundingClientRect(), dx = e.clientX - (r.left + r.width / 2), dy = e.clientY - (r.top + r.height / 2), far = Math.hypot(dx, dy);
    if (far > 190 || far < 8 || e.timeStamp - spinAt > 700) { spin = 0; angle = null; }
    spinAt = e.timeStamp;
    const a = Math.atan2(dy, dx);
    if (angle != null) { let d = a - angle; if (d > Math.PI) d -= 2 * Math.PI; if (d < -Math.PI) d += 2 * Math.PI; spin += d; }
    angle = a;
    if (Math.abs(spin) > Math.PI * 5) { spin = 0; mood('dizzy', 2800); say('whoa…', 2600); }
  }
  addEventListener('pointermove', e => {
    if (!active) return;
    mouse = { x: e.clientX, y: e.clientY };
    lookSoon(); awake();
    if (!drag) circle(e);
  });
  document.documentElement.addEventListener('pointerleave', () => { mouse = null; if (active) lookSoon(); });

  /* ---------- poke him or carry him to another place in the song ---------- */
  pet.addEventListener('pointerdown', e => {
    if (e.button) return;
    e.preventDefault(); pet.setPointerCapture(e.pointerId);
    drag = { x: e.clientX, moved: false, to: 0 };
  });
  pet.addEventListener('pointermove', e => {
    if (!drag || (!drag.moved && Math.abs(e.clientX - drag.x) < 5) || !player.track) return;
    drag.moved = true; strip.classList.add('held');
    const r = strip.getBoundingClientRect(), w = pet.offsetWidth;
    drag.to = clamp((e.clientX - r.left - w / 2) / (r.width - w), 0, 1);
    place(drag.to); say(mmss(drag.to * player.duration));
  });
  const drop = ok => () => {
    if (!drag) return;
    const d = drag; drag = null; strip.classList.remove('held');
    if (d.moved) { if (ok) player.seek(d.to * player.duration); walk(); } else if (ok) { mood(''); jump(); say(said = pick(SAY, said)); }
  };
  pet.addEventListener('pointerup', drop(true)); pet.addEventListener('pointercancel', drop(false));

  /* ---------- hopping to the bass ---------- */
  let frame = 0, usual = 0, hop = 0, bins = null;
  function dance() {
    frame = 0;
    if (!active || !player.playing || !player.ears || calm.matches) { app.style.removeProperty('--hop'); hop = 0; return; }
    bins ??= new Uint8Array(player.ears.frequencyBinCount);
    player.ears.getByteFrequencyData(bins);
    const bass = (bins[1] + bins[2] + bins[3]) / 765;
    usual += (bass - usual) * .05;
    hop = Math.max(clamp((bass - usual) * 5, 0, 1), hop * .86);
    app.style.setProperty('--hop', hop.toFixed(2));
    frame = requestAnimationFrame(dance);
  }

  on('time', walk);
  on('state', () => { if (!active) return; awake(); if (!frame) dance(); });
  on('track', () => {
    if (player.path !== wordFor) { word = pick(WORDS, word); if (active && wordFor) jump(); wordFor = player.path; }
    walk();
  });
  on('fav', () => { if (active && player.path && player.isFav(player.path)) { mood('love', 2400); say('good taste.'); } });
  addEventListener('resize', () => { if (active) lookSoon(); });

  return {
    strip, peek,
    /** The home screen's greeting. */
    hello: () => active && player.playing ? '✻ ' + word : 'welcome back.',
    show(yes) {
      if (yes === active) return;
      active = yes;
      if (yes) { walk(); lookSoon(); awake(); if (!frame) dance(); } else { clearTimeout(napTimer); mood(''); bubble.classList.remove('on'); }
    }
  };
})();
