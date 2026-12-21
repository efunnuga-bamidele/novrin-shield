'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');
const checks = require('../lib/checks');
const av = require('../lib/av');
const sys = require('../lib/system');

const fixture = name => fs.readFileSync(path.join(__dirname, 'fixtures', name), 'utf8');
const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'novrin-shield-test-'));
const { OK, ATTENTION, UNKNOWN } = checks;

test('weights add up to 100', () => {
  assert.equal(checks.CHECKS.reduce((n, c) => n + c.weight, 0), 100);
  for (const c of checks.CHECKS) assert.match(c.settings, /^x-apple\.systempreferences:/);
});

test('bands: good from 80, fair from 50', () => {
  assert.equal(checks.band(100), 'good'); assert.equal(checks.band(80), 'good');
  assert.equal(checks.band(79), 'fair'); assert.equal(checks.band(50), 'fair');
  assert.equal(checks.band(49), 'attention'); assert.equal(checks.band(null), null);
});

test('score: attention costs its weight, unknown keeps its points, all unknown is no score', () => {
  const rs = (statuses) => checks.CHECKS.map((c, i) => ({ ...c, status: statuses[i] ?? OK }));
  assert.deepEqual(checks.score(rs([])), { value: 100, band: 'good', attention: 0, unknown: 0 });
  const s = checks.score(rs([ATTENTION, UNKNOWN, ATTENTION]));  // FileVault 20, stealth 5
  assert.deepEqual(s, { value: 75, band: 'fair', attention: 2, unknown: 1 });
  assert.equal(checks.score(rs(checks.CHECKS.map(() => UNKNOWN))).value, null);
});

test('check parsers read captured macOS output', () => {
  const p = checks.parse;
  assert.equal(p.filevault(fixture('fdesetup.txt')), OK);
  assert.equal(p.filevault(fixture('fdesetup-off.txt')), ATTENTION);
  assert.equal(p.firewall(fixture('fw-global.txt')), ATTENTION);
  assert.equal(p.firewall(fixture('fw-global-on.txt')), OK);
  assert.equal(p.stealth(fixture('fw-stealth.txt')), ATTENTION);
  assert.equal(p.stealth(fixture('fw-stealth-on.txt')), OK);
  assert.equal(p.sip(fixture('csrutil.txt')), OK);
  assert.equal(p.sip(fixture('csrutil-off.txt')), ATTENTION);
  assert.equal(p.gatekeeper(fixture('spctl.txt')), OK);
  assert.equal(p.gatekeeper(fixture('spctl-off.txt')), ATTENTION);
  assert.equal(p.updates(fixture('softwareupdate.txt')), OK);
  assert.equal(p.updates(fixture('softwareupdate.txt').replace('CriticalUpdateInstall = 1', 'CriticalUpdateInstall = 0')), ATTENTION);
  assert.equal(p.screenlock(fixture('screenlock.txt')), OK);  // 300 seconds
  assert.equal(p.screenlock('screenLock delay is 3600 seconds'), ATTENTION);
  assert.equal(p.screenlock('screenLock is off'), ATTENTION);
  assert.equal(p.dns('Profiles:\n  PayloadType com.apple.dnsSettings.managed\n'), OK);
  assert.equal(p.dns('Profiles:\n    User (501) Configuration Profiles:\n'), ATTENTION);
  for (const k of Object.keys(p)) assert.equal(p[k]('zsh: command not found'), UNKNOWN, k);
});

test('checkup with stand-in commands; remote access by port', async () => {
  const sources = { filevault: async () => 'FileVault is On.', firewall: async () => '(State = 1)',
    stealth: async () => 'stealth mode is on', sip: async () => 'status: enabled.', gatekeeper: async () => 'assessments enabled',
    updates: async () => '{ CriticalUpdateInstall = 1; }', dns: async () => { throw new Error('denied'); },
    screenlock: async () => 'screenLock delay is immediate' };
  const r = await checks.checkup({ sources, probe: async port => port === 5900 });
  const by = Object.fromEntries(r.results.map(x => [x.id, x.status]));
  assert.equal(by.dns, UNKNOWN); assert.equal(by.remote, ATTENTION);
  assert.deepEqual(r.score, { value: 95, band: 'good', attention: 1, unknown: 1 });
  assert.equal(await checks.remoteStatus(async () => false), OK);
  assert.equal(await checks.remoteStatus(async () => null), UNKNOWN);
});

