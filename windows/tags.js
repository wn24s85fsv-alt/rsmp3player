'use strict';
/* Reading and writing song tags (MP3, M4A, FLAC, OGG, …) with node-taglib-sharp. */
const fs = require('fs');
const path = require('path');
const { File, Picture, PictureType, ByteVector, Id3v2Settings, TagTypes } = require('node-taglib-sharp');

Id3v2Settings.useNumericGenres = false;

const AUDIO = ['.mp3', '.m4a', '.aac', '.flac', '.ogg', '.opus', '.wav'];
const IMAGE = ['.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp'];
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
      for (const [key, value] of Object.entries(changes)) {
        const field = FIELDS[key];
        if (!field) continue;
        const [prop, kind] = field, text = String(value ?? '').trim();
        if (kind === 'list') f.tag[prop] = text ? [text] : [];
        else if (kind === 'number') f.tag[prop] = Math.min(65535, parseInt(text, 10) || 0);
        else f.tag[prop] = text || undefined;
      }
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

/** Windows can refuse for a moment while a virus scanner looks at the file. */
async function replace(from, to) {
  for (let i = 0; ; i++) {
    try { return await fs.promises.rename(from, to); } catch (e) {
      if (i >= 8 || !['EPERM', 'EBUSY', 'EACCES'].includes(e.code)) throw e;
      await new Promise(r => setTimeout(r, 60 * (i + 1)));
    }
  }
}

module.exports = { AUDIO, IMAGE, FIELDS, isAudio, isImage, read, cover, write };
