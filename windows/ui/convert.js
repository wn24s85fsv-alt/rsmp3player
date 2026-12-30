'use strict';
/* Turns a song into MP3 data: Chromium reads it, LAME (wasm-media-encoders) writes it. main.js puts tags on it and saves it. */

const KBPS = 256; // like on the iPhone: well above usual downloads, so the second compression isn't audible
const MAX_MINUTES = 90; // the whole song is unpacked in memory
let lame;

/** `progress` gets 0…1. Throws an Error with a text for the user. */
async function toMp3(path, tags, progress) {
  if (tags.seconds > MAX_MINUTES * 60) throw new Error(`it's longer than ${MAX_MINUTES} minutes`);
  // MP3 at this bitrate only allows a few sample rates: stay in the song's family (48 or 44.1 kHz)
  const rate = tags.sampleRate && tags.sampleRate % 8000 === 0 ? 48000 : 44100;
  const data = await (await fetch('file?p=' + encodeURIComponent(path))).arrayBuffer();
  let pcm;
  try { pcm = await new OfflineAudioContext(2, 1, rate).decodeAudioData(data); } catch { throw new Error("its sound can't be read"); }
  // the length of plain .aac files is only a guess
  if (!/\.aac$/i.test(path) && pcm.duration < tags.seconds - 2) throw new Error("only a part of it can be read");
  if (pcm.numberOfChannels > 2) { // surround → stereo
    const mix = new OfflineAudioContext(2, pcm.length, rate), src = mix.createBufferSource();
    src.buffer = pcm; src.connect(mix.destination); src.start();
    pcm = await mix.startRendering();
  }
  lame ||= await WasmMediaEncoder.createEncoder('audio/mpeg', await (await fetch('lame.wasm')).arrayBuffer());
  const sides = Array.from({ length: pcm.numberOfChannels }, (_, i) => pcm.getChannelData(i)), parts = [];
  lame.configure({ sampleRate: rate, outputSampleRate: rate, channels: sides.length, bitrate: KBPS });
  for (let i = 0; i < pcm.length; i += rate) {
    parts.push(lame.encode(sides.map(s => s.subarray(i, i + rate))).slice());
    progress(i / pcm.length);
    await new Promise(r => setTimeout(r)); // keeps the window responsive
  }
  parts.push(lame.finalize().slice());
  const size = parts.reduce((n, p) => n + p.length, 0);
  return new Uint8Array(await new Blob([infoFrame(parts.find(p => p.length), size, rate, pcm.length, sides.length), ...parts]).arrayBuffer());
}

/** The silent first frame with the exact length, so players can cut the bit of silence MP3 adds (gapless). */
function infoFrame(first, size, rate, samples, channels) {
  const perFrame = 144 * KBPS * 1000 / rate, frames = Math.round(size / perFrame);
  const f = new Uint8Array(Math.floor(perFrame)), v = new DataView(f.buffer), text = (at, s) => [...s].forEach((c, i) => { f[at + i] = c.charCodeAt(0); });
  f.set(first.subarray(0, 4)); f[2] &= ~2; // same kind of frame, without padding
  const at = 4 + (channels === 1 ? 17 : 32), lameAt = at + 16;
  text(at, 'Info'); v.setUint32(at + 4, 3); v.setUint32(at + 8, frames); v.setUint32(at + 12, size + f.length);
  text(lameAt, 'LAME3.100');
  const before = 576, after = Math.min(4095, Math.max(0, frames * 1152 - samples - before));
  f[lameAt + 21] = before >> 4; f[lameAt + 22] = (before & 15) << 4 | after >> 8; f[lameAt + 23] = after & 255;
  return f;
}
