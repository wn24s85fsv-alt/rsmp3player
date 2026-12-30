'use strict';
const { contextBridge, ipcRenderer, webUtils } = require('electron');
const call = name => (...args) => ipcRenderer.invoke(name, ...args);
contextBridge.exposeInMainWorld('pc', {
  library: call('library'), chooseFolder: call('chooseFolder'), removeFolder: call('removeFolder'), rescan: call('rescan'),
  pickSongs: call('pickSongs'), pickSongFolder: call('pickSongFolder'), pickImage: call('pickImage'),
  expand: call('expand'), readTags: call('readTags'), saveSong: call('saveSong'), moveSong: call('moveSong'), mp3Problem: call('mp3Problem'), saveMp3: call('saveMp3'), playlists: call('playlists'),
  openFormatter: call('openFormatter'), waitingSongs: call('waitingSongs'), closeFormatter: call('closeFormatter'), setBackground: call('setBackground'),
  pickVideo: call('pickVideo'), setVideo: call('setVideo'), version: call('version'),
  onSeen: fn => ipcRenderer.on('seen', (_, v) => fn(v)),
  update: call('update'), installUpdate: call('installUpdate'),
  unsaved: n => ipcRenderer.send('unsaved', n),
  pathOf: file => webUtils.getPathForFile(file),
  onLibrary: fn => ipcRenderer.on('library', (_, lib) => fn(lib)),
  onMoved: fn => ipcRenderer.on('moved', (_, from, to) => fn(from, to)),
  onSongs: fn => ipcRenderer.on('songs', (_, paths) => fn(paths)),
  onUpdate: fn => ipcRenderer.on('update', (_, v) => fn(v))
});
