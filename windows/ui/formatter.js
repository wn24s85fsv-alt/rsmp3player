'use strict';
/* The formatter: Ear Tag's window with the iPhone formatter's fields and buttons.
   Typed text stays with its song while you flip through the list; Save writes it into the file. */

const app = $('#app');
const fileURL = p => 'file?p=' + encodeURIComponent(p);
const nameOf = p => p.split(/[\\/]/).pop(), folderOf = p => p.slice(0, -nameOf(p).length - 1), stem = p => nameOf(p).replace(/\.[^.]+$/, '');
const count = (n, one, many) => n === 1 ? one : many;

/** Songs in the list: { path, saved, tags, edits }. The list comes back at the next start. */
let files = [], cur = null, playlists = [], busy = false, converting = null;
const memory = store('formatter', { files: [] });

const value = (f, k) => k in f.edits ? f.edits[k] : f.tags[k];
const edited = f => Object.keys(f.edits).length > 0;
/** Songs that already live in a playlist aren't moved to another one. */
const inPlaylist = f => playlists.some(p => !p.root && p.id === folderOf(f.path));
const toAdd = () => files.filter(f => f.saved && !inPlaylist(f));
const toConvert = () => files.filter(f => !/\.mp3$/i.test(f.path));
const remember = () => { memory.files = files.filter(f => !inPlaylist(f)).map(f => ({ path: f.path, saved: f.saved })); memory.save(); pc.unsaved(files.filter(edited).length); };

async function load(f) {
  if (f.tags) return;
  const t = await pc.readTags(f.path);
  f.version = Date.now();
  // like on the iPhone: a song without a title starts with its file name
  f.tags = { ...t, broken: !!t.error, fileName: stem(f.path), title: t.title || stem(f.path), artist: t.artist || '', album: t.album || '' };
}
async function show(f) {
  cur = f || null;
  if (cur) await load(cur);
  if (cur === (f || null)) draw();
}
async function open(paths) {
  if (!paths.length) return;
  const songs = await pc.expand(paths);
  if (!songs.length) return toast('No songs in there');
  for (const path of songs) if (!files.some(f => f.path === path)) files.push({ path, saved: false, tags: null, edits: {} });
  app.classList.remove('open');
  await show(files.find(f => f.path === songs[0]));
  remember();
}
function step(n) { const i = files.indexOf(cur) + n; if (files[i]) show(files[i]); }
function edit(key, v) {
  if (!cur || cur.tags.broken) return;
  const same = key === 'cover' ? v === null && !cur.tags.hasCover : v.trim() === cur.tags[key];
  if (same) delete cur.edits[key]; else cur.edits[key] = v;
  remember(); marks();
}

