'use strict';
/* The music folder: every folder with songs in it is a playlist, its picture is the cover. */
const fs = require('fs');
const path = require('path');
const tags = require('./tags');

const SKIP = new Set(['inbox', 'rsformat', tags.ORIGINALS.toLowerCase()]);
const byName = new Intl.Collator(undefined, { numeric: true, sensitivity: 'base' }).compare;

class Library {
  constructor(cacheFile) {
    this.cacheFile = cacheFile;
    this.cache = {};
    try { this.cache = JSON.parse(fs.readFileSync(cacheFile, 'utf8')); } catch { /* first start */ }
  }

  /** Tags of one song, from the cache while the file hasn't changed. */
  async info(file) {
    const st = await fs.promises.stat(file), old = this.cache[file];
    if (old && old.mtime === st.mtimeMs && old.size === st.size) return old;
    let t = {};
    try { t = tags.read(file); } catch { /* a broken or odd file still shows up by its name */ }
    const name = path.basename(file, path.extname(file)), cut = name.split(' - ');
    this.dirty = true;
    return this.cache[file] = {
      path: file, mtime: st.mtimeMs, size: st.size, seconds: t.seconds || 0, hasCover: !!t.hasCover, album: t.album || '',
      title: t.title || (cut.length > 1 ? cut.slice(1).join(' - ') : name), artist: t.artist || (!t.title && cut.length > 1 ? cut[0] : ''), track: +t.track || 0
    };
  }

  async scan(roots) {
    const playlists = [], tracks = {};
    const visit = async (dir, depth) => {
      let items;
      try { items = await fs.promises.readdir(dir, { withFileTypes: true }); } catch { return; }
      items = items.filter(i => !i.name.startsWith('.')).sort((a, b) => byName(a.name, b.name));
      const songs = items.filter(i => i.isFile() && tags.isAudio(i.name)).map(i => path.join(dir, i.name));
      const pics = items.filter(i => i.isFile() && tags.isImage(i.name)).map(i => i.name);
      const list = [];
      for (const s of songs) {
        try { tracks[s] = await this.info(s); list.push(s); } catch { /* deleted while scanning */ }
        await new Promise(setImmediate); // keeps the window responsive
      }
      if (list.length) {
        const pic = pics.find(p => /^(cover|folder|front)\./i.test(p)) || pics[0];
        playlists.push({ id: dir, name: path.basename(dir) || dir, cover: pic ? path.join(dir, pic) : null, tracks: list });
      }
      if (depth < 5) for (const i of items) if (i.isDirectory() && !SKIP.has(i.name.toLowerCase())) await visit(path.join(dir, i.name), depth + 1);
    };
    for (const root of roots) await visit(root, 0);
    playlists.sort((a, b) => byName(a.name, b.name));
    if (this.dirty) {
      this.dirty = false;
      const keep = Object.fromEntries(Object.entries(this.cache).filter(([p]) => tracks[p]));
      this.cache = keep;
      await fs.promises.writeFile(this.cacheFile, JSON.stringify(keep)).catch(() => {});
    }
    return { root: roots[0], playlists, tracks };
  }
}
module.exports = Library;
