// Novrin Shield for Mac: the security score. Each check reads a fact macOS shows without an
// administrator's password; a fact macOS hides is "unknown" and keeps its points (the Android
// check-up's rule). Score = 100 minus the weights of the checks that need attention.
'use strict';
const { execFile } = require('node:child_process');
const net = require('node:net');

const OK = 'ok', ATTENTION = 'attention', UNKNOWN = 'unknown';

// Weights add up to 100, like the desktop's `novrin-shield-net score`.
const CHECKS = [
  { id: 'filevault', weight: 20, title: 'FileVault disk encryption',
    why: 'Encrypts everything on the disk, so a lost or stolen Mac keeps your files private.',
    settings: 'x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?FileVault' },
  { id: 'firewall', weight: 15, title: 'Firewall',
    why: 'Blocks incoming connections to apps you have not allowed.',
    settings: 'x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall' },
  { id: 'stealth', weight: 5, title: 'Stealth mode',
    why: 'Your Mac does not answer pings or probes from the network.',
    settings: 'x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall' },
  { id: 'sip', weight: 15, title: 'System Integrity Protection',
    why: 'Stops anything, even with an administrator password, from changing macOS itself.',
    settings: 'x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension' },
  { id: 'gatekeeper', weight: 10, title: 'Gatekeeper',
    why: 'Checks apps you open come from the App Store or an identified developer.',
    settings: 'x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension' },
  { id: 'updates', weight: 10, title: 'Automatic security updates',
    why: 'Security responses and system data files install on their own, closing known holes.',
    settings: 'x-apple.systempreferences:com.apple.Software-Update-Settings.extension' },
  { id: 'dns', weight: 10, title: 'Encrypted DNS',
    why: 'The names of the sites you visit go to Quad9 encrypted, not in the clear.',
    settings: 'x-apple.systempreferences:com.apple.Profiles-Settings.extension' },
  { id: 'remote', weight: 5, title: 'Remote Login and Screen Sharing off',
    why: 'Nobody on the network can log in to or watch this Mac.',
    settings: 'x-apple.systempreferences:com.apple.Sharing-Settings.extension' },
  { id: 'screenlock', weight: 10, title: 'Password after sleep',
    why: 'The screen asks for your password within 5 minutes of locking or sleeping.',
    settings: 'x-apple.systempreferences:com.apple.Lock-Screen-Settings.extension' },
];

const GOOD_FROM = 80, FAIR_FROM = 50;
function band(score) {
  if (score == null) return null;
  return score >= GOOD_FROM ? 'good' : score >= FAIR_FROM ? 'fair' : 'attention';
}

// --- Parsers (one per command; anything unexpected is unknown) ---------------------------------
const yesNo = (text, on, off) => (on.test(text) ? OK : off.test(text) ? ATTENTION : UNKNOWN);
const parse = {
  filevault: t => yesNo(t, /FileVault is On/, /FileVault is Off/),
  firewall: t => yesNo(t, /\(State = [12]\)|Firewall is enabled/, /\(State = 0\)|Firewall is disabled/),
  stealth: t => yesNo(t, /stealth mode is on/i, /stealth mode is off/i),
  sip: t => yesNo(t, /status: enabled\./, /status: disabled\.|Custom Configuration/),
  gatekeeper: t => yesNo(t, /assessments enabled/, /assessments disabled/),
  // `defaults read /Library/Preferences/com.apple.SoftwareUpdate`: security responses
  // (CriticalUpdateInstall) and system data files (ConfigDataInstall). A missing key is macOS's
  // default, which is on.
  updates(t) {
    if (!/[{=]/.test(t)) return UNKNOWN;
    const key = k => { const m = t.match(new RegExp(`\\b${k} = (\\d);`)); return m ? m[1] === '1' : true; };
    return key('CriticalUpdateInstall') && key('ConfigDataInstall') ? OK : ATTENTION;
  },
  // `system_profiler SPConfigurationProfileDataType`: any profile with a DNS Settings payload.
  dns(t) {
    if (!/Profiles|Configuration Profiles|^\s*$/m.test(t)) return UNKNOWN;
    return /com\.apple\.dnsSettings\.managed/.test(t) ? OK : ATTENTION;
  },
  // `sysadminctl -screenLock status` (printed on stderr): "immediate", "N seconds" or "off".
  screenlock(t) {
    if (/screenLock is off/.test(t)) return ATTENTION;
    if (/screenLock delay is immediate/.test(t)) return OK;
    const m = t.match(/screenLock delay is (\d+) seconds/);
    return m ? (Number(m[1]) <= 300 ? OK : ATTENTION) : UNKNOWN;
  },
};

function score(results) {
  const known = results.filter(r => r.status !== UNKNOWN);
  if (known.length === 0) return { value: null, band: null, attention: 0, unknown: results.length };
  const lost = results.filter(r => r.status === ATTENTION).reduce((n, r) => n + r.weight, 0);
  const value = 100 - lost;
  return {
    value, band: band(value),
    attention: results.filter(r => r.status === ATTENTION).length,
    unknown: results.length - known.length,
  };
}

// --- Running the checks --------------------------------------------------------------------
function run(file, args) {  // stdout and stderr together after a clean exit 0; rejects on any failure
  return new Promise((resolve, reject) => {
    execFile(file, args, { timeout: 10000 }, (err, stdout, stderr) =>
      (err ? reject(err) : resolve(`${stdout || ''}${stderr || ''}`)));
  });
}
function listening(port) {  // something accepts connections on this Mac's port: true, false or null
  return new Promise(resolve => {
    const s = net.connect({ host: '127.0.0.1', port });
    const done = v => { s.destroy(); resolve(v); };
    s.setTimeout(1500, () => done(null));
    s.on('connect', () => done(true));
    s.on('error', e => done(e.code === 'ECONNREFUSED' ? false : null));
  });
}
const FW = '/usr/libexec/ApplicationFirewall/socketfilterfw';
const SOURCES = {
  filevault: () => run('/usr/bin/fdesetup', ['status']),
  firewall: () => run(FW, ['--getglobalstate']),
  stealth: () => run(FW, ['--getstealthmode']),
  sip: () => run('/usr/bin/csrutil', ['status']),
  gatekeeper: () => run('/usr/sbin/spctl', ['--status']),
  updates: () => run('/usr/bin/defaults', ['read', '/Library/Preferences/com.apple.SoftwareUpdate']),
  dns: () => run('/usr/sbin/system_profiler', ['SPConfigurationProfileDataType']),
  screenlock: () => run('/usr/sbin/sysadminctl', ['-screenLock', 'status']),
};
// Remote Login (22) and Screen Sharing (5900): attention when either accepts connections.
async function remoteStatus(probe = listening) {
  const [ssh, vnc] = await Promise.all([probe(22), probe(5900)]);
  if (ssh === true || vnc === true) return ATTENTION;
  return ssh === false && vnc === false ? OK : UNKNOWN;
}

async function checkup({ sources = SOURCES, probe = listening } = {}) {
  const results = await Promise.all(CHECKS.map(async c => {
    let status = UNKNOWN;
    try {
      status = c.id === 'remote' ? await remoteStatus(probe) : parse[c.id](await sources[c.id]());
    } catch { status = UNKNOWN; }
    return { ...c, status };
  }));
  return { results, score: score(results) };
}

module.exports = { CHECKS, GOOD_FROM, FAIR_FROM, OK, ATTENTION, UNKNOWN, band, parse, score, checkup, remoteStatus, run };
