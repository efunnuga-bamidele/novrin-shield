// Novrin Shield for Mac: the pages. One file for the popover under the menu-bar icon and the full
// window; every change goes through window.shield (preload.js), which main.js checks. The motion
// rules (timings, the check-up replay, the tile layout) are ui.js's, loaded before this file.
'use strict';
const VIEW = new URLSearchParams(location.search).get('view') === 'popover' ? 'popover' : 'main';
const ui = window.ui;
const REDUCED = matchMedia('(prefers-reduced-motion: reduce)');
let S = null, page = 'home';
let rp = null;          // the check-up replay on Home: { events, stops, k, timer }
let skipReplay = false; // Stop was pressed while the check-up was still running
let detail = -1;        // the tile whose details are open on Home, -1 for none

const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;
const when = t => (t ? new Date(t).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' }) : '');
const ms = name => (REDUCED.matches ? 0 : ui.TIMING[name].ms);
const attentionLine = () => (S.score.attention ? `${S.score.attention} need${S.score.attention === 1 ? 's' : ''} attention` : 'Nothing needs attention');

// --- DOM: pages are written as HTML and merged into what is on screen, so the elements stay and
// their transitions run. `style` is never touched here (motion is set from JS: the CSP has no
// 'unsafe-inline'); the children of a [data-live] element belong to the JS that animates them.
function morph(el, html) {
  const t = document.createElement('template');
  t.innerHTML = html;
  morphChildren(el, t.content);
}
function morphChildren(a, b) {
  const an = [...a.childNodes], bn = [...b.childNodes];
  bn.forEach((n, i) => {
    const o = an[i];
    if (!o) a.appendChild(n);
    else if (o.nodeType !== n.nodeType || o.nodeName !== n.nodeName) a.replaceChild(n, o);
    else if (n.nodeType === 1) morphElement(o, n);
    else if (o.nodeValue !== n.nodeValue) o.nodeValue = n.nodeValue;
  });
  for (let i = bn.length; i < an.length; i++) an[i].remove();
}
function morphElement(o, n) {
  for (const { name, value } of [...n.attributes]) if (name !== 'style' && o.getAttribute(name) !== value) o.setAttribute(name, value);
  for (const { name } of [...o.attributes]) if (name !== 'style' && !n.hasAttribute(name)) o.removeAttribute(name);
  if (!o.hasAttribute('data-live')) morphChildren(o, n);
}

// --- the shared pieces: hero faces and art, the score ring, the round action ---------------------
const faces = '<i class="hface off"></i><i class="hface connecting"></i><i class="hface connected"></i>';
const heroArt = inner => `<div class="hero-art" aria-hidden="true">${'<i class="still"></i>'.repeat(7)}<i class="breath"></i>
  <i class="ripple"></i><i class="ripple"></i><i class="ripple"></i>${inner}</div>`;
function scoreRing(v) {
  const r = ui.scoreRing(v);
  return `<div class="score-ring ${r.tone}" role="img" aria-label="${v == null ? 'Not known' : `${v} of 100`}" data-score="${v == null ? '' : v}">
    <svg viewBox="0 0 100 100" aria-hidden="true"><circle class="track" cx="50" cy="50" r="${r.r}"/><circle class="arc" cx="50" cy="50" r="${r.r}" pathLength="1"/></svg>
    <div class="num" aria-hidden="true"><b data-live>${v == null ? '–' : v}</b><small>of 100</small></div></div>`;
}
function roundAction(ph) {
  const label = ui.actionLabel(ph), r = ui.actionRing(0);
  return `<button class="round ${ui.actionFace(ph)}" data-local="round" aria-label="${label}">
    <span class="halo"></span>
    <svg class="progress" viewBox="0 0 104 104" aria-hidden="true"><circle class="track" cx="52" cy="52" r="${r.r}"/><circle class="bar-arc" cx="52" cy="52" r="${r.r}" pathLength="1"/></svg>
    <span class="face"><i class="idle"></i><i class="running"></i><i class="done"></i></span>
    <span class="label ${label.length > 6 ? 'long' : ''}">${label}</span></button>`;
}

const message = () => (S.message ? `<div class="message" role="status"><span>${esc(S.message)}</span><button data-act="dismiss" aria-label="Close">×</button></div>` : '');
const sw = (on, act, arg, label, disabled) => `<button class="switch ${on ? 'on' : ''}" role="switch" aria-checked="${on}" aria-label="${esc(label)}"
  data-act="${act}" data-arg='${esc(JSON.stringify(arg))}' ${disabled ? 'disabled' : ''}></button>`;
const settingRow = (title, why, control) => `<div class="row"><div class="grow"><div class="title">${title}</div><div class="why">${why}</div></div>${control}</div>`;

// --- the popover: the hero with the score, the scan tile, quarantine ----------------------------
function popoverHero() {
  const v = S.score.value, b = S.score.band || '';
  const ph = S.checking ? 'running' : S.results.length ? 'done' : 'idle';
  const line = S.checking ? 'Checking…' : attentionLine();
  return `<div class="hero" data-face="${ui.heroFace(ph, b)}">${faces}${heroArt(scoreRing(v))}<div class="hero-text">
    <div class="small">${S.checking ? 'Checking your security…' : 'Check-up done'}</div>
    <div class="grade ${b}">${ui.grade(v)}</div><div class="sub">${line}${S.score.unknown ? ` · ${S.score.unknown} couldn't be checked` : ''}</div>
    <div class="actions"><button data-act="checkup" ${S.checking ? 'disabled' : ''}>${S.checking ? 'Checking…' : 'Check'}</button>
    <button class="primary" data-act="openWindow">Open Novrin Shield</button></div></div></div>`;
}

// --- Home in the window: FullView.qml's check-up (hero, six tiles, the round action) -------------
/** The phase on Home and what the tiles show: running while the check-up runs and while its
 * results are replayed, done after, idle before the first. */
function homeState() {
  if (S.checking) return { ph: 'running', r: ui.replay([], 0) };
  if (rp) return { ph: 'running', r: ui.replay(rp.events, rp.stops[rp.k]) };
  if (S.results.length) { const ev = ui.checkEvents(S.results, S.score); return { ph: 'done', r: ui.replay(ev, ev.length) }; }
  return { ph: 'idle', r: ui.replay([], 0) };
}
const checkTitle = id => (S.results.find(x => x.id === id) || {}).title || '';
function tileHtml(t, i, ph, r) {
  const res = r.tiles[i].result, active = ph === 'running' && i === r.active, waiting = ph === 'running' && i > r.active;
  const kind = active ? 'active' : waiting ? 'waiting' : ph === 'idle' || !res ? 'idle' : res.tone;
  const line = ph === 'idle' ? 'Not checked yet' : waiting || !res ? 'Waiting' : res.line;
  const open = ph === 'done' ? `role="button" tabindex="0" data-tile="${i}" aria-haspopup="dialog"` : '';
  const items = t.checks.map(id => {
    const st = r.tiles[i].steps.find(x => x.id === id), label = st ? st.label : checkTitle(id);
    return label ? `<div class="item"><span class="dot ${st ? st.status : 'connecting pulse'}"></span>${esc(label)}</div>` : '';
  }).join('');
  return `<div class="tile cell ${kind} ${ph === 'done' ? 'interactive' : ''}" ${open} aria-label="${active ? `Checking ${t.name}` : `${t.name}: ${line}`}">
    <span class="accent"></span><span class="attn-glow"></span>
    <div class="tile-name">${t.name}</div><img class="emblem" src="assets/${t.emblem}.svg" alt="">
    <div class="tile-line">${line}</div>
    <div class="check-body"><div class="overline">Check ${i + 1} of ${ui.TILES.length}</div><div class="verb">Checking ${t.name}…</div>
      ${items}<img class="big-emblem" src="assets/${t.emblem}.svg" alt=""></div></div>`;
}
function detailSheet(ph, r) {
  const open = ph === 'done' && detail >= 0, t = ui.TILES[Math.max(0, detail)], res = r.tiles[Math.max(0, detail)].result || { tone: 'unknown', line: '' };
  const rows = open ? t.checks.map(id => S.results.find(x => x.id === id)).filter(Boolean).map(c => `<div class="row"><span class="dot ${c.status}"></span><div class="grow">
    <div class="title">${esc(c.title)}</div><div class="why">${c.status === 'unknown' ? "Couldn't be checked. " : ''}${esc(c.why)}</div></div>
    <button data-act="openSettings" data-arg='"${esc(c.id)}"'>Open Settings</button></div>`).join('') : '';
  return `<div class="sheet ${open ? 'open' : ''}" data-local="scrim" ${open ? '' : 'inert'} role="dialog" aria-modal="true" aria-label="${esc(t.name)}">
    <div class="panel ${open ? 'panel-in' : ''}"><h2>${esc(t.name)}</h2><div class="sheet-line tone-${res.tone}">${esc(res.line)}</div>
    <div class="tile">${rows}</div><div class="actions"><button data-local="close">Close</button></div></div></div>`;
}
function homePage() {
  const { ph, r } = homeState(), v = S.score.value, b = S.score.band || '';
  if (ph !== 'done') detail = -1;
  const hero = `<div class="hero" data-face="off" ${ph === 'idle' ? '' : 'hidden'}>${faces}
    ${heroArt('<img class="emblem" src="assets/emblem-shield.svg" alt="">')}<div class="hero-text">
    <div class="overline">Not checked yet</div><h1>Check-up</h1>
    <p class="sub">Looks at the firewall, disk encryption, DNS, updates, hardening, sharing and screen lock.</p>
    <div class="small">It takes a few seconds and changes nothing.</div></div></div>`;
  const summary = `<div class="tile summary" ${ph === 'done' ? '' : 'hidden'} aria-label="Check-up result">
    <div class="score">${scoreRing(v)}<div><div class="small">Check-up done</div><div class="grade ${b}">${ui.grade(v)}</div></div></div>
    <div class="summary-lines"><div class="line"><span class="dot ${S.score.attention ? 'attention' : 'ok'}"></span>${attentionLine()}</div>
    ${S.score.unknown ? `<div class="line"><span class="dot unknown"></span>${plural(S.score.unknown, "couldn't be checked", "couldn't be checked")}</div>` : ''}
    <div class="small">Click a tile for the details.</div></div></div>`;
  return { ph, r, html: `<div class="home" ${detail >= 0 ? 'inert' : ''} data-phase="${ph}">${hero}${summary}
    ${ui.TILES.map((t, i) => tileHtml(t, i, ph, r)).join('')}
    <div class="action-bar">${message()}${roundAction(ph)}</div></div>${detailSheet(ph, r)}` };
}

// --- the other pages ----------------------------------------------------------------------------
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

// --- motion after each render: what CSS cannot be told in markup --------------------------------
/** The score ring counts up (ScoreRing.qml:28-31): the arc by its CSS transition, the number by a
 * tween of the same length and curve. A hidden ring starts again from 0. */
function animateRing(el) {
  const num = el.querySelector('.num b'), arc = el.querySelector('.arc');
  if (el.closest('[hidden]')) { el._target = undefined; el._shown = 0; arc.style.strokeDashoffset = '1'; num.textContent = '0'; return; }
  const target = el.dataset.score === '' ? null : Number(el.dataset.score);
  if (el._target === target) return;
  el._target = target;
  cancelAnimationFrame(el._raf);
  if (target == null) { el._shown = 0; num.textContent = '–'; arc.style.strokeDashoffset = '1'; return; }
  getComputedStyle(arc).strokeDashoffset;  // start the transition from what is shown now
  arc.style.strokeDashoffset = String(ui.scoreRing(target).dashoffset);
  const from = el._shown || 0, dur = ms('scoreCount'), t0 = performance.now();
  const frame = now => {
    el._shown = ui.tween(from, target, now - t0, dur, ui.TIMING.scoreCount.ease);
    num.textContent = String(Math.round(el._shown));
    if (now - t0 < dur) el._raf = requestAnimationFrame(frame);
  };
  frame(t0);
}
function afterRender(home) {
  document.querySelectorAll('.hero-art').forEach(a => {
    a.querySelectorAll('.still').forEach((s, k) => { s.style.setProperty('--k', String(0.75 + 0.28 * k)); s.style.opacity = String(1 - k * 0.1); });
    a.querySelectorAll('.ripple').forEach((s, i) => s.style.setProperty('--i', String(i)));
  });
  document.querySelectorAll('.score-ring').forEach(animateRing);
  const round = document.querySelector('.round');
  if (round && home) round.querySelector('.bar-arc').style.strokeDashoffset = String(ui.actionRing(ui.progress(home.r, home.ph === 'running')).dashoffset);
  if (round) {  // the label pops when its text changes (RoundAction.qml:169-177)
    const label = round.querySelector('.label');
    if (label._text !== undefined && label._text !== label.textContent) { label.classList.remove('pop'); void label.offsetWidth; label.classList.add('pop'); }
    label._text = label.textContent;
  }
  if (home) placeTiles(home);
}
/** FullView.qml:866-869: each tile at ui.tileRect, moving 750 ms OutBack; at once when first shown. */
function placeTiles(home, instant) {
  const box = document.querySelector('.home');
  if (!box) return;
  const w = box.clientWidth, h = box.clientHeight;
  box.querySelectorAll('.cell').forEach((el, i) => {
    const q = ui.tileRect(i, home.ph, home.r.active, w, h), now = instant || !el._placed;
    if (now) el.style.transition = 'none';
    el.style.setProperty('--x', `${q.x}px`); el.style.setProperty('--y', `${q.y}px`);
    el.style.setProperty('--w', `${q.w}px`); el.style.setProperty('--h', `${q.h}px`);
    if (now) { void el.offsetWidth; el.style.transition = ''; }
    el._placed = true;
  });
}

let lastHome = null;
function render() {
  if (!S) return;
  const app = document.getElementById('app');
  lastHome = null;
  if (VIEW === 'popover') {
    document.body.classList.add('popover');
    morph(app, `<div class="page">${message()}${popoverHero()}${scanTile()}
      <div class="tile small">${S.quarantine.length ? `Quarantine · ${S.quarantine.length}` : 'Nothing in quarantine.'}</div>
      <div class="actions"><button data-act="quit">Quit</button></div></div>`);
  } else {
    const tabs = [['home', 'Home'], ['scans', 'File scans'], ['quarantine', S.quarantine.length ? `Quarantine · ${S.quarantine.length}` : 'Quarantine'], ['settings', 'Settings']];
    let body;
    if (page === 'home') { lastHome = homePage(); body = lastHome.html; }
    else body = message() + (page === 'scans' ? `<h1>File scans</h1><p class="sub">ClamAV scans at the lowest priority, so you can keep working.</p>${scanTile()}${resultsTile()}${S.log ? `<h2>Details</h2><pre>${esc(S.log.slice(-4000))}</pre>` : ''}`
      : page === 'quarantine' ? `<h1>Quarantine</h1><p class="sub">Harmful files are kept here where they cannot run.</p>${quarantineTile()}`
      : settingsPage());
    morph(app, `<nav class="nav">${tabs.map(([id, t]) => `<button data-page="${id}" class="${page === id ? 'on' : ''}" ${page === id ? 'aria-current="page"' : ''}>${t}</button>`).join('')}</nav>
      <main class="page ${page === 'home' ? 'home-page' : ''}" data-page="${page}">${body}</main>`);
  }
  afterRender(lastHome);
}

// --- the check-up replay: the results shown tile by tile, TIMING.step each (FullView.qml:130) ----
function endReplay() {
  if (rp) clearTimeout(rp.timer);
  rp = null;
}
function startReplay() {
  endReplay();
  const events = ui.checkEvents(S.results, S.score);
  if (skipReplay || !events.length || ms('step') === 0) { skipReplay = false; return; }
  rp = { events, stops: ui.stops(events), k: 0, timer: 0 };
  const next = () => {
    rp.k++;
    if (rp.k >= rp.stops.length - 1) endReplay();  // the last stop is done: Home shows the results
    else rp.timer = setTimeout(next, ms('step'));
    render();
  };
  rp.timer = setTimeout(next, ms('step'));
}
function setState(s) {
  const was = S ? S.checking : false;
  S = s;
  if (VIEW === 'main') {
    if (s.checking) endReplay();
    else if (was) startReplay();
  }
  render();
}

function openDetail(i) {
  detail = i;
  render();
  const c = document.querySelector('.sheet [data-local="close"]');
  if (c) c.focus();
}
function closeDetail() {
  const i = detail;
  detail = -1;
  render();
  const t = document.querySelector(`[data-tile="${i}"]`);
  if (t) t.focus();
}

document.addEventListener('click', e => {
  const tile = e.target.closest('[data-tile]');
  if (tile) { openDetail(Number(tile.dataset.tile)); return; }
  const b = e.target.closest('button');
  if (!b) { if (e.target.dataset && e.target.dataset.local === 'scrim') closeDetail(); return; }
  if (b.disabled) return;
  if (b.dataset.page) { page = b.dataset.page; detail = -1; render(); return; }
  if (b.dataset.local === 'close') { closeDetail(); return; }
  if (b.dataset.local === 'round') {  // Stop ends the replay and shows the results at once
    if (rp) { endReplay(); render(); } else if (S.checking) skipReplay = true; else { skipReplay = false; window.shield.act('checkup'); }
    return;
  }
  const act = b.dataset.act;
  if (!act) return;
  let arg = b.dataset.arg ? JSON.parse(b.dataset.arg) : undefined;
  if (act === 'installDns') arg = document.getElementById('dnsProtocol').value;
  window.shield.act(act, arg);
});
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && detail >= 0) { closeDetail(); return; }
  const tile = e.target.closest && e.target.closest('[data-tile]');
  if (tile && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); openDetail(Number(tile.dataset.tile)); }
});
document.addEventListener('visibilitychange', () => document.body.classList.toggle('paused', document.hidden));
addEventListener('resize', () => { if (lastHome) placeTiles(lastHome, true); });
window.shield.onState(setState);
window.shield.state().then(s => { if (!S) { S = s; render(); } });
setInterval(() => { if (S && S.scanning) render(); }, 1000);
