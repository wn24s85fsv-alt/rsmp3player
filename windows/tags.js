'use strict';
/* Reading and writing song tags (MP3, M4A, FLAC, OGG, …) with node-taglib-sharp. */
const fs = require('fs');
const path = require('path');
const { File, Picture, PictureType, ByteVector, Id3v2Settings, TagTypes } = require('node-taglib-sharp');

Id3v2Settings.useNumericGenres = false;

/** Songs that were converted and kept go into this folder. The library and the formatter ignore it. */
const ORIGINALS = 'RSMP3 originals';
const AUDIO = ['.mp3', '.m4a', '.aac', '.flac', '.ogg', '.opus', '.wav'];
const IMAGE = ['.jpg', '.jpeg', '.jfif', '.png', '.webp', '.gif', '.bmp'];
const VIDEO = ['.mp4', '.m4v', '.mov', '.webm'];
const isVideo = p => VIDEO.includes(path.extname(p).toLowerCase());
const isAudio = p => AUDIO.includes(path.extname(p).toLowerCase());
const isImage = p => IMAGE.includes(path.extname(p).toLowerCase());

/** field in the app → property in taglib, and its kind */
const FIELDS = {
  title: ['title', 'text'], artist: ['performers', 'list'], album: ['album', 'text'], albumArtist: ['albumArtists', 'list'],
  genre: ['genres', 'list'], track: ['track', 'number'], trackTotal: ['trackCount', 'number'], year: ['year', 'number'],
  disc: ['disc', 'number'], discTotal: ['discCount', 'number'], composer: ['composers', 'list'], bpm: ['beatsPerMinute', 'number'],
  comment: ['comment', 'text'], lyrics: ['lyrics', 'text']
};

function open(file, fn) {
  const f = File.createFromPath(file);
  try { return fn(f); } finally { f.dispose(); }
}

/** ID3v2.3 uses "/" between names, so "AC/DC" comes back as two names. Join it the way it is stored. */
function joiner(f) {
  const id3 = f.getTag(TagTypes.Id3v2, false);
  return id3 && id3.version < 4 ? '/' : '; ';
}

function read(file) {
  return open(file, f => {
    const t = f.tag, p = f.properties, sep = joiner(f), out = {};
    for (const [key, [prop, kind]] of Object.entries(FIELDS)) {
      const v = t[prop];
      out[key] = kind === 'list' ? (v || []).join(sep) : v ? String(v) : '';
    }
    out.hasCover = (t.pictures || []).some(x => x.data && x.data.length > 0);
    out.seconds = (p?.durationMilliseconds || 0) / 1000;
    out.bitrate = Math.round(p?.audioBitrate || 0) || (out.seconds ? Math.round(fs.statSync(file).size * 8 / 1000 / out.seconds) : 0);
    out.sampleRate = p?.audioSampleRate || 0;
    out.channels = p?.audioChannels || 0;
    return out;
  });
}

function cover(file) {
  return open(file, f => {
    const all = (f.tag.pictures || []).filter(x => x.data && x.data.length);
    const pic = all.find(x => x.type === PictureType.FrontCover) || all[0];
    return pic ? { type: pic.mimeType || 'image/jpeg', data: Buffer.from(pic.data.toByteArray()) } : null;
  });
}

function setFields(f, values) {
  for (const [key, value] of Object.entries(values)) {
    const field = FIELDS[key];
    if (!field) continue;
    const [prop, kind] = field, text = String(value ?? '').trim();
    if (kind === 'list') f.tag[prop] = text ? [text] : [];
    else if (kind === 'number') f.tag[prop] = Math.min(65535, parseInt(text, 10) || 0);
    else f.tag[prop] = text || undefined;
  }
}

/**
 * Writes only the fields in `changes`. `changes.cover` is a picture's path, or null to remove the cover.
 * Works on a copy that replaces the song at the end, so a crash can't leave a broken song behind.
 */
