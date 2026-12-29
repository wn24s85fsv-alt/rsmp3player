'use strict';
/* The two moving backgrounds: northern lights that follow the music, and the user's own looping video.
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
  let gl = null, at = {}, frame = 0, last = 0, clock = Math.random() * 500, bins = null;
  const level = { bass: 0, mid: 0, treble: 0 }; let usual = 0;

  function setup() {
    gl = lights.getContext('webgl', { alpha: false, antialias: false, powerPreference: 'low-power' });
    if (!gl) return; // the drawn sky stays
    const program = gl.createProgram();
    for (const [type, code] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) { const s = gl.createShader(type); gl.shaderSource(s, code); gl.compileShader(s); gl.attachShader(program, s); }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) { if (!gl.isContextLost()) console.error('northern lights: ' + gl.getProgramInfoLog(program)); gl = null; return; }
    gl.useProgram(program);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const p = gl.getAttribLocation(program, 'p'); gl.enableVertexAttribArray(p); gl.vertexAttribPointer(p, 2, gl.FLOAT, false, 0, 0);
    at = Object.fromEntries(['size', 't', 'bass', 'mid', 'treble'].map(n => [n, gl.getUniformLocation(program, n)]));
  }
  /** The lights are soft, so they are drawn small and stretched. The stars are drawn once, sharp. */
  function resize() {
    const w = innerWidth, t = innerHeight, k = devicePixelRatio || 1, soft = Math.min(1, 1100 / w);
    lights.width = Math.round(w * soft); lights.height = Math.round(t * soft);
    gl?.viewport(0, 0, lights.width, lights.height);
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
    if (!gl) return;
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
    if (theme === 'aurora' && seen) { last = performance.now(); frame = requestAnimationFrame(draw); }
    play();
  }
  let song = null;
  on('track', () => { if (player.path !== song) { if (theme === 'aurora' && song) shoot(); song = player.path; } });
  addEventListener('resize', () => { if (theme === 'aurora') resize(); });
  pc.onSeen(v => { seen = v; run(); });

  return {
    el,
    show(name) {
      name = name === 'aurora' || name === 'video' ? name : '';
      if (name === theme) return;
      theme = name;
      if (theme === 'aurora') { if (!gl) setup(); resize(); }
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
