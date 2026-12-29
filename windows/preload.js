'use strict';
const { contextBridge, ipcRenderer, webUtils } = require('electron');
const call = name => (...args) => ipcRenderer.invoke(name, ...args);
contextBridge.exposeInMainWorld('pc', {
  library: call('library'), chooseFolder: call('chooseFolder'), rescan: call('rescan'),
  pickSongs: call('pickSongs'), pickSongFolder: call('pickSongFolder'), pickImage: call('pickImage'),
  expand: call('expand'), readTags: call('readTags'), writeTags: call('writeTags'), setBackground: call('setBackground'),
  unsaved: n => ipcRenderer.send('unsaved', n),
  pathOf: file => webUtils.getPathForFile(file),
  onLibrary: fn => ipcRenderer.on('library', (_, lib) => fn(lib)),
  onUpdate: fn => ipcRenderer.on('update', (_, v) => fn(v))
});