/* ---------- saving ---------- */
/** Writes one song. Returns the problem, or null. */
async function write(f, extra = {}) {
  await load(f);
  if (f.tags.broken) return "its tags can't be read";
  const sent = { ...f.edits }, all = { ...sent, ...extra }, changes = {};
  for (const k of ['title', 'artist', 'album']) if (k in all) changes[k] = String(all[k]).trim();
  if (!Object.keys(extra).length) changes.title ??= f.tags.title; // the suggested title counts as typed
  if ('cover' in all) changes.cover = all.cover;
  const r = await pc.saveSong(f.path, all.fileName ?? f.tags.fileName, changes);
  f.path = r.path;
  if (r.error) return r.error;
  for (const k of Object.keys(sent)) if (f.edits[k] === sent[k]) delete f.edits[k];
  f.saved = true; f.tags = null;
  await load(f);
  return null;
}
async function work(fn) {
  if (busy) return;
  busy = true; marks();
  try { await fn(); } finally { busy = false; remember(); draw(); }
}
const save = () => cur && work(async () => {
  const f = cur, problem = await write(f);
  if (problem) return toast(problem);
  toast('Saved ✓'); pc.rescan();
  const next = files[files.indexOf(f) + 1];
  if (next && cur === f) { cur = next; await load(next); }
});
const saveAll = () => work(async () => {
  // only artist and album go to the others; what you typed for other songs stays unsaved with them
  const f = cur, shared = { artist: value(f, 'artist'), album: value(f, 'album') };
  let failed = 0;
  for (const x of files) {
    if (x === f) { if (await write(x)) failed++; continue; }
    const own = x.edits; x.edits = {};
    if (await write(x, shared)) failed++;
    delete own.artist; delete own.album; x.edits = own;
  }
  toast(failed ? `Saved, but ${failed} couldn't be changed` : `Artist & album saved to all ${files.length} songs ✓`);
  pc.rescan();
});
const addTo = p => work(async () => {
  let moved = 0, problem = null;
  for (const f of toAdd()) {
    // saved before and changed again since: save that too, or it would move without it
    const error = edited(f) ? await write(f) : null;
    if (error) { problem = `${nameOf(f.path)}: ${error}`; continue; }
    const r = await pc.moveSong(f.path, p.id);
    if (r.error) { problem = `${nameOf(f.path)}: ${r.error}`; continue; }
    moved++;
    const i = files.indexOf(f);
    files.splice(i, 1);
    if (cur === f) cur = files[Math.min(i, files.length - 1)] || null;
  }
  if (cur) await load(cur);
  toast(problem ? `Not added: ${problem}` : `${moved} ${count(moved, 'song', 'songs')} added to ${p.name} ✓`);
  if (moved) pc.rescan();
});
/** Every song in the list that isn't an MP3 yet. Typed text stays unsaved with its song. */
const convertAll = keep => work(async () => {
  const songs = toConvert(), problems = [];
  let left = 0;
  for (const [i, f] of songs.entries()) {
    const show = part => { converting = `Converting ${songs.length > 1 ? `${i + 1} of ${songs.length}` : ''}… ${Math.floor(part * 100)}%`.replace(' …', '…'); marks(); };
    show(0);
    try {
      await load(f);
      const problem = await pc.mp3Problem(f.path);
      if (problem) throw new Error(problem);
      const r = await pc.saveMp3(f.path, await toMp3(f.path, f.tags, show), keep);
      if (r.error) throw new Error(r.error);
      f.path = r.path; f.tags = null;
      if (r.left) left++;
    } catch (e) { problems.push([nameOf(f.path), e.message]); }
  }
  converting = null;
  if (cur) await load(cur);
  const done = songs.length - problems.length;
  if (done) pc.rescan();
  if (problems.length) dialog(h('h2', `${problems.length} ${count(problems.length, 'song', 'songs')} not converted`), h('p', count(problems.length, 'It is still there, unchanged.', 'They are still there, unchanged.')),
    h('div.why', problems.map(([name, why]) => h('p', h('b', name), h('br'), why))), close => h('button.btn', { onclick: close }, 'OK'));
  if (done) toast(left ? `Converted, but ${left} old ${count(left, 'file', 'files')} couldn't be moved away` : count(done, '1 song is MP3 now ✓', `${done} songs are MP3 now ✓`));
});

/* ---------- pop-ups ---------- */
function dialog(...kids) {
  const close = () => el.remove(), el = h('div.dialog', { onclick: e => e.target === el && close() }, h('div.box', { role: 'dialog' }, kids.map(k => typeof k === 'function' ? k(close) : k)));
  app.append(el); $('button', el)?.focus();
}
const askAll = () => dialog(h('h2', `Save to all ${files.length} songs?`), h('p', 'Every song in the list gets this artist and album. Titles, file names and covers of the others stay as they are.'),
  close => h('button.btn.blue', { onclick: () => { close(); saveAll(); } }, 'Save to all'), close => h('button.btn', { onclick: close }, 'Cancel'));
