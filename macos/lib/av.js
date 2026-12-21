// Novrin Shield for Mac: virus scans with ClamAV, run as you at the lowest CPU and disk priority
// (nice -n 19, taskpolicy -b). Signatures are kept in the app's own data folder (freshclam with
// its own config there; Homebrew's files are never edited). Threats move to a quarantine folder
// (0700) in the same data folder, stored with mode 000, and can be put back or deleted.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawn } = require('node:child_process');

const BREW_BINS = ['/opt/homebrew/bin', '/usr/local/bin'];
function findTool(name, dirs = BREW_BINS) {
  for (const d of dirs) { const p = path.join(d, name); if (fs.existsSync(p)) return p; }
  return null;
}

// --- clamscan output ---------------------------------------------------------------------------
// "PATH: THREAT FOUND" per threat, then a summary with "Scanned files: N".
function parseClamscan(text) {
  const threats = [], errors = [];
  let scanned = null;
  for (const line of text.split('\n')) {
    let m;
    if ((m = line.match(/^(.*): (\S+) FOUND$/))) threats.push({ path: m[1], threat: m[2] });
    else if ((m = line.match(/^(.*): (.*) ERROR$/))) errors.push({ path: m[1], error: m[2] });
    else if ((m = line.match(/^Scanned files: (\d+)/))) scanned = Number(m[1]);
  }
  return { threats, errors, scanned };
}
// clamscan exits 0 clean, 1 found, 2 error (some files unreadable, or no database).
function verdict(code, parsed) {
  if (parsed.threats.length > 0) return 'infected';
  if (code === 0) return 'clean';
  return parsed.scanned > 0 ? 'incomplete' : 'error';
}

// --- Quarantine ------------------------------------------------------------------------------
class Quarantine {
  constructor(dir) { this.dir = dir; }
  ensure() { fs.mkdirSync(this.dir, { recursive: true, mode: 0o700 }); fs.chmodSync(this.dir, 0o700); }
  file(id, ext) {
    if (!/^\d{14}-[0-9a-f]{8}$/.test(id)) throw new Error(`no quarantine entry '${id}'`);
    return path.join(this.dir, `${id}.${ext}`);
  }
  add(filePath, threat) {  // a regular file (not a link) is moved in; returns the id
    const st = fs.lstatSync(filePath);
    if (!st.isFile()) throw new Error(`${filePath} is not a regular file`);
    this.ensure();
    const id = `${new Date().toISOString().replace(/\D/g, '').slice(0, 14)}-${crypto.randomBytes(4).toString('hex')}`;
    const dest = this.file(id, 'quarantined');
    const metaFile = this.file(id, 'json');
    const meta = { id, path: filePath, threat, date: new Date().toISOString(), mode: st.mode & 0o777 };
    writeAtomic(metaFile, JSON.stringify(meta));  // the record first: a crash never leaves an unlisted file
    try {
      move(filePath, dest);
    } catch (e) { fs.rmSync(metaFile, { force: true }); throw e; }
    fs.chmodSync(dest, 0o000);
    return id;
  }
  list() {
    if (!fs.existsSync(this.dir)) return [];
    return fs.readdirSync(this.dir).filter(f => f.endsWith('.json')).sort()
      .map(f => { try { return JSON.parse(fs.readFileSync(path.join(this.dir, f), 'utf8')); } catch { return null; } })
      .filter(m => m && typeof m === 'object');  // a damaged record is skipped, not fatal
  }
  restore(id) {
    const meta = JSON.parse(fs.readFileSync(this.file(id, 'json'), 'utf8'));
    if (!path.isAbsolute(meta.path)) throw new Error(`quarantine entry '${id}' has no original path`);
    if (fs.existsSync(meta.path)) throw new Error(`'${meta.path}' exists; move it away first`);
    fs.mkdirSync(path.dirname(meta.path), { recursive: true });
    const src = this.file(id, 'quarantined');
    fs.chmodSync(src, meta.mode || 0o600);
    try { moveNoClobber(src, meta.path); } catch (e) { fs.chmodSync(src, 0o000); throw e; }
    fs.rmSync(this.file(id, 'json'));
    return meta.path;
  }
  delete(id) {
    const meta = this.file(id, 'json');
    if (!fs.existsSync(meta)) throw new Error(`no quarantine entry '${id}'`);
    fs.rmSync(this.file(id, 'quarantined'), { force: true });
    fs.rmSync(meta);
  }
}
function move(from, to) {  // rename, or copy and remove across volumes
  try { fs.renameSync(from, to); } catch (e) {
    if (e.code !== 'EXDEV') throw e;
    fs.copyFileSync(from, to); fs.rmSync(from);
  }
}

function writeAtomic(file, text) {  // temp file in the same folder, then rename; mode 0600
  const tmp = `${file}.${process.pid}.tmp`;
  try {
    fs.writeFileSync(tmp, text, { mode: 0o600 });
    fs.renameSync(tmp, file);
  } catch (e) { fs.rmSync(tmp, { force: true }); throw e; }
}
// Move FROM to TO but never replace an existing TO: a hard link fails if TO exists; where links
// are not possible (another volume) copy with COPYFILE_EXCL. FROM is removed only after that.
function moveNoClobber(from, to) {
  const exists = () => new Error(`'${to}' already exists; move it away first`);
  try { fs.linkSync(from, to); } catch (e) {
    if (e.code === 'EEXIST') throw exists();
    try { fs.copyFileSync(from, to, fs.constants.COPYFILE_EXCL); } catch (c) {
      if (c.code === 'EEXIST') throw exists();
      throw c;
    }
  }
  fs.rmSync(from);
}

