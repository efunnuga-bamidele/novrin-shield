// The only bridge from the pages to the app: read the state, ask for an action, hear about changes.
'use strict';
const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('shield', {
  state: () => ipcRenderer.invoke('shield:state'),
  act: (action, arg) => ipcRenderer.invoke('shield:act', action, arg),
  onState: cb => ipcRenderer.on('shield:state', (_e, s) => cb(s)),
});