const askConvert = () => {
  const n = toConvert().length;
  dialog(h('h2', count(n, 'Convert 1 song to MP3?', `Convert ${n} songs to MP3?`)), h('p', `Tags and cover come along. The old ${count(n, 'file is', 'files are')} only moved away once the MP3 is finished. Kept files go into a folder called "RSMP3 originals" next to the song.`),
    close => h('button.btn.blue', { onclick: () => { close(); convertAll(false); } }, count(n, 'Convert, old file to recycle bin', 'Convert, old files to recycle bin')),
    close => h('button.btn', { onclick: () => { close(); convertAll(true); } }, count(n, 'Convert and keep the old file', 'Convert and keep the old files')),
    close => h('button.btn', { onclick: close }, 'Cancel'));
};
async function askPlaylist() {
  playlists = await pc.playlists();
  const n = toAdd().length;
  if (!n) return toast(files.some(f => f.saved) ? 'Your saved songs are already in a playlist' : 'Save a song first');
  const list = playlists.filter(p => !p.root);
  dialog(h('h2', 'Add to playlist'), h('p', !list.length ? 'No playlists yet. Pick your music folder in RSMP3 and put a folder with songs in it.' : `Where should your ${count(n, 'saved song', n + ' saved songs')} go? ${count(n, 'It moves', 'They move')} into that playlist's folder.`),
    close => h('div.pls', list.map(p => {
      const src = p.cover ? fileURL(p.cover) : null;
      return h('button.pl', { onclick: () => { close(); addTo(p); } }, h('i', src ? h('img', { src, alt: '' }) : icon('note')), h('div', h('b.clip', p.name), h('span', p.count + ' ' + count(p.count, 'song', 'songs'))));
    })), close => h('button.btn', { onclick: close }, 'Cancel'));
}
const pickSongs = async () => open(await pc.pickSongs() || []), pickFolder = async () => open(await pc.pickSongFolder() || []);
async function pickCover() { const f = cur, p = await pc.pickImage(); if (p && f === cur) { edit('cover', p); draw(); } }
function clearList() {
  const left = files.filter(edited);
  if (left.length) toast('Songs with unsaved changes stay');
  files = left; show(files.includes(cur) ? cur : files[0]); remember();
}

/* ---------- drawing ---------- */
function field(key, label, cls = '') {
  const el = h('input', { type: 'text', placeholder: label, 'aria-label': label, spellcheck: 'false', disabled: cur.tags.broken });
  el.value = value(cur, key);
  el.oninput = () => edit(key, el.value);
  el.onkeydown = e => { if (e.key === 'Enter') { const all = [...app.querySelectorAll('.field input')], next = all[all.indexOf(el) + 1]; next ? next.focus() : el.blur(); } };
  return h('label.field' + cls, h('span', h('small', label), el), h('button.pencil', { tabindex: '-1', 'aria-label': 'Edit ' + label.toLowerCase(), onclick: () => { el.focus(); el.select(); } }, icon('pencil')));
}
function facts() {
  const t = cur.tags;
  if (t.broken) return "The tags of this file can't be read";
  return [mmss(t.seconds).padStart(5, '0'), t.bitrate && t.bitrate + ' kbps', { 1: 'Mono', 2: 'Stereo' }[t.channels], '.' + cur.path.split('.').pop().toLowerCase()].filter(Boolean).join(' • ');
}
function song() {
  const i = files.indexOf(cur), src = 'cover' in cur.edits ? cur.edits.cover && fileURL(cur.edits.cover) : cur.tags.hasCover ? `cover?p=${encodeURIComponent(cur.path)}&v=${cur.version}` : null;
  return h('div.in',
    h('div.art', h('button.arrow', { 'aria-label': 'Previous song', disabled: i <= 0, onclick: () => step(-1) }, icon('back')),
      h('div.wrap', h('button.cover', { 'aria-label': 'Change the cover', title: 'Click to change the cover, or drop a picture here', onclick: pickCover }, src ? h('img', { src, alt: '' }) : icon('note')),
        src && h('button.trash', { 'aria-label': 'Remove the cover', title: 'Remove the cover', onclick: () => { edit('cover', null); draw(); } }, icon('trash'))),
      h('button.arrow', { 'aria-label': 'Next song', disabled: i >= files.length - 1, onclick: () => step(1) }, icon('right'))),
    field('title', 'Title', '.big.title'), field('artist', 'Artist', '.big.artist'), h('p.facts', facts()),
    h('div.list', field('fileName', 'File name'), field('album', 'Album')),
    h('div.acts', h('button.btn.blue.save', { onclick: save }), h('button.btn.all', { onclick: askAll }, 'Artist & album to all songs'), h('button.btn.add', { onclick: askPlaylist }), h('button.btn.conv', { onclick: askConvert })));
}
const nothing = () => h('div.in', h('div.empty', icon('tag'), h('h1', 'No songs opened'), h('p', 'Open songs or a folder, or drop them here.'), h('button.btn.blue', { onclick: pickSongs }, 'Open songs'), h('button.btn', { onclick: pickFolder }, 'Open folder')));
function marks() {
  const n = toAdd().length, s = $('.save'), last = files.indexOf(cur) >= files.length - 1;
  if (s) {
    s.textContent = busy && !converting ? 'Saving…' : last ? 'Save' : 'Save & next song'; s.disabled = busy || cur.tags.broken;
    $('.all').disabled = busy || files.length < 2; $('.add').disabled = busy; $('.add').textContent = n ? `Add saved to playlist (${n})` : 'Add saved to playlist';
    const c = $('.conv'), m = toConvert().length;
    c.textContent = converting || (m > 1 ? `Convert to .mp3 (${m})` : 'Convert to .mp3'); c.disabled = busy || !m; c.title = m ? '' : 'All songs in the list are MP3 already';
  }
  app.querySelectorAll('.file').forEach((el, i) => { el.classList.toggle('edited', edited(files[i])); $('svg', el).style.display = files[i].saved ? '' : 'none'; });
}
const headName = h('span.clip'), pageBox = h('div.page'), fileBox = h('div.files');
app.append(
  h('header.head', h('button.toggle', { 'aria-label': 'Song list', title: 'Song list', onclick: () => app.classList.toggle('open') }, icon('sidebar')), h('div', h('b', 'Formatter'), headName), h('button.x', { 'aria-label': 'Close', onclick: () => pc.closeFormatter() }, h('i', icon('x')))),
  h('div.shade', { onclick: () => app.classList.remove('open') }),
  h('aside.side', { 'aria-label': 'Song list' }, h('div.two', h('button.btn', { onclick: pickSongs }, 'Open songs'), h('button.btn', { onclick: pickFolder }, 'Open folder')), fileBox, h('button.flat', { onclick: clearList }, 'Clear list')),
  pageBox);
