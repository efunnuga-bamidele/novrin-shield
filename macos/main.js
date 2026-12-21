// Novrin Shield for Mac: the menu-bar app. A tray icon coloured by the security score, a popover
// under it, and a full window. Started with --scheduled-scan (the weekly LaunchAgent) it scans
// quietly, notifies only when it finds something, and exits.
'use strict';
const { app, BrowserWindow, Tray, Menu, nativeImage, ipcMain, shell, Notification, screen } = require('electron');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFile } = require('node:child_process');
const checks = require('./lib/checks');
const av = require('./lib/av');
const sys = require('./lib/system');
const A = require('./lib/app');

const SCHEDULED = process.argv.includes('--scheduled-scan');
const HOME = os.homedir();
const DOWNLOADS = path.join(HOME, 'Downloads');
const AGENT = path.join(HOME, 'Library', 'LaunchAgents', `${sys.LABEL}.plist`);
let data, dbDir, settingsFile, quarantine, allowList, settings;
let stopped = false;
let tray = null, popover = null, mainWin = null, watcher = null, scanChild = null;

const state = {
  checking: false, results: [], score: { value: null, band: null, attention: 0, unknown: 0 },
  scanning: '', scanStarted: null, busy: '', message: '', log: '',
};

function run({ file, args }) {  // { code, out }; never throws
  return new Promise(resolve => execFile(file, args, { maxBuffer: 32 << 20 }, (err, stdout, stderr) =>
    resolve({ code: err ? (typeof err.code === 'number' ? err.code : 1) : 0, out: `${stdout || ''}${stderr || ''}` })));
}
function snapshot() {
  let sigDate = null;
  for (const f of ['daily.cld', 'daily.cvd', 'main.cld', 'main.cvd']) {
    try { sigDate = Math.max(sigDate || 0, fs.statSync(path.join(dbDir, f)).mtimeMs); } catch { /* none */ }
  }
  return { ...state, results: state.results.map(({ id, title, why, status }) => ({ id, title, why, status })),
    clamav: { installed: !!av.findTool('clamscan'), brew: !!av.findTool('brew'), signatures: av.signaturesPresent(dbDir), sigDate },
    quarantine: quarantine.list(), lastScan: settings.lastScan,
    settings: { weekly: fs.existsSync(AGENT), watch: settings.watchDownloads, dnsProtocol: settings.dnsProtocol,
      openAtLogin: app.getLoginItemSettings().openAtLogin } };
}
function publish(patch = {}) {
  Object.assign(state, patch);
  const s = snapshot();
  for (const w of [popover, mainWin]) if (w && !w.isDestroyed()) w.webContents.send('shield:state', s);
  if (tray) {
    const look = A.trayLook(state.score.value);
    tray.setImage(nativeImage.createFromPath(path.join(__dirname, 'assets', `${look.image}.png`)));
    tray.setToolTip(state.scanning ? 'Scanning files…' : look.tooltip);
  }
}
const say = message => publish({ message });

// --- Check-up ------------------------------------------------------------------------------
async function checkup() {
  if (state.checking) return;
  publish({ checking: true });
  const { results, score } = await checks.checkup();
  console.log(`Novrin Shield: security score ${score.value == null ? 'unknown' : score.value} (${score.band || 'unknown'}), `
    + `${score.attention} need attention, ${score.unknown} unknown`);
  publish({ checking: false, results, score });
}

// --- Scans ---------------------------------------------------------------------------------
let chain = Promise.resolve();  // one clamscan at a time: each loads the whole signature set
function exclusive(fn) { const p = chain.then(fn, fn); chain = p.catch(() => {}); return p; }

async function updateSignatures(quiet) {
  const freshclam = av.findTool('freshclam');
  if (!freshclam) return false;
  fs.mkdirSync(dbDir, { recursive: true });
  fs.writeFileSync(path.join(dbDir, 'freshclam.conf'), av.freshclamConfig(dbDir));
  if (!quiet) publish({ busy: 'signatures', message: '' });
  const r = await run(A.freshclamCommand(freshclam, dbDir));
  if (!quiet) publish({ busy: '', log: r.out, message: r.code === 0 ? 'Scan definitions are up to date.' : 'Scan definitions could not be updated.' });
  return r.code === 0;
}
function scanTargets(kind, files) { return kind === 'quick' ? av.quickTargets(HOME) : kind === 'full' ? [HOME] : files; }
async function scanNow(kind, files, quiet) {
  const clamscan = av.findTool('clamscan');
  if (!clamscan) { if (!quiet) say('The file scanner is not installed.'); return null; }
  if (!av.signaturesPresent(dbDir) && !(await updateSignatures(quiet))) { if (!quiet) say('Scan definitions have not been downloaded yet.'); return null; }
  return exclusive(async () => {
    const visible = kind !== 'watch';
    if (visible) stopped = false;
    if (visible) publish({ scanning: kind, scanStarted: Date.now(), message: '' });
    let r;
    try {
      r = await av.scan({ kind, targets: scanTargets(kind, files), clamscan, dbDir, quarantine, allow: allowList,
        runner: cmd => av.runCommand(cmd, child => { if (visible) scanChild = child; }) });
    } catch (e) { r = { kind, result: 'error', infected: 0, moved: [], notMoved: [], errors: [], log: e.message, time: new Date().toISOString() }; }
    scanChild = null;
    const { log } = r;
    if (A.recordScan(settings, r)) A.saveSettings(settingsFile, settings);
    const message = A.scanMessage(r, visible && stopped);
    if (r.infected && (quiet || !(mainWin && mainWin.isVisible()))) notify(message);
    publish(visible ? { scanning: '', scanStarted: null, message, log } : {});
    return r;
  });
}
function notify(body) { if (Notification.isSupported()) new Notification({ title: 'Novrin Shield', body }).show(); }