test('clamscan output parsing and verdicts', () => {
  const out = '/u/a.exe: Win.Test.EICAR_HDB-1 FOUND\n/u/b: Access denied ERROR\n\n----------- SCAN SUMMARY -----------\nScanned files: 3\nInfected files: 1\n';
  const p = av.parseClamscan(out);
  assert.deepEqual(p.threats, [{ path: '/u/a.exe', threat: 'Win.Test.EICAR_HDB-1' }]);
  assert.deepEqual(p.errors, [{ path: '/u/b', error: 'Access denied' }]);
  assert.equal(p.scanned, 3);
  assert.equal(av.verdict(1, p), 'infected');
  assert.equal(av.verdict(0, av.parseClamscan('Scanned files: 2')), 'clean');
  assert.equal(av.verdict(2, av.parseClamscan('Scanned files: 2')), 'incomplete');
  assert.equal(av.verdict(2, av.parseClamscan('LibClamAV Error: no database')), 'error');
});

test('scan command runs at low priority with the app database', () => {
  const c = av.scanCommand({ clamscan: '/opt/homebrew/bin/clamscan', dbDir: '/d', quarantineDir: '/q', targets: ['/x'] });
  assert.equal(c.file, '/usr/bin/nice');
  assert.deepEqual(c.args.slice(0, 5), ['-n', '19', '/usr/sbin/taskpolicy', '-b', '/opt/homebrew/bin/clamscan']);
  assert.ok(c.args.includes('--database=/d') && c.args.includes('--exclude-dir=^/q'));
  assert.deepEqual(c.args.slice(-2), ['--', '/x']);
});

test('scan with a stand-in scanner quarantines only regular files inside the targets', async () => {
  const dir = tmp(), outside = tmp();
  try {
    fs.writeFileSync(path.join(dir, 'bad'), 'x');
    fs.writeFileSync(path.join(outside, 'other'), 'x');
    fs.symlinkSync(path.join(outside, 'other'), path.join(dir, 'link'));
    const real = fs.realpathSync(dir), realOut = fs.realpathSync(outside);
    const runner = async () => ({ code: 1, out: `${real}/bad: Evil FOUND\n${realOut}/other: Evil FOUND\n${real}/link: Evil FOUND\nScanned files: 3\n` });
    const q = new av.Quarantine(path.join(dir, 'q'));
    const r = await av.scan({ kind: 'custom', targets: [dir], clamscan: '/bin/false', dbDir: '/d', quarantine: q, runner });
    assert.equal(r.result, 'infected');
    assert.deepEqual(r.moved.map(m => m.threat), ['Evil']);
    assert.equal(r.notMoved.length, 2);
    assert.ok(fs.existsSync(path.join(outside, 'other')));
  } finally { fs.rmSync(dir, { recursive: true, force: true }); fs.rmSync(outside, { recursive: true, force: true }); }
});