function draw() {
  headName.textContent = cur ? nameOf(cur.path) : '';
  pageBox.replaceChildren(cur ? song() : nothing());
  fileBox.replaceChildren(...files.map(f => h('button.file' + (f === cur ? '.on' : ''), { title: f.path, onclick: () => show(f) }, h('span.clip', nameOf(f.path)), h('i', icon('check')))));
  $('.file.on')?.scrollIntoView({ block: 'nearest' });
  marks();
}

addEventListener('keydown', e => {
  if (e.key === 'Escape') { const d = $('.dialog'); return d ? d.remove() : app.classList.remove('open'); }
  if ($('.dialog')) return;
  if (e.ctrlKey && e.key.toLowerCase() === 's') { e.preventDefault(); save(); }
  if (e.key === 'PageDown' || e.key === 'PageUp') { e.preventDefault(); step(e.key === 'PageDown' ? 1 : -1); }
});
addEventListener('dragover', e => { e.preventDefault(); e.dataTransfer.dropEffect = 'copy'; });
addEventListener('drop', e => {
  e.preventDefault();
  const paths = [...e.dataTransfer.files].map(f => pc.pathOf(f)).filter(Boolean);
  if (cur && paths.length === 1 && /\.(jpe?g|jfif|png|webp|gif|bmp)$/i.test(paths[0])) { edit('cover', paths[0]); draw(); } else open(paths);
});

pc.onSongs(open);
(async () => {
  playlists = await pc.playlists();
  const there = new Set(await pc.expand(memory.files.map(f => f.path)));
  files = memory.files.filter(f => there.has(f.path)).map(f => ({ ...f, tags: null, edits: {} }));
  const asked = await pc.waitingSongs();
  asked.length ? await open(asked) : await show(files[0]);
})();