// Starts a scan without waiting for it; a failure resets the scanning state and is reported.
function startScan(kind, files, quiet) {
  return scanNow(kind, files, quiet).catch(e => { publish({ scanning: '', scanStarted: null }); say(`The scan could not finish. ${e.message}`); });
}

function setWatching(on) {
  if (watcher) { watcher.stop(); watcher = null; }
  if (on && fs.existsSync(DOWNLOADS)) {
    watcher = new A.DownloadsWatcher({ dir: DOWNLOADS, onFile: f => startScan('watch', [f], true) });
    watcher.start();
  }
}

// --- Actions from the windows (every argument checked here) ----------------------------------
const bool = v => { if (typeof v !== 'boolean') throw new Error('expected true or false'); return v; };
const ACTIONS = {
  checkup: () => checkup(),
  scan: kind => {
    if (kind !== 'quick' && kind !== 'full') throw new Error('unknown scan');
    startScan(kind);
  },
  stopScan: () => { if (scanChild) { stopped = true; scanChild.kill('SIGTERM'); } },
  updateSignatures: () => updateSignatures(false),
  async installClamav() {
    const cmd = A.brewInstallCommand(av.findTool('brew'));
    if (!cmd) { say('Install Homebrew from brew.sh first, then come back and install ClamAV.'); return; }
    publish({ busy: 'install', message: '' });
    const r = await run(cmd);
    publish({ busy: '', log: r.out, message: r.code === 0 ? 'ClamAV is installed.' : 'ClamAV could not be installed.' });
  },
  openHomebrew: () => shell.openExternal('https://brew.sh'),
  restore(id) {
    const meta = quarantine.list().find(m => m.id === id);
    if (meta && watcher) watcher.skip(meta.path);
    const restored = quarantine.restore(String(id));
    allowList.add(restored);  // not flagged again while its content is unchanged
    say('The file was put back where it was.');
  },
  delete(id) { quarantine.delete(String(id)); say('The file was deleted for good.'); },
  async setWeekly(on) {
    const uid = process.getuid();
    if (bool(on)) {
      const program = app.isPackaged ? [process.execPath] : [process.execPath, app.getAppPath()];
      fs.mkdirSync(path.dirname(AGENT), { recursive: true });
      fs.writeFileSync(AGENT, sys.launchAgentPlist(program));
      await run(A.bootoutCommand(uid));
      const r = await run(A.bootstrapCommand(uid, AGENT));
      say(r.code === 0 ? 'A quick scan will run every Monday at noon.' : `The weekly scan could not be set up. ${r.out.trim()}`);
    } else {
      await run(A.bootoutCommand(uid));
      fs.rmSync(AGENT, { force: true });
      say('The weekly scan is off.');
    }
  },
  setWatch(on) {
    settings.watchDownloads = bool(on); A.saveSettings(settingsFile, settings); setWatching(on);
    say(on ? 'New downloads are now checked as they arrive.' : 'New downloads are no longer checked as they arrive.');
  },
  async setFirewall({ setting, on } = {}) {
    const cmd = sys.firewallCommand(setting, on);  // throws on anything but the two fixed settings
    const what = setting === 'firewall' ? 'The firewall' : 'Stealth mode';
    publish({ busy: setting, message: '' });
    const r = await run(cmd);
    publish({ busy: '', message: r.code === 0 ? `${what} is ${on ? 'on' : 'off'}.`
      : /-128|cancel/i.test(r.out) ? `${what} was not changed: permission was not given.` : `${what} could not be changed.` });
    checkup();
  },
  async installDns(protocol) {
    if (protocol !== 'HTTPS' && protocol !== 'TLS') throw new Error('unknown DNS protocol');
    settings.dnsProtocol = protocol; A.saveSettings(settingsFile, settings);
    const file = path.join(data, 'Novrin Shield encrypted DNS.mobileconfig');
    fs.writeFileSync(file, sys.dnsProfile({ protocol }));
    await run({ file: '/usr/bin/open', args: [file] });
    say('Now approve it in System Settings: General › Device Management, then Install.');
  },
  setOpenAtLogin: on => { app.setLoginItemSettings({ openAtLogin: bool(on) }); },
  openSettings(id) {
    const c = checks.CHECKS.find(x => x.id === id);
    if (!c) throw new Error('unknown check');
    shell.openExternal(c.settings);
  },
  openWindow: () => showMain(),
  dismiss: () => say(''),
  quit: () => app.quit(),
};