test('quarantine: 0700 folder, file stored 000, restore and delete', () => {
  const dir = tmp();
  try {
    const f = path.join(dir, 'Downloads', 'x.bin');
    fs.mkdirSync(path.dirname(f)); fs.writeFileSync(f, 'payload', { mode: 0o640 });
    const q = new av.Quarantine(path.join(dir, 'quarantine'));
    const id = q.add(f, 'Some.Threat');
    assert.ok(!fs.existsSync(f));
    assert.equal(fs.statSync(q.dir).mode & 0o777, 0o700);
    assert.equal(fs.statSync(path.join(q.dir, `${id}.quarantined`)).mode & 0o777, 0);
    assert.deepEqual(q.list().map(e => [e.id, e.threat, e.path]), [[id, 'Some.Threat', f]]);
    assert.equal(q.restore(id), f);
    assert.equal(fs.readFileSync(f, 'utf8'), 'payload');
    assert.equal(fs.statSync(f).mode & 0o777, 0o640);
    assert.deepEqual(q.list(), []);
    const id2 = q.add(f, 'T');
    fs.writeFileSync(f, 'new');
    assert.throws(() => q.restore(id2), /exists/);
    q.delete(id2);
    assert.deepEqual(fs.readdirSync(q.dir), []);
    assert.throws(() => q.delete('../../etc'), /no quarantine entry/);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

const plutil = fs.existsSync('/usr/bin/plutil');
function lint(text) {
  const dir = tmp();
  try { const f = path.join(dir, 'x.plist'); fs.writeFileSync(f, text); execFileSync('/usr/bin/plutil', ['-lint', f]); }
  finally { fs.rmSync(dir, { recursive: true, force: true }); }
}

test('LaunchAgent plist for the weekly scan', () => {
  const p = sys.launchAgentPlist(['/Applications/Novrin Shield.app/Contents/MacOS/Novrin Shield']);
  assert.match(p, /<string>org\.novrin\.shield\.mac\.weekly-scan<\/string>/);
  assert.match(p, /<string>\/Applications\/Novrin Shield\.app\/Contents\/MacOS\/Novrin Shield<\/string>\s*<string>--scheduled-scan<\/string>/);
  assert.match(p, /<key>Weekday<\/key><integer>1<\/integer>/);
  assert.match(sys.launchAgentPlist('/a&b<c'), /\/a&amp;b&lt;c/);
  if (plutil) lint(p);
});

test('encrypted DNS profile: Quad9 over HTTPS or TLS, valid plist', () => {
  const doh = sys.dnsProfile();
  assert.match(doh, /<string>com\.apple\.dnsSettings\.managed<\/string>/);
  assert.match(doh, /https:\/\/dns\.quad9\.net\/dns-query/);
  assert.match(sys.dnsProfile({ protocol: 'TLS' }), /<key>ServerName<\/key><string>dns\.quad9\.net<\/string>/);
  assert.throws(() => sys.dnsProfile({ protocol: 'evil"' }));
  if (plutil) { lint(doh); lint(sys.dnsProfile({ protocol: 'TLS' })); }
});

test('firewall commands are fixed; anything else is refused', () => {
  const c = sys.firewallCommand('stealth', true);
  assert.equal(c.file, '/usr/bin/osascript');
  assert.deepEqual(c.args, ['-e', 'do shell script "/usr/libexec/ApplicationFirewall/socketfilterfw --setstealthmode on" with administrator privileges']);
  assert.match(sys.firewallCommand('firewall', false).args[1], /--setglobalstate off"/);
  for (const [s, on] of [['firewall; rm -rf ~', true], ['stealth', 'on'], ['__proto__', true], ['toString', false]]) {
    assert.throws(() => sys.firewallCommand(s, on), /invalid/);
  }
});

// G2: a real clamscan with a one-line signature database for the EICAR test file.
const clamscan = av.findTool('clamscan');
test('EICAR test file is detected by real clamscan and quarantined', { skip: !clamscan && 'clamscan not installed' }, async () => {
  const dir = tmp();
  try {
    const eicar = 'X5O!P%@AP[4\\PZX54(P^)7CC)7}$' + 'EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*';
    const db = path.join(dir, 'db'), files = path.join(dir, 'files');
    fs.mkdirSync(db); fs.mkdirSync(files);
    const md5 = crypto.createHash('md5').update(eicar).digest('hex');
    fs.writeFileSync(path.join(db, 'novrin-test.hdb'), `${md5}:${eicar.length}:Novrin.Test.EICAR\n`);
    fs.writeFileSync(path.join(files, 'eicar.com'), eicar);
    fs.writeFileSync(path.join(files, 'clean.txt'), 'hello');
    const q = new av.Quarantine(path.join(dir, 'quarantine'));
    const r = await av.scan({ kind: 'custom', targets: [files], clamscan, dbDir: db, quarantine: q });
    assert.equal(r.result, 'infected', r.log);
    assert.equal(r.scanned, 2);
    assert.deepEqual(r.moved.map(m => [path.basename(m.path), m.threat]), [['eicar.com', 'Novrin.Test.EICAR.UNOFFICIAL']]);
    assert.ok(!fs.existsSync(path.join(files, 'eicar.com')) && fs.existsSync(path.join(files, 'clean.txt')));
    assert.equal(q.list().length, 1);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

// --- Review fixes ------------------------------------------------------------------------------
test('run(): a failed command rejects; empty output after exit 0 is just empty', async () => {
  assert.equal(await checks.run('/usr/bin/true', []), '');
  await assert.rejects(checks.run('/usr/bin/false', []));
  await assert.rejects(checks.run('/nonexistent/tool', []));
});

test('a failed system_profiler is unknown, not "no profiles"; a clean empty exit is attention', async () => {
  const failing = { dns: () => checks.run('/usr/bin/false', []) };
  const clean = { dns: () => checks.run('/usr/bin/true', []) };
  const base = Object.fromEntries(checks.CHECKS.map(c => [c.id, async () => '']));
  const bad = await checks.checkup({ sources: { ...base, ...failing }, probe: async () => null });
  const ok = await checks.checkup({ sources: { ...base, ...clean }, probe: async () => null });
  assert.equal(bad.results.find(r => r.id === 'dns').status, UNKNOWN);
  assert.equal(ok.results.find(r => r.id === 'dns').status, ATTENTION);
});

test('quarantine add: the record is on disk before the file moves, and is removed if the move fails', t => {
  const dir = tmp();
  try {
    const q = new av.Quarantine(path.join(dir, 'q'));
    const f = path.join(dir, 'a.bin'); fs.writeFileSync(f, 'x');
    const real = fs.renameSync;
    let sawRecord = null;
    t.mock.method(fs, 'renameSync', (from, to) => {
      if (String(to).endsWith('.quarantined')) {
        sawRecord = fs.readdirSync(q.dir).filter(n => n.endsWith('.json'));
        throw Object.assign(new Error('disk gone'), { code: 'EIO' });
      }
      return real(from, to);
    });
    assert.throws(() => q.add(f, 'T'), /disk gone/);
    assert.equal(sawRecord.length, 1);                       // written first, mode 0600, atomically
    assert.deepEqual(fs.readdirSync(q.dir), []);             // the failed move left no record or temp file
    assert.ok(fs.existsSync(f));
  } finally { t.mock.restoreAll(); fs.rmSync(dir, { recursive: true, force: true }); }
});

test('quarantine record is written with mode 0600', () => {
  const dir = tmp();
  try {
    const q = new av.Quarantine(path.join(dir, 'q'));
    const f = path.join(dir, 'a.bin'); fs.writeFileSync(f, 'x');
    const id = q.add(f, 'T');
    assert.equal(fs.statSync(path.join(q.dir, `${id}.json`)).mode & 0o777, 0o600);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('quarantine list skips records that do not parse', () => {
  const dir = tmp();
  try {
    const q = new av.Quarantine(path.join(dir, 'q'));
    const f = path.join(dir, 'a.bin'); fs.writeFileSync(f, 'x');
    const id = q.add(f, 'T');
    fs.writeFileSync(path.join(q.dir, '20200101000000-deadbeef.json'), '{ not json');
    fs.writeFileSync(path.join(q.dir, '20200101000001-deadbeef.json'), '');
    assert.deepEqual(q.list().map(e => e.id), [id]);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('restore never overwrites a file that appears at the original path', t => {
  const dir = tmp();
  try {
    const q = new av.Quarantine(path.join(dir, 'q'));
    const f = path.join(dir, 'a.bin'); fs.writeFileSync(f, 'quarantined');
    const id = q.add(f, 'T');
    fs.writeFileSync(f, 'precious');  // created after the up-front check would have run
    const exists = fs.existsSync;
    t.mock.method(fs, 'existsSync', p => (p === f ? false : exists(p)));
    assert.throws(() => q.restore(id), /already exists/);
    assert.equal(fs.readFileSync(f, 'utf8'), 'precious');
    assert.equal(q.list().length, 1);                         // still quarantined
    assert.equal(fs.statSync(path.join(q.dir, `${id}.quarantined`)).mode & 0o777, 0);
    // across volumes (no hard link): copy with COPYFILE_EXCL, same outcome
    t.mock.method(fs, 'linkSync', () => { throw Object.assign(new Error('x'), { code: 'EXDEV' }); });
    assert.throws(() => q.restore(id), /already exists/);
    assert.equal(fs.readFileSync(f, 'utf8'), 'precious');
    fs.rmSync(f);
    assert.equal(q.restore(id), f);
    assert.equal(fs.readFileSync(f, 'utf8'), 'quarantined');
    assert.deepEqual(q.list(), []);
  } finally { t.mock.restoreAll(); fs.rmSync(dir, { recursive: true, force: true }); }
});

test('allow-list: a restored file is not re-quarantined until its content or path changes', async () => {
  const dir = tmp(), link = tmp();
  try {
    const real = fs.realpathSync(dir);
    const dl = path.join(link, 'Downloads');
    fs.symlinkSync(real, dl);                                 // Downloads is a symlink
    const f = path.join(real, 'a.bin'); fs.writeFileSync(f, 'v1');
    const q = new av.Quarantine(path.join(real, 'q'));
    const allow = new av.AllowList(path.join(real, 'allow.json'));
    const runner = async () => ({ code: 1, out: `${f}: Evil FOUND\nScanned files: 1\n` });
    const run = () => av.scan({ kind: 'watch', targets: [dl], clamscan: '/bin/false', dbDir: '/d', quarantine: q, allow, runner });
    let id = (await run()).moved[0].id;
    q.restore(id); allow.add(path.join(dl, 'a.bin'));         // added via the symlink, stored by real path
    const same = await run();
    assert.equal(same.result, 'clean'); assert.equal(same.allowed.length, 1); assert.equal(same.moved.length, 0);
    assert.ok(fs.existsSync(f));
    assert.equal(fs.statSync(path.join(real, 'allow.json')).mode & 0o777, 0o600);
    fs.writeFileSync(f, 'v2 changed');                        // same path, different content
    const changed = await run();
    assert.equal(changed.moved.length, 1);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); fs.rmSync(link, { recursive: true, force: true }); }
});