async function write(file, changes) {
  if (!isAudio(file)) throw new Error('Not a song');
  const ext = path.extname(file);
  const tmp = path.join(path.dirname(file), `.rsmp3-${process.pid}-${Date.now()}${ext}`);
  try {
    await fs.promises.copyFile(file, tmp);
    open(tmp, f => {
      setFields(f, changes);
      if ('cover' in changes) {
        if (changes.cover && !isImage(changes.cover)) throw new Error('Not a picture');
        const pics = [];
        if (changes.cover) {
          const mime = { '.png': 'image/png', '.webp': 'image/webp', '.gif': 'image/gif', '.bmp': 'image/bmp' }[path.extname(changes.cover).toLowerCase()] || 'image/jpeg';
          pics.push(Picture.fromFullData(ByteVector.fromByteArray(fs.readFileSync(changes.cover)), PictureType.FrontCover, mime, ''));
        }
        f.tag.pictures = pics;
      }
      f.save();
    });
    await replace(tmp, file);
  } finally {
    await fs.promises.rm(tmp, { force: true }).catch(() => {});
  }
}

const exists = p => fs.promises.access(p).then(() => true, () => false);

/** Gives the file itself a new name (without the ending). */
async function rename(file, name) {
  const ext = path.extname(file);
  // Windows doesn't allow these in names, nor a dot or space at the end
  let clean = String(name).replace(/[<>:"/\\|?*\u0000-\u001f]/g, '-').trim().replace(/^\.+|[. ]+$/g, '');
  if (clean.toLowerCase().endsWith(ext.toLowerCase())) clean = clean.slice(0, -ext.length);
  if (!clean) throw new Error('Type a file name first');
  if (clean === path.basename(file, ext)) return file;
  const to = path.join(path.dirname(file), clean + ext);
  if (to.toLowerCase() !== file.toLowerCase() && await exists(to)) throw new Error(`There is already a file called ${clean + ext}`);
  await replace(file, to);
  return to;
}

/** Moves a song into a playlist's folder. A song with the same name there is never replaced. */
async function move(file, folder) {
  if (!isAudio(file)) throw new Error('Not a song');
  if (path.resolve(path.dirname(file)) === path.resolve(folder)) return file;
  const ext = path.extname(file), base = path.basename(file, ext);
  let to = path.join(folder, base + ext);
  for (let i = 2; await exists(to); i++) to = path.join(folder, `${base} ${i}${ext}`);
  try { await replace(file, to); } catch (e) {
    if (e.code !== 'EXDEV') throw e;
    // another drive: copy under a hidden name first, so a half-copied song never shows up
    const tmp = path.join(folder, `.rsmp3-${process.pid}-${Date.now()}${ext}`);
    try { await fs.promises.copyFile(file, tmp); await replace(tmp, to); } finally { await fs.promises.rm(tmp, { force: true }).catch(() => {}); }
    await fs.promises.unlink(file);
  }
  return to;
}

/** Where the MP3 of a song goes: next to it, with the same name. */
async function mp3Path(file) {
  const ext = path.extname(file);
  if (!isAudio(file) || ext.toLowerCase() === '.mp3') throw new Error('This song is an MP3 already');
  await fs.promises.access(file);
  const to = file.slice(0, -ext.length) + '.mp3';
  if (await exists(to)) throw new Error(`There is already a file called ${path.basename(to)}`);
  return to;
}
/** Saves MP3 data next to the song it was made from, with all its tags and its cover. The song itself stays. */
async function saveMp3(file, bytes) {
  const to = await mp3Path(file), tmp = path.join(path.dirname(file), `.rsmp3-${process.pid}-${Date.now()}.mp3`);
  let old = {}, pic = null;
  try { old = read(file); pic = old.hasCover ? cover(file) : null; } catch { /* no readable tags */ }
  try {
    await fs.promises.writeFile(tmp, bytes);
    open(tmp, f => {
      setFields(f, old);
      if (pic) f.tag.pictures = [Picture.fromFullData(ByteVector.fromByteArray(pic.data), PictureType.FrontCover, pic.type, '')];
      f.save();
    });
    await replace(tmp, await mp3Path(file));
    return to;
  } finally {
    await fs.promises.rm(tmp, { force: true }).catch(() => {});
  }
}

/** Windows can refuse for a moment while a virus scanner looks at the file. */
async function replace(from, to) {
  for (let i = 0; ; i++) {
    try { return await fs.promises.rename(from, to); } catch (e) {
      if (i >= 8 || !['EPERM', 'EBUSY', 'EACCES'].includes(e.code)) throw e;
      await new Promise(r => setTimeout(r, 60 * (i + 1)));
    }
  }
}

module.exports = { ORIGINALS, AUDIO, IMAGE, VIDEO, FIELDS, isAudio, isImage, isVideo, read, cover, write, rename, move, mp3Path, saveMp3 };
