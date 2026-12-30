'use strict';
/* The moving backgrounds: northern lights and a rainy neon city that follow the music, and the user's own looping video.
   Only the one that is on does any work, and both rest while the window is minimized. */

const scenes = (() => {
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  const sky = h('canvas.sky'), lights = h('canvas.lights'), star = h('b.star'), video = h('video.clip-bg', { muted: true, loop: true, playsinline: true, disablepictureinpicture: true });
  const hills = h('div.hills', { html: '<svg viewBox="0 0 1200 200" preserveAspectRatio="none" aria-hidden="true"><path fill="#07131d" d="M0 120 90 84l70 26 120-66 95 58 80-24 130 62 125-78 90 40 110-66 105 74 85-30 100 44V200H0z"/><path fill="#03090f" d="M0 160l130-34 110 26 150-46 140 50 120-22 160 34 130-52 120 40 140-22V200H0z"/></svg>' });
  const el = h('div.scene-bg', { 'aria-hidden': 'true' }, sky, lights, star, hills, video);
  video.muted = true; // the attribute alone doesn't mute a video made by a script
  let theme = '', seen = true;

  /* ---------- northern lights ---------- */
  const VERTEX = 'attribute vec2 p; void main() { gl_Position = vec4(p, 0., 1.); }';
  const FRAGMENT = `precision highp float;
    uniform vec2 size; uniform float t, bass, mid, treble;
    float rnd(float x) { return fract(sin(x * 127.1) * 43758.5453); }
    float wave(float x) { float i = floor(x), f = fract(x); f = f * f * (3. - 2. * f); return mix(rnd(i), rnd(i + 1.), f); }
    void main() {
      vec2 p = gl_FragCoord.xy / size; float x = p.x * clamp(size.x / size.y, .8, 2.4);
      vec3 sum = vec3(0.);
      for (int i = 0; i < 3; i++) {
        float n = float(i), at = x + n * 7.3;
        float fold = wave(at * 1.6 + t * .11 + n) + .45 * wave(at * 4.1 - t * .17);
        float foot = .34 + n * .13 + (fold - .7) * .3;            // the lower edge of the curtain
        float up = p.y - foot, tall = .2 + .1 * wave(at * 2.3 - t * .2) + .16 * bass;
        float glow = smoothstep(-.035, .02, up) * exp(-max(up, 0.) / tall);
        float rays = .5 + .5 * wave(at * 26. + fold * 9. + t * .5) + (.25 + treble) * wave(at * 71. - t * .9) - .2;
        float patchy = smoothstep(.15, .8, wave(at * 1.1 - t * .07 + n * 3.));
        float h = clamp(up / (tall * 1.8), 0., 1.);
        vec3 low = mix(vec3(.12, 1., .55), vec3(.1, .85, .85), n * .4), high = 1.5 * mix(vec3(.45, .25, 1.), vec3(1., .25, .65), .5 * n * mid + .2 * n);
        sum += mix(low, high, smoothstep(.05, .85, h)) * glow * rays * patchy * (.62 - n * .12) * (.75 + .9 * bass);
      }
      sum *= smoothstep(1.05, .7, p.y);
      sum = 1. - exp(-sum * 1.35);
      sum += (rnd(dot(gl_FragCoord.xy, vec2(.7, 1.3)) + fract(t)) - .5) / 200.;   // no stripes in the dark parts
      gl_FragColor = vec4(max(sum, 0.), 1.);
    }`;
  /* ---------- neon rain: a city at night behind a wet window ---------- */
  const CITY = `precision highp float;
    uniform vec2 size; uniform float t, bass, mid, treble, flash;
    float rnd(vec2 p) { p = fract(p * vec2(.1031, .1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 43.17); }
    vec3 neon(float k) { return k < .3 ? vec3(1., .16, .55) : k < .58 ? vec3(.1, .85, 1.) : k < .8 ? vec3(.62, .28, 1.) : vec3(1., .62, .25); }
    vec3 city(vec2 p) {
      vec3 c = mix(vec3(.30, .07, .30), vec3(.02, .02, .08), smoothstep(.1, .85, p.y)) * (.8 + .5 * bass);
      c += vec3(.45, .5, .8) * flash * (.35 + .65 * p.y);
      for (int i = 0; i < 3; i++) {
        float n = float(i), wide = .075 + n * .045, x = p.x / wide + n * 17.3, id = floor(x), fx = fract(x);
        float r = rnd(vec2(id, n + 3.)), top = .74 - n * .17 - r * .26 + .04 * step(.7, r) * step(abs(fx - .5), .2);
        vec3 glow = neon(rnd(vec2(id, n + 9.)));
        if (p.y < top) {
          vec3 wall = mix(vec3(.10, .05, .15), vec3(.015, .015, .035), n * .5) + vec3(.1, .11, .17) * flash * (1. - n * .35);
          vec2 g = vec2(fx * (5. + n * 2.), p.y * (62. - n * 14.)), cell = floor(g), f = fract(g);
          float k = rnd(cell + vec2(id * 13.7, n * 41.)), lit = step(.62, k) * step(.2, f.x) * step(f.x, .8) * step(.25, f.y) * step(f.y, .78);
          float beat = k > .9 ? 2.2 * bass : k > .8 ? 1.6 * mid : k > .74 ? 2. * treble : .25;   // each window has its own instrument
          vec3 lamp = mix(vec3(1., .72, .4), glow, step(.72, k));
          c = wall + lamp * lit * (.16 + beat) * (.5 + n * .22);
          float strip = step(.72, rnd(vec2(id, n + 21.)));                                       // neon tubes down some corners
          c += glow * strip * (.55 + 1.1 * bass) * (exp(-abs(fx - .07) * 40.) + .25 * exp(-abs(fx - .07) * 7.));
          c += glow * exp(-(top - p.y) * 130.) * (.12 + .6 * bass);
          c += vec3(.32, .06, .30) * (1. - n * .33) * exp(-p.y * 3.2) * .5;                        // mist in the streets
        } else c += glow * exp(-(p.y - top) * 26.) * .07 * (1. + 3. * bass);
      }
      return c;
    }
    /** Drops running down the glass: how far they bend the view, and how wet the spot is. */
    vec3 drops(vec2 p, float n) {
      vec2 g = p * vec2(n, n * .32); float id = floor(g.x), speed = .1 + .12 * rnd(vec2(id, n));
      g.y += t * speed + rnd(vec2(id, n + 5.)) * 9.;
      vec2 cell = vec2(id, floor(g.y)), f = fract(g) - .5; float r = rnd(cell + n);
      if (r < .45) return vec3(0.);
      float s = t * .4 + r * 40.; f.x -= (r - .72) * .9 + .05 * sin(f.y * 9. + r * 30.);
      float y = f.y + .22 - .1 * sin(s + sin(s * 2.)); vec2 d = vec2(f.x, y * 3.1);
      float drop = smoothstep(.17, .08, length(d)), trail = smoothstep(.05, .015, abs(f.x)) * smoothstep(0., .06, y) * smoothstep(.62, .05, y);
      return vec3(d * drop * -1.5 + vec2(f.x * trail * -1.2, 0.), max(drop, trail * .5));
    }
    void main() {
      vec2 p = gl_FragCoord.xy / size; p.x *= size.x / size.y;
      vec3 a = drops(p, 9.), b = drops(p + 3.7, 17.); float wet = max(a.z, b.z);
      vec3 c = city(p + a.xy * .55 + b.xy * .3);
      for (int i = 0; i < 2; i++) {                                                               // rain in the air
        float n = float(i); vec2 q = vec2((p.x + p.y * .07) * (70. + n * 60.), p.y * (1.7 + n) + t * (2.6 + n));
        q.y += rnd(vec2(floor(q.x), n)) * 7.; float r = rnd(floor(q) + n * 9.);
        c += vec3(.5, .55, .8) * step(.72, r) * smoothstep(.5, .1, abs(fract(q.x) - .5)) * smoothstep(0., .5, fract(q.y)) * step(fract(q.y), .55) * (.10 + .14 * treble + .3 * flash);
      }
      c += wet * vec3(.035, .04, .06);
      gl_FragColor = vec4(1. - exp(-c * 1.25), 1.);
    }`;
  /** Lightning: only in the sky, soft, and never twice within seven seconds. */
  let flash = 0, struck = 0;
  function strike(now) { if (calm.matches || now - struck < 7000) return; struck = now; flash = 1; }

  let gl = null, at = {}, drawn = '', frame = 0, last = 0, clock = Math.random() * 500, bins = null;
  const level = { bass: 0, mid: 0, treble: 0 }; let usual = 0;

  function setup() {
    gl = lights.getContext('webgl', { alpha: false, antialias: false, powerPreference: 'low-power' });
    if (!gl) return; // the drawn sky stays
    drawn = theme;
    const program = gl.createProgram();
    for (const [type, code] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, theme === 'city' ? CITY : FRAGMENT]]) { const s = gl.createShader(type); gl.shaderSource(s, code); gl.compileShader(s); gl.attachShader(program, s); }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) { if (!gl.isContextLost()) console.error(theme + ': ' + gl.getProgramInfoLog(program)); gl = null; return; }
    gl.useProgram(program);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const p = gl.getAttribLocation(program, 'p'); gl.enableVertexAttribArray(p); gl.vertexAttribPointer(p, 2, gl.FLOAT, false, 0, 0);
    at = Object.fromEntries(['size', 't', 'bass', 'mid', 'treble', 'flash'].map(n => [n, gl.getUniformLocation(program, n)]));
  }
  /** The lights are soft, so they are drawn small and stretched. The stars are drawn once, sharp. */
  function resize() {
    const w = innerWidth, t = innerHeight, k = devicePixelRatio || 1, soft = theme === 'city' ? Math.min(k, 1600 / w) : Math.min(1, 1100 / w);
    lights.width = Math.round(w * soft); lights.height = Math.round(t * soft);
    gl?.viewport(0, 0, lights.width, lights.height);
    if (theme === 'city') return;
    sky.width = Math.round(w * k); sky.height = Math.round(t * k);
    const g = sky.getContext('2d');
    g.scale(k, k);
    for (let i = 0; i < w * t / 4200; i++) {
      const size = Math.random() ** 3 * 1.3 + .4;
      g.fillStyle = `rgba(${Math.random() < .3 ? '190,215,255' : '255,255,255'},${(.25 + Math.random() * .65).toFixed(2)})`;
      g.beginPath(); g.arc(Math.random() * w, Math.random() ** 1.3 * t, size, 0, 7); g.fill();
    }
  }
  /** Loudness of a few frequency bands, 0 to 1. The bass only counts what sticks out, so every kick shows. */
  function listen(dt) {
    let b = 0, m = 0, h = 0;
    if (player.playing && player.ears && !calm.matches) {
      bins ??= new Uint8Array(player.ears.frequencyBinCount);
      player.ears.getByteFrequencyData(bins);
      const mean = (from, to) => { let s = 0; for (let i = from; i < to; i++) s += bins[i]; return s / (to - from) / 255; };
      const low = mean(1, 4);
      usual += (low - usual) * Math.min(1, dt * 3);
      b = clamp((low - usual) * 4 + low * .3, 0, 1); m = mean(6, 40); h = mean(60, 200);
    }
    const ease = (name, v, up, down) => { level[name] += (v - level[name]) * Math.min(1, dt * (v > level[name] ? up : down)); };
    ease('bass', b, 22, 4); ease('mid', m, 6, 2); ease('treble', h, 12, 4);
  }
  function draw(now) {
    frame = requestAnimationFrame(draw);
    if (now - last < 15) return; // 60 a second is plenty on fast screens
    const dt = Math.min(.1, (now - last) / 1000); last = now;
    listen(dt);
    clock += dt * (calm.matches ? .25 : .7 + 1.6 * level.mid);
    if (theme === 'city' && level.bass > .8) strike(now);
    flash = Math.max(0, flash - dt * (.6 + flash * 2.2));
    if (!gl) return;
    gl.uniform1f(at.flash, flash);
    gl.uniform2f(at.size, lights.width, lights.height); gl.uniform1f(at.t, clock);
    for (const n of ['bass', 'mid', 'treble']) gl.uniform1f(at[n], level[n]);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
  lights.addEventListener('webglcontextlost', e => { e.preventDefault(); gl = null; });
  lights.addEventListener('webglcontextrestored', () => { setup(); resize(); });
  /** A shooting star for every new song. */
  function shoot() {
    if (calm.matches) return;
    const x = innerWidth * (.35 + Math.random() * .55), y = innerHeight * (.05 + Math.random() * .2), far = 260 + Math.random() * 200;
    star.animate([{ transform: `translate(${x}px, ${y}px) rotate(152deg) scaleX(.2)`, opacity: 0 }, { opacity: 1, offset: .3 }, { transform: `translate(${x - far}px, ${y + far * .53}px) rotate(152deg) scaleX(1)`, opacity: 0 }], { duration: 900, easing: 'ease-out' });
  }

  /* ---------- your own video ---------- */
  let url = null, token = 0;
  function unload() { token++; if (!url) return; video.pause(); video.removeAttribute('src'); video.load(); URL.revokeObjectURL(url); url = null; }
  /** Puts a whole clip in memory, so it loops without touching the disk. Throws a text for the user if it can't play. */
  async function open(address) {
    const r = await fetch(address);
    if (!r.ok) throw new Error("This video isn't there any more");
    const blob = URL.createObjectURL(await r.blob()), test = h('video', { preload: 'auto' });
    test.muted = true;
    try {
      await new Promise((ok, no) => {
        const bad = () => no(new Error("This video can't be played here. An MP4 with H.264 works"));
        test.onerror = bad; test.onloadeddata = () => test.videoWidth ? ok() : bad();
        test.src = blob;
      });
      if (test.duration > 60) throw new Error('This video is too long. Pick one under a minute');
      return blob;
    } catch (e) { URL.revokeObjectURL(blob); throw e; } finally { test.onerror = null; test.removeAttribute('src'); test.load(); }
  }
  function use(blob) { unload(); url = blob; video.src = blob; play(); }
  const play = () => { if (url && theme === 'video' && seen) video.play().catch(() => {}); else video.pause(); };
  async function load() {
    const mine = ++token;
    try {
      const blob = await open('video');
      if (mine === token && theme === 'video') use(blob); else URL.revokeObjectURL(blob);
    } catch (e) { if (mine === token) toast(e.message); }
  }

  /* ---------- on and off ---------- */
  function run() {
    cancelAnimationFrame(frame); frame = 0;
    if ((theme === 'aurora' || theme === 'city') && seen) { last = performance.now(); frame = requestAnimationFrame(draw); }
    play();
  }
  let song = null;
  on('track', () => { if (player.path !== song) { if (theme === 'aurora' && song) shoot(); if (theme === 'city' && song) strike(performance.now()); song = player.path; } });
  addEventListener('resize', () => { if (theme === 'aurora' || theme === 'city') resize(); });
  pc.onSeen(v => { seen = v; run(); });

  return {
    el,
    show(name) {
      name = ['aurora', 'city', 'video'].includes(name) ? name : '';
      if (name === theme) return;
      theme = name;
      if (theme === 'aurora' || theme === 'city') { if (!gl || drawn !== theme) setup(); resize(); }
      if (theme === 'video') { if (!url) load(); } else unload();
      run();
    },
    /** Checks that a clip plays here and keeps a copy of it. */
    async setVideo(file) {
      const blob = await open(fileURL(file));
      try { await pc.setVideo(file); } catch { URL.revokeObjectURL(blob); throw new Error("This video couldn't be copied"); }
      use(blob);
    }
  };
})();
