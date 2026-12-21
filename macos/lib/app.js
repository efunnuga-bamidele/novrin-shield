// Novrin Shield for Mac: the app's own small rules, kept out of main.js so they run under plain Node.
// The tray look per score band, the commands it runs (freshclam, launchctl, brew), saved settings,
// and the Downloads watcher that scans a new file once it has finished writing.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { band } = require('./checks');
const { LABEL } = require('./system');

// Teal from 80, amber below (never red); a monochrome template while the score is not known.
function trayLook(value) {
  const b = value == null ? null : band(value);
  return {
    image: b ? `tray-${b}` : 'trayTemplate',
    tooltip: b ? `Security score: ${value} of 100` : 'Checking your security…',
  };
}
const gradeWord = v => (v == null ? 'Not known' : v >= 80 ? 'Good' : v >= 50 ? 'Fair' : 'Needs work');

const freshclamCommand = (freshclam, dbDir) => ({ file: freshclam,
  args: [`--config-file=${path.join(dbDir, 'freshclam.conf')}`, `--datadir=${dbDir}`, '--stdout'] });
const bootstrapCommand = (uid, plistPath) => ({ file: '/bin/launchctl', args: ['bootstrap', `gui/${uid}`, plistPath] });
const bootoutCommand = uid => ({ file: '/bin/launchctl', args: ['bootout', `gui/${uid}/${LABEL}`] });
const brewInstallCommand = brew => (brew ? { file: brew, args: ['install', 'clamav'] } : null);

const DEFAULTS = { watchDownloads: false, dnsProtocol: 'HTTPS', lastScan: null };
function loadSettings(file) {
  try { return { ...DEFAULTS, ...JSON.parse(fs.readFileSync(file, 'utf8')) }; } catch { return { ...DEFAULTS }; }
}
function saveSettings(file, settings) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(`${file}.tmp`, JSON.stringify(settings, null, 2), { mode: 0o600 });
  fs.renameSync(`${file}.tmp`, file);
}

// A single-file Downloads (watch) scan never replaces the last real quick, full or scheduled result.
function recordScan(settings, result) {
  if (result.kind === 'watch') return false;
  const { log, ...summary } = result;
  settings.lastScan = { ...summary, errors: summary.errors.length };
  return true;
}
function scanMessage(r, stopped) {
  const n = r.moved.length;
  if (n) return `Found ${n} harmful file${n === 1 ? '' : 's'} and moved ${n === 1 ? 'it' : 'them'} to quarantine.`;
  if (r.infected) return `Found ${r.infected} harmful file${r.infected === 1 ? '' : 's'} that could not be moved.`;
  if (stopped) return 'Scan stopped.';
  return r.result === 'clean' ? 'Scan finished. Nothing harmful found.'
    : r.result === 'incomplete' ? 'Scan finished. Some files could not be read.' : 'The scan could not finish.';
}

// Partial downloads (Chrome, Safari, Firefox) and hidden files are never scanned while they grow.
const PARTIAL = /\.(crdownload|download|part|partial|tmp)$/i;
const ignoredName = name => !name || name.startsWith('.') || PARTIAL.test(name);
const sleep = ms => new Promise(r => setTimeout(r, ms));

class DownloadsWatcher {
  constructor({ dir, onFile, settleMs = 2000 }) {
    Object.assign(this, { dir, onFile, settleMs, pending: new Set(), skipped: new Map() });
  }
  start() { this.watcher = fs.watch(this.dir, (_e, name) => this.seen(name && String(name))); this.watcher.on('error', () => {}); }
  stop() { if (this.watcher) this.watcher.close(); this.watcher = null; }
  skip(file, ms = 60000) { this.skipped.set(file, Date.now() + ms); }  // e.g. a file put back from quarantine
  seen(name) {
    if (ignoredName(name)) return;
    const file = path.join(this.dir, name);
    if ((this.skipped.get(file) || 0) > Date.now() || this.pending.has(file)) return;
    this.pending.add(file);
    this.settled(file).then(ok => { this.pending.delete(file); if (ok && this.watcher) this.onFile(file); });
  }
  async settled(file) {  // a regular file whose size and time stayed the same for settleMs
    let last = null;
    for (;;) {
      await sleep(this.settleMs);
      let st;
      try { st = fs.lstatSync(file); } catch { return false; }
      if (!st.isFile()) return false;
      const now = `${st.size}:${st.mtimeMs}`;
      if (now === last) return true;
      last = now;
    }
  }
}

module.exports = { trayLook, gradeWord, freshclamCommand, bootstrapCommand, bootoutCommand, brewInstallCommand,
  loadSettings, saveSettings, recordScan, scanMessage, ignoredName, DownloadsWatcher };
