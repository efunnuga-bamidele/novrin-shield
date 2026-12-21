'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const A = require('../lib/app');

test('tray look: teal from 80, amber below, template while unknown', () => {
  assert.equal(A.trayLook(80).image, 'tray-good');
  assert.equal(A.trayLook(79).image, 'tray-fair');
  assert.equal(A.trayLook(49).image, 'tray-attention');
  assert.equal(A.trayLook(null).image, 'trayTemplate');
  for (const n of ['tray-good', 'tray-fair', 'tray-attention', 'trayTemplate']) {
    assert.ok(fs.existsSync(path.join(__dirname, '..', 'assets', `${n}@2x.png`)), n);
  }
});

test('commands: freshclam uses the app folder; launchctl and brew are fixed', () => {
  assert.deepEqual(A.freshclamCommand('/f', '/d/clamav').args, ['--config-file=/d/clamav/freshclam.conf', '--datadir=/d/clamav', '--stdout']);
  assert.deepEqual(A.bootoutCommand(501).args, ['bootout', 'gui/501/org.novrin.shield.mac.weekly-scan']);
  assert.deepEqual(A.bootstrapCommand(501, '/p.plist').args, ['bootstrap', 'gui/501', '/p.plist']);
  assert.equal(A.brewInstallCommand(null), null);
  assert.deepEqual(A.brewInstallCommand('/opt/homebrew/bin/brew').args, ['install', 'clamav']);
});

test('settings: defaults, saved and read back', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'novrin-shield-test-'));
  try {
    const f = path.join(dir, 'settings.json');
    assert.deepEqual(A.loadSettings(f), { watchDownloads: false, dnsProtocol: 'HTTPS', lastScan: null });
    A.saveSettings(f, { ...A.loadSettings(f), watchDownloads: true });
    assert.equal(A.loadSettings(f).watchDownloads, true);
    assert.equal(fs.statSync(f).mode & 0o777, 0o600);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('downloads watcher: scans a finished file once; skips partial, hidden and put-back files', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'novrin-shield-test-'));
  const seen = [];
  const w = new A.DownloadsWatcher({ dir, onFile: f => seen.push(path.basename(f)), settleMs: 300 });
  try {
    assert.ok(A.ignoredName('x.crdownload') && A.ignoredName('.DS_Store') && A.ignoredName('a.download') && !A.ignoredName('a.pdf'));
    w.start();
    w.skip(path.join(dir, 'restored.txt'));
    fs.writeFileSync(path.join(dir, 'big.zip.crdownload'), 'part');
    fs.writeFileSync(path.join(dir, 'restored.txt'), 'back');
    fs.writeFileSync(path.join(dir, 'file.pdf'), 'a');
    setTimeout(() => fs.appendFileSync(path.join(dir, 'file.pdf'), 'b'), 150);
    await new Promise(r => setTimeout(r, 1500));
    assert.deepEqual(seen, ['file.pdf']);
  } finally { w.stop(); fs.rmSync(dir, { recursive: true, force: true }); }
});

test('recordScan: a single-file watch scan never replaces the last real scan', () => {
  const real = { kind: 'quick', result: 'clean', moved: [], notMoved: [], errors: [{}], log: 'x' };
  const s = { lastScan: null };
  assert.equal(A.recordScan(s, real), true);
  assert.equal(s.lastScan.kind, 'quick'); assert.equal(s.lastScan.errors, 1); assert.ok(!('log' in s.lastScan));
  assert.equal(A.recordScan(s, { ...real, kind: 'watch', result: 'infected' }), false);
  assert.equal(s.lastScan.kind, 'quick'); assert.equal(s.lastScan.result, 'clean');
  assert.equal(A.recordScan(s, { ...real, kind: 'scheduled' }), true);
});

test('scanMessage: a scan the user stopped says so', () => {
  const r = { moved: [], infected: 0, result: 'incomplete' };
  assert.equal(A.scanMessage(r, true), 'Scan stopped.');
  assert.match(A.scanMessage(r, false), /could not be read/);
  assert.match(A.scanMessage({ ...r, infected: 1 }, true), /could not be moved/);
});
