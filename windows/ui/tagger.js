'use strict';
/* The formatter: a tag editor built like Ear Tag. Changes wait here until you press Save. */

const MAIN_FIELDS = [['album', 'Album'], ['albumArtist', 'Album artist'], ['genre', 'Genre'], ['year', 'Year', 'number']];
const MORE_FIELDS = [['disc', 'Disc number', 'number'], ['discTotal', 'Total discs', 'number'], ['composer', 'Composer'], ['bpm', 'BPM', 'number'], ['comment', 'Comment'], ['lyrics', 'Lyrics', 'long']];
const baseName = p => p.split(/[\\/]/).pop();

const tagger = {
  files: [], sel: new Set(), side: true, more: false, busy: false, root: null, last: null,

  get chosen() { return this.files.filter(f => this.sel.has(f)); },
  get unsaved() { return this.files.filter(f => Object.keys(f.edits).length); },
  value: (f, k) => k in f.edits ? f.edits[k] : f.tags?.[k] ?? '',

  /** Adds songs to the list and selects the first new one. */
  async open(paths) {
    if (!paths?.length) return;
    const songs = await pc.expand(paths);
    if (!songs.length) return toast('No songs in there');
    for (const path of songs) if (!this.files.some(f => f.path === path)) this.files.push({ path, tags: null, edits: {} });
    await this.select(this.files.find(f => f.path === songs[0]));
  },
  async load(f) {
    if (f.tags) return;
    const t = await pc.readTags(f.path);
    f.tags = t.error ? { broken: true } : t;
    f.version = Date.now();
  },
  async select(f, mode) {
    if (!f) return this.draw();
    if (mode === 'add') this.sel.has(f) && this.sel.size > 1 ? this.sel.delete(f) : this.sel.add(f);
    else if (mode === 'range' && this.last) {
      const [a, b] = [this.files.indexOf(this.last), this.files.indexOf(f)].sort((x, y) => x - y);
      this.sel = new Set(this.files.slice(a, b + 1));
    } else this.sel = new Set([f]);
    if (mode !== 'range') this.last = f;
    const want = this.sel;
    for (const x of [...want]) await this.load(x);
    if (want === this.sel) this.draw();
  },
  step(n) {
    if (!this.files.length) return;
    const i = this.files.indexOf(this.last);
    this.select(this.files[(i + n + this.files.length) % this.files.length]);
  },
  edit(key, value) {
    for (const f of this.chosen) {
      if (f.tags.broken) continue;
      if (key !== 'cover' && value.trim() === (f.tags[key] ?? '')) delete f.edits[key];
      else if (key === 'cover' && value === null && !f.tags.hasCover) delete f.edits.cover;
      else f.edits[key] = value;
    }
    this.marks();
  },
  async save() {
    const todo = this.unsaved;
    if (!todo.length || this.busy) return;
    this.busy = true; this.marks();
    let done = 0, problem = null;
    for (const f of todo) {
      const sent = { ...f.edits }, error = await pc.writeTags(f.path, sent);
      if (error) { problem = `${baseName(f.path)}: ${error}`; continue; }
      done++;
      // keep anything typed while saving
      for (const k of Object.keys(sent)) if (f.edits[k] === sent[k]) delete f.edits[k];
      f.tags = null; await this.load(f);
    }
    this.busy = false;
    this.draw();
    toast(problem || (done === 1 ? 'Saved' : `Saved ${done} songs`));
    if (done) pc.rescan();
  },
  async pickCover() { const p = await pc.pickImage(); if (p) { this.edit('cover', p); this.draw(); } },
  clear() {
    this.files = this.unsaved; this.sel = new Set(this.files.slice(0, 1)); this.last = this.files[0] || null;
    if (this.files.length) toast('Songs with unsaved changes stay here');
    this.draw();
  },

  /* ---------- drawing ---------- */
  marks() {
    if (!this.root) return pc.unsaved(this.unsaved.length);
    const n = this.unsaved.length, b = $('.t-save', this.root);
    pc.unsaved(n);
    if (b) { b.disabled = !n || this.busy; b.textContent = this.busy ? 'Saving…' : n > 1 ? `Save ${n} songs` : 'Save'; }
    this.root.querySelectorAll('.t-file').forEach((el, i) => el.classList.toggle('edited', !!this.files[i] && Object.keys(this.files[i].edits).length > 0));
  },
  field(key, label, kind, big) {
    const all = this.chosen, vals = new Set(all.map(f => this.value(f, key))), mixed = vals.size > 1;
    const el = h(kind === 'long' ? 'textarea' : 'input', { placeholder: mixed ? `${label} (different)` : label, 'aria-label': label, spellcheck: 'false', 'data-key': key, rows: kind === 'long' ? 4 : null, inputmode: kind === 'number' ? 'numeric' : null });
    el.value = mixed ? '' : [...vals][0] ?? '';
    el.disabled = all.some(f => f.tags.broken);
    el.oninput = () => { if (kind === 'number') el.value = el.value.replace(/\D/g, '').slice(0, 5); this.edit(key, el.value); };
    const pencil = h('button.t-pencil', { 'aria-label': 'Edit ' + label.toLowerCase(), tabindex: '-1', onclick: () => { el.focus(); el.select(); } }, icon('pencil'));
    return h('label.t-field' + (big ? '.' + big : ''), h('span.t-in', !big && h('small', label), el), pencil);
  },
  coverBox() {
    const all = this.chosen, f = all[0], many = all.length > 1;
    const src = 'cover' in f.edits ? f.edits.cover && fileURL(f.edits.cover) : f.tags.hasCover ? `cover?p=${encodeURIComponent(f.path)}&v=${f.version}` : null;
    const box = h('button.t-cover', { 'aria-label': 'Change the cover', title: 'Click to change the cover, or drop a picture here', onclick: () => this.pickCover() }, src ? h('img', { src, alt: '' }) : icon('note'));
    return h('div.t-art',
      h('button.t-arrow', { 'aria-label': 'Previous song', onclick: () => this.step(-1) }, icon('back')),
      h('div.t-coverwrap', box, many && h('span.t-many', all.length + ' songs'), src && h('button.t-trash', { 'aria-label': 'Remove the cover', title: 'Remove the cover', onclick: () => { this.edit('cover', null); this.draw(); } }, icon('trash'))),
      h('button.t-arrow', { 'aria-label': 'Next song', onclick: () => this.step(1) }, icon('right')));
  },
  facts() {
    const all = this.chosen;
    if (all.length > 1) return `${all.length} songs selected`;
    const t = all[0].tags, ext = '.' + all[0].path.split('.').pop().toLowerCase();
    if (t.broken) return "The tags of this file can't be read";
    return [mmss(t.seconds).padStart(5, '0'), t.bitrate && t.bitrate + ' kbps', { 1: 'Mono', 2: 'Stereo' }[t.channels] || (t.channels ? t.channels + ' channels' : ''), ext].filter(Boolean).join(' • ');
  },
  draw() {
    if (!this.root) return;
    const at = $('.t-list', this.root)?.scrollTop || 0, body = $('.t-main', this.root)?.scrollTop || 0;
    const all = this.chosen.filter(f => f.tags), ready = all.length && all.length === this.sel.size;
    const list = h('div.t-list', this.files.map(f => h('button.t-file' + (this.sel.has(f) ? '.on' : ''), { title: f.path, onclick: e => this.select(f, e.shiftKey ? 'range' : e.ctrlKey ? 'add' : null) }, h('span.clip', baseName(f.path)), h('i'))));
    const openers = [h('button.t-open.surface', { onclick: async () => this.open(await pc.pickSongs()) }, icon('note'), 'Open songs'), h('button.t-open.surface', { onclick: async () => this.open(await pc.pickSongFolder()) }, icon('folder'), 'Open folder')];
    const main = !ready ? h('div.t-empty', h('p.serif', 'nothing to format yet.'), h('p.dim', 'Open songs or a folder, or drop them here.'), h('div.t-openers', openers))
      : h('div.t-page', this.coverBox(), this.field('title', 'Title', '', 't-title'), this.field('artist', 'Artist', '', 't-artist'),
        h('p.t-facts', this.facts()),
        h('div.t-pair', h('div.t-group.surface', this.field('track', 'Track number', 'number')), h('div.t-group.surface', this.field('trackTotal', 'Total tracks', 'number'))),
        h('div.t-group.surface', MAIN_FIELDS.map(([k, l, t]) => this.field(k, l, t))),
        h('button.t-more', { 'aria-expanded': String(this.more), onclick: () => { this.more = !this.more; this.draw(); } }, this.more ? 'Fewer tags' : 'More tags', icon('down')),
        this.more && h('div.t-group.surface', MORE_FIELDS.map(([k, l, t]) => this.field(k, l, t))));
    this.root.replaceChildren(
      h('div.t-head',
        h('button.round', { 'aria-label': 'Show or hide the song list', onclick: () => { this.side = !this.side; this.draw(); } }, icon('sidebar')),
        h('div.grow.t-name', h('b', 'Formatter'), h('span.clip', !ready ? '' : all.length > 1 ? `${all.length} songs` : baseName(all[0].path))),
        h('button.t-save', { onclick: () => this.save() }, 'Save')),
      h('div.t-body' + (this.side && this.files.length ? '.side' : ''),
        h('aside.t-side', h('div.t-openers', openers.map(o => ready ? o : null)), list, h('button.t-clear', { onclick: () => this.clear() }, 'Clear list')),
        h('div.t-main.scroll', main)));
    $('.t-list', this.root).scrollTop = at; $('.t-main', this.root).scrollTop = body;
    $('.t-file.on', this.root)?.scrollIntoView({ block: 'nearest' });
    this.marks();
  }
};
