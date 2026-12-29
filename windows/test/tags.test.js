'use strict';
/* Writes tags to every kind of song, reads them back, and checks the sound didn't change. Needs ffmpeg. */
const { execFileSync } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path'), assert = require('assert');
const tags = require('../tags');

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'rsmp3-tags-'));
const ff = (...a) => execFileSync('ffmpeg', ['-v', 'error', '-y', ...a]);
const sound = f => execFileSync('ffmpeg', ['-v', 'error', '-i', f, '-map', '0:a', '-f', 'md5', '-']).toString();

(async () => {
  const pic = path.join(dir, 'c.jpg');
  ff('-f', 'lavfi', '-i', 'color=red:s=64x64', '-frames:v', '1', pic);
  const kinds = [['v23.mp3', '-id3v2_version', '3'], ['v24.mp3', '-id3v2_version', '4'], ['none.mp3', '-map_metadata', '-1', '-id3v2_version', '0', '-write_xing', '0'], ['a.m4a'], ['a.flac'], ['a.ogg', '-c:a', 'libvorbis'], ['a.opus'], ['a.wav']];
  for (const [name, ...args] of kinds) {
    const f = path.join(dir, name);
    ff('-f', 'lavfi', '-i', 'sine=d=2', '-ac', '2', '-metadata', 'title=Old', '-metadata', 'artist=AC/DC', '-metadata', 'album=Keep me', ...args, f);
    const before = sound(f), first = tags.read(f);
    // WAV files from other programs keep their old tags in a place taglib doesn't read
    if (name !== 'none.mp3' && name !== 'a.wav') { assert.equal(first.artist, 'AC/DC', name); assert.equal(first.album, 'Keep me', name); }
    const want = { title: 'Größe ♿ 1', artist: 'AC/DC; Döner', albumArtist: 'underscores', genre: 'Rock', track: '1', trackTotal: '12', year: '2023', lyrics: 'a\nb' };
    await tags.write(f, { ...want, cover: pic });
    const now = tags.read(f);
    for (const k of Object.keys(want)) assert.equal(now[k], want[k], `${name} ${k}`);
    if (name !== 'none.mp3' && name !== 'a.wav') assert.equal(now.album, 'Keep me', name);
    assert.ok(now.hasCover, name + ' cover');
    assert.deepEqual(tags.cover(f).data, fs.readFileSync(pic), name + ' cover data');
    assert.ok(Math.abs(now.seconds - 2) < 0.2, `${name} length ${now.seconds}`);
    assert.equal(now.channels, 2, name);
    assert.equal(sound(f), before, name + ' sound changed');
    await tags.write(f, { title: '', track: '', cover: null });
    const last = tags.read(f);
    assert.deepEqual([last.title, last.track, last.hasCover, last.artist], ['', '', false, want.artist], name);
    console.log('ok', name, now.bitrate + ' kbps');
  }
  assert.deepEqual(fs.readdirSync(dir).filter(x => x.startsWith('.rsmp3')), []);
  fs.rmSync(dir, { recursive: true });
})().catch(e => { console.error(e); process.exit(1); });