// --- Windows and the tray --------------------------------------------------------------------
function makeWindow(view, opts) {
  const w = new BrowserWindow({ show: false, backgroundColor: '#0e1330', ...opts,
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false, sandbox: true } });
  w.loadFile(path.join(__dirname, 'renderer', 'index.html'), { query: { view } });
  w.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  w.webContents.on('will-navigate', e => e.preventDefault());
  return w;
}
function togglePopover() {
  if (!popover || popover.isDestroyed()) {
    popover = makeWindow('popover', { width: 360, height: 540, frame: false, resizable: false, movable: false,
      minimizable: false, maximizable: false, fullscreenable: false, alwaysOnTop: true, skipTaskbar: true });
    popover.on('blur', () => popover.hide());
  }
  if (popover.isVisible()) { popover.hide(); return; }
  const b = tray.getBounds(), [w] = popover.getSize();
  const area = screen.getDisplayNearestPoint({ x: b.x, y: b.y }).workArea;
  const x = Math.min(Math.max(Math.round(b.x + b.width / 2 - w / 2), area.x + 8), area.x + area.width - w - 8);
  popover.setPosition(x, Math.round(b.y + b.height + 4));
  popover.show(); popover.focus();
  publish();
}
function showMain() {
  if (popover && !popover.isDestroyed()) popover.hide();
  if (!mainWin || mainWin.isDestroyed()) {
    mainWin = makeWindow('main', { width: 980, height: 700, minWidth: 820, minHeight: 600, titleBarStyle: 'hiddenInset', title: 'Novrin Shield' });
    mainWin.once('ready-to-show', () => mainWin.show());
    mainWin.on('closed', () => { mainWin = null; if (app.dock) app.dock.hide(); });
  } else mainWin.show();
  if (app.dock) app.dock.show();
  mainWin.focus();
}

if (!app.requestSingleInstanceLock()) app.quit();
else {
  app.on('second-instance', (_e, argv) => (argv.includes('--scheduled-scan') ? startScan('quick', null, true) : showMain()));
  app.whenReady().then(async () => {
    data = app.getPath('userData');
    dbDir = path.join(data, 'clamav');
    settingsFile = path.join(data, 'settings.json');
    quarantine = new av.Quarantine(path.join(data, 'quarantine'));
    allowList = new av.AllowList(path.join(data, 'allowlist.json'));
    settings = A.loadSettings(settingsFile);
    if (app.dock) app.dock.hide();
    if (SCHEDULED) {  // refresh the definitions, scan, notify on threats, exit
      if (av.findTool('freshclam')) await updateSignatures(true);
      await scanNow('quick', null, true);
      setTimeout(() => app.quit(), 3000);
      return;
    }
    Menu.setApplicationMenu(Menu.buildFromTemplate([{ role: 'appMenu' }, { role: 'editMenu' }, { role: 'windowMenu' }]));
    ipcMain.handle('shield:state', () => snapshot());
    ipcMain.handle('shield:act', async (_e, action, arg) => {
      if (!Object.hasOwn(ACTIONS, action)) throw new Error('unknown action');
      try { await ACTIONS[action](arg); } catch (e) { say(e.message); }
      publish();
    });
    tray = new Tray(nativeImage.createFromPath(path.join(__dirname, 'assets', 'trayTemplate.png')));
    tray.on('click', togglePopover);
    tray.on('right-click', () => tray.popUpContextMenu(Menu.buildFromTemplate([
      { label: 'Open Novrin Shield', click: showMain },
      { label: 'Quick scan', click: () => startScan('quick') },
      { label: 'Check now', click: () => checkup() },
      { type: 'separator' }, { label: 'Quit Novrin Shield', role: 'quit' }])));
    setWatching(settings.watchDownloads);
    publish();
    checkup();
    setInterval(checkup, 30 * 60 * 1000);
  });
  app.on('window-all-closed', () => {});  // the tray keeps running
}
