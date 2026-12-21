// Novrin Shield for Mac: the pages. One file for the popover under the menu-bar icon and the full
// window; every change goes through window.shield (preload.js), which main.js checks.
'use strict';
const VIEW = new URLSearchParams(location.search).get('view') === 'popover' ? 'popover' : 'main';
let S = null, page = 'home';

const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;
const grade = v => (v == null ? 'Not known' : v >= 80 ? 'Good' : v >= 50 ? 'Fair' : 'Needs work');
const when = t => (t ? new Date(t).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' }) : '');

function ring(v) {  // teal gradient from 80, amber below; never red
  const r = 54, c = 2 * Math.PI * r, p = v == null ? 0 : Math.max(0, Math.min(100, v)) / 100;
  const stroke = v != null && v >= 80 ? 'url(#g)' : 'var(--attn)';
  return `<div class="ring" role="img" aria-label="${v == null ? 'Not known' : `${v} of 100`}">
    <svg width="120" height="120"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#7aa2ff"/><stop offset="1" stop-color="#2dd4bf"/></linearGradient></defs>
      <circle cx="60" cy="60" r="${r}" fill="none" stroke="var(--ring-track)" stroke-width="6"/>
      ${p > 0 ? `<circle cx="60" cy="60" r="${r}" fill="none" stroke="${stroke}" stroke-width="6" stroke-linecap="round"
        stroke-dasharray="${c * p} ${c}"/>` : ''}</svg>
    <div class="num">${v == null ? '–' : v}<small>of 100</small></div></div>`;
}
function hero() {
  const v = S.score.value, b = S.score.band || '';
  const line = S.checking ? 'Checking…' : S.score.attention ? `${S.score.attention} need${S.score.attention === 1 ? 's' : ''} attention` : 'Nothing needs attention';
  return `<div class="hero ${b === 'good' ? 'good' : ''}">${ring(v)}<div>
    <div class="small">${S.checking ? 'Checking your security…' : 'Check-up done'}</div>
    <div class="grade ${b}">${grade(v)}</div><div class="sub">${line}${S.score.unknown ? ` · ${S.score.unknown} couldn't be checked` : ''}</div>
    <div class="actions"><button data-act="checkup" ${S.checking ? 'disabled' : ''}>${S.checking ? 'Checking…' : 'Check'}</button>
    ${VIEW === 'popover' ? '<button class="primary" data-act="openWindow">Open Novrin Shield</button>' : ''}</div></div></div>`;
}
const message = () => (S.message ? `<div class="message" role="status"><span>${esc(S.message)}</span><button data-act="dismiss" aria-label="Close">×</button></div>` : '');
const sw = (on, act, arg, label, disabled) => `<button class="switch ${on ? 'on' : ''}" role="switch" aria-checked="${on}" aria-label="${esc(label)}"
  data-act="${act}" data-arg='${esc(JSON.stringify(arg))}' ${disabled ? 'disabled' : ''}></button>`;
const settingRow = (title, why, control) => `<div class="row"><div class="grow"><div class="title">${title}</div><div class="why">${why}</div></div>${control}</div>`;

function lastScanText() {
  const l = S.lastScan;
  if (!l) return 'No scan yet.';
  const r = { clean: 'nothing harmful found', infected: plural(l.infected, 'harmful file found', 'harmful files found'),
    incomplete: 'some files could not be read', error: 'the scan could not finish' }[l.result] || l.result;
  return `Last scan ${when(l.time)}: ${r}`;
}
function scanTile() {
  const c = S.clamav;
  if (!c.installed) {
    return `<div class="tile"><div class="title">The file scanner is not installed.</div>
      <p class="sub">Novrin Shield scans with ClamAV, which comes from Homebrew.</p><div class="actions">
      ${c.brew ? `<button class="primary" data-act="installClamav" ${S.busy ? 'disabled' : ''}>${S.busy === 'install' ? 'Installing ClamAV…' : 'Install ClamAV'}</button>`
        : '<span class="sub">Install Homebrew first, then come back here.</span><button data-act="openHomebrew">Open brew.sh</button>'}</div></div>`;
  }
  const defs = c.signatures ? `Scan definitions from ${when(c.sigDate)}` : 'Scan definitions have not been downloaded yet.';
  const running = S.scanning ? `<div class="bar"><i></i></div><div class="small">Scanning… you can keep working. ${Math.round((Date.now() - S.scanStarted) / 1000)} s</div>` : '';
  return `<div class="tile"><div class="title">Scan files</div><div class="why">${S.scanning ? '' : esc(lastScanText())}</div>${running}
    <div class="actions">${S.scanning ? '<button data-act="stopScan">Stop</button>' : `
      <button class="primary" data-act="scan" data-arg='"quick"'>Quick scan</button>
      ${VIEW === 'main' ? `<button data-act="scan" data-arg='"full"'>Full scan</button>` : ''}`}
      ${VIEW === 'main' ? `<button data-act="updateSignatures" ${S.busy ? 'disabled' : ''}>${S.busy === 'signatures' ? 'Updating…' : 'Update definitions'}</button>` : ''}</div>
    <div class="small">${defs}</div></div>`;
}
function resultsTile() {
  const l = S.lastScan;
  if (!l || !(l.moved.length || l.notMoved.length)) return '';
  return `<h2>Last scan found</h2><div class="tile">${l.moved.concat(l.notMoved).map(t => `<div class="row"><span class="dot attention"></span>
    <div class="grow"><div class="title">${esc(t.threat)}</div><div class="why">${esc(t.path)}${t.id ? '' : ' · not moved'}</div></div></div>`).join('')}</div>`;
}
function checksTile() {
  if (!S.results.length) return '<div class="tile sub">Checking…</div>';
  return `<div class="tile">${S.results.map(r => `<div class="row"><span class="dot ${r.status}"></span><div class="grow">
    <div class="title">${esc(r.title)}</div><div class="why">${r.status === 'unknown' ? "Couldn't be checked. " : ''}${esc(r.why)}</div></div>
    <button data-act="openSettings" data-arg='"${r.id}"'>Open Settings</button></div>`).join('')}</div>`;
}
function quarantineTile() {
  const q = S.quarantine;
  if (!q.length) return '<div class="tile"><div class="title">Nothing in quarantine.</div><div class="why">Files a scan finds harmful are moved here.</div></div>';
  return `<div class="tile">${q.map(m => `<div class="row"><span class="dot attention"></span><div class="grow">
    <div class="title">${esc(m.threat)}</div><div class="why">${esc(m.path)} · ${when(m.date)}</div></div>
    <button data-act="restore" data-arg='${esc(JSON.stringify(m.id))}'>Put back</button>
    <button data-act="delete" data-arg='${esc(JSON.stringify(m.id))}'>Delete</button></div>`).join('')}</div>`;
}
function settingsPage() {
  const st = S.settings, r = id => (S.results.find(x => x.id === id) || {}).status;
  const fw = r('firewall'), stealth = r('stealth');
  return `<h1>Settings</h1><h2>File scans</h2><div class="tile">
    ${settingRow('Weekly scan', 'A quick scan every Monday at noon, even when this window is closed.', sw(st.weekly, 'setWeekly', !st.weekly, 'Weekly scan'))}
    ${settingRow('Check new downloads', 'Each file is checked as it arrives in Downloads.', sw(st.watch, 'setWatch', !st.watch, 'Check new downloads', !S.clamav.installed))}</div>
    <h2>Firewall</h2><div class="tile">
    ${settingRow('Firewall', 'Blocks incoming connections to apps you have not allowed. macOS asks for an administrator password.', sw(fw === 'ok', 'setFirewall', { setting: 'firewall', on: fw !== 'ok' }, 'Firewall', !!S.busy))}
    ${settingRow('Stealth mode', 'Your Mac does not answer pings or probes from the network.', sw(stealth === 'ok', 'setFirewall', { setting: 'stealth', on: stealth !== 'ok' }, 'Stealth mode', !!S.busy))}</div>
    <h2>Encrypted DNS</h2><div class="tile">
    ${settingRow(r('dns') === 'ok' ? 'Encrypted DNS is on' : 'Encrypted DNS', 'Keeps the websites you look up private from the network you are on. Uses Quad9; macOS installs it as a profile you approve in System Settings.',
      `<select id="dnsProtocol" aria-label="DNS protocol"><option value="HTTPS" ${st.dnsProtocol === 'HTTPS' ? 'selected' : ''}>HTTPS</option>
       <option value="TLS" ${st.dnsProtocol === 'TLS' ? 'selected' : ''}>TLS</option></select><button data-act="installDns">Install profile</button>`)}
    ${settingRow('Remove or check the profile', 'To turn encrypted DNS off, remove “Novrin Shield: encrypted DNS” here.', `<button data-act="openSettings" data-arg='"dns"'>Open Settings</button>`)}</div>
    <h2>This app</h2><div class="tile">${settingRow('Open at login', 'Novrin Shield starts in the menu bar when you log in.', sw(st.openAtLogin, 'setOpenAtLogin', !st.openAtLogin, 'Open at login'))}</div>`;
}

function render() {
  if (!S) return;
  const app = document.getElementById('app');
  const focusId = document.activeElement && document.activeElement.dataset ? document.activeElement.dataset.act : null;
  if (VIEW === 'popover') {
    document.body.classList.add('popover');
    app.innerHTML = `<div class="page">${message()}${hero()}<div style="height:12px"></div>${scanTile()}
      <div class="tile small">${S.quarantine.length ? `Quarantine · ${S.quarantine.length}` : 'Nothing in quarantine.'}</div>
      <div class="actions"><button data-act="quit">Quit</button></div></div>`;
  } else {
    const tabs = [['home', 'Home'], ['scans', 'File scans'], ['quarantine', S.quarantine.length ? `Quarantine · ${S.quarantine.length}` : 'Quarantine'], ['settings', 'Settings']];
    const body = page === 'home' ? `<h1>Check-up</h1><p class="sub">It takes a few seconds and changes nothing.</p>${hero()}<h2>What was checked</h2>${checksTile()}`
      : page === 'scans' ? `<h1>File scans</h1><p class="sub">ClamAV scans at the lowest priority, so you can keep working.</p>${scanTile()}${resultsTile()}${S.log ? `<h2>Details</h2><pre>${esc(S.log.slice(-4000))}</pre>` : ''}`
      : page === 'quarantine' ? `<h1>Quarantine</h1><p class="sub">Harmful files are kept here where they cannot run.</p>${quarantineTile()}`
      : settingsPage();
    app.innerHTML = `<nav class="nav">${tabs.map(([id, t]) => `<button data-page="${id}" class="${page === id ? 'on' : ''}">${t}</button>`).join('')}</nav>
      <main class="page">${message()}${body}</main>`;
  }
  if (focusId) { const el = app.querySelector(`[data-act="${focusId}"]`); if (el) el.focus(); }
}

document.addEventListener('click', e => {
  const b = e.target.closest('button');
  if (!b || b.disabled) return;
  if (b.dataset.page) { page = b.dataset.page; render(); return; }
  const act = b.dataset.act;
  if (!act) return;
  let arg = b.dataset.arg ? JSON.parse(b.dataset.arg) : undefined;
  if (act === 'installDns') arg = document.getElementById('dnsProtocol').value;
  window.shield.act(act, arg);
});
window.shield.onState(s => { S = s; render(); });
window.shield.state().then(s => { S = s; render(); });
setInterval(() => { if (S && S.scanning) render(); }, 1000);