// The allow-list: files the user put back from quarantine, by real path and SHA-256 of the content.
// A detection is skipped only while both still match, so a changed file is scanned again.
function sha256File(file) {
  const h = crypto.createHash('sha256'), buf = Buffer.alloc(1 << 20), fd = fs.openSync(file, 'r');
  try { for (let n; (n = fs.readSync(fd, buf, 0, buf.length, null)) > 0;) h.update(buf.subarray(0, n)); } finally { fs.closeSync(fd); }
  return h.digest('hex');
}
class AllowList {
  constructor(file) { this.file = file; }
  entries() {
    try { const a = JSON.parse(fs.readFileSync(this.file, 'utf8')); return Array.isArray(a) ? a : []; } catch { return []; }
  }
  add(filePath) {
    const real = fs.realpathSync(filePath), sha256 = sha256File(real);
    const rest = this.entries().filter(e => e.path !== real);
    fs.mkdirSync(path.dirname(this.file), { recursive: true });
    writeAtomic(this.file, JSON.stringify([...rest, { path: real, sha256, date: new Date().toISOString() }], null, 2));
  }
  permits(filePath) {
    try {
      const real = fs.realpathSync(filePath);
      const e = this.entries().find(x => x.path === real);
      return !!e && e.sha256 === sha256File(real);
    } catch { return false; }
  }
}

// --- Scanning --------------------------------------------------------------------------------
function quickTargets(home) {
  return ['Downloads', 'Desktop', 'Documents', 'Library/LaunchAgents']
    .map(d => path.join(home, d)).filter(d => fs.existsSync(d));
}
function inside(file, targets) {
  return targets.some(t => file === t || file.startsWith(t.endsWith('/') ? t : `${t}/`));
}
// The command line: low priority, the app's own database, the quarantine never rescanned.
function scanCommand({ clamscan, dbDir, quarantineDir, targets }) {
  const args = ['-n', '19', '/usr/sbin/taskpolicy', '-b', clamscan, '--recursive', '--infected', '--stdout',
    `--database=${dbDir}`];
  if (quarantineDir) args.push(`--exclude-dir=^${quarantineDir}`);
  return { file: '/usr/bin/nice', args: args.concat('--', targets) };
}
function runCommand({ file, args }, onSpawn) {
  return new Promise(resolve => {
    const child = spawn(file, args, { stdio: ['ignore', 'pipe', 'pipe'] });
    if (onSpawn) onSpawn(child);
    let out = '';
    child.stdout.on('data', d => { out += d; });
    child.stderr.on('data', d => { out += d; });
    child.on('error', e => resolve({ code: 2, out: `${out}${e.message}\n` }));
    child.on('close', code => resolve({ code: code == null ? 2 : code, out }));
  });
}
// Scan TARGETS; threats inside them that are regular files are quarantined.
async function scan({ kind, targets, clamscan, dbDir, quarantine, allow, runner = runCommand }) {
  if (!clamscan) throw new Error('ClamAV is not installed');
  const real = targets.map(t => fs.realpathSync(t));
  const { code, out } = await runner(scanCommand({ clamscan, dbDir, quarantineDir: quarantine.dir, targets: real }));
  const parsed = parseClamscan(out);
  const allowed = parsed.threats.filter(t => allow && allow.permits(t.path));  // put back by the user, unchanged since
  parsed.threats = parsed.threats.filter(t => !allowed.includes(t));
  const moved = [], notMoved = [];
  for (const t of parsed.threats) {
    let ok = false;
    try { ok = inside(fs.realpathSync(t.path), real) && fs.lstatSync(t.path).isFile(); } catch { ok = false; }
    if (!ok) { notMoved.push(t); continue; }
    try { moved.push({ ...t, id: quarantine.add(t.path, t.threat) }); } catch { notMoved.push(t); }
  }
  return { time: new Date().toISOString(), kind, result: verdict(code === 1 && allowed.length ? 0 : code, parsed), scanned: parsed.scanned,
    infected: parsed.threats.length, moved, notMoved, allowed, errors: parsed.errors, log: out };
}

// freshclam's config in the app's folder, from nothing but the official mirror.
function freshclamConfig(dbDir) {
  return `# Written by Novrin Shield for Mac\nDatabaseDirectory ${dbDir}\nDatabaseMirror database.clamav.net\nNotifyClamd no\n`;
}
function signaturesPresent(dbDir) {
  return ['main.cvd', 'main.cld', 'daily.cvd', 'daily.cld'].some(f => fs.existsSync(path.join(dbDir, f)));
}

module.exports = { findTool, parseClamscan, verdict, Quarantine, quickTargets, scanCommand, runCommand, scan,
  freshclamConfig, signaturesPresent, AllowList };
