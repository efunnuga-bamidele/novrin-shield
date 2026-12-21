'use strict';
// Novrin Shield for Mac: the window's motion and check-up rules (no DOM), ported from the Linux
// plasmoid (contents/ui/FullView.qml and kit/*.qml) so node --test can pin them.
// Loaded by index.html as a plain script (window.ui) and by the tests via require.
(function (root) {
  // --- easing: Qt's curves, sampled into CSS linear() so the CSS moves like the QML ---------------
  const EASINGS = {
    linear: (t) => t,
    outCubic: (t) => { const u = t - 1; return u * u * u + 1; },          // Tokens.easeDecelerate
    inOutSine: (t) => -0.5 * (Math.cos(Math.PI * t) - 1),
    // Easing.OutBack (Tokens.easeSpring): Qt's default overshoot 1.70158; 1.2 where springOvershoot is set.
    outBack: (t) => { const u = t - 1, s = 1.70158; return u * u * ((s + 1) * u + s) + 1; },
    outBack12: (t) => { const u = t - 1, s = 1.2; return u * u * ((s + 1) * u + s) + 1; },
  };
  /** A CSS linear() easing of n + 1 samples of a named Qt curve. */
  function cssEasing(name, n = 24) {
    const f = EASINGS[name], pts = [];
    for (let i = 0; i <= n; i++) pts.push(+f(i / n).toFixed(4));
    return `linear(${pts.join(', ')})`;
  }
  /** The CSS custom property a curve is published under: outBack12 -> --ease-out-back-12. */
  const cssVar = (name) => `--ease-${name.replace(/[A-Z0-9]+/g, (m) => `-${m.toLowerCase()}`)}`;

  // --- timing: every animation, its duration (ms), curve and the QML it comes from -----------------
  // `ms` is one leg of a loop that goes there and back (QML's SequentialAnimation of two halves).
  const TIMING = {
    drift: { ms: 24000, ease: 'inOutSine', loop: true, from: 'kit/NovrinBackdrop.qml:93-104 (blobs x ±40, y ∓20)' },
    scoreCount: { ms: 1300, ease: 'outCubic', from: 'kit/ScoreRing.qml:28-31 (number and arc)' },
    heroFace: { ms: 900, ease: 'linear', from: 'kit/HeroCard.qml:37 (off, connecting, connected)' },
    ripple: { ms: 2100, ease: 'outCubic', loop: true, from: 'kit/HeroCard.qml:60-87 (scale .95 to 1.9, opacity .9 to 0)' },
    rippleStagger: { ms: 700, ease: 'linear', from: 'kit/HeroCard.qml:79,84 (index * 700)' },
    heroGlow: { ms: 1800, ease: 'inOutSine', loop: true, from: 'kit/HeroCard.qml:198-209 (scale 1 to 1.06, opacity .85 to 1)' },
    emblemFloat: { ms: 3000, ease: 'inOutSine', loop: true, from: 'kit/HeroCard.qml:210-215 (-4 to 4 px)' },
    actionRing: { ms: 450, ease: 'outCubic', from: 'kit/RoundAction.qml:28' },
    actionPress: { ms: 250, ease: 'outBack', from: 'kit/RoundAction.qml:109-112 (pressed .95, hover 1.04)' },
    actionFace: { ms: 500, ease: 'linear', from: 'kit/RoundAction.qml:123 (idle, running, done)' },
    labelPop: { ms: 450, ease: 'outBack12', from: 'kit/RoundAction.qml:169-177 (opacity 0 to 1, scale .7 to 1)' },
    halo: { ms: 1800, ease: 'inOutSine', loop: true, from: 'kit/RoundAction.qml:185-196 (scale 1 to 1.06, opacity .85 to 1)' },
    tileAccent: { ms: 300, ease: 'linear', from: 'kit/GlassTile.qml:59,67 (accent fill, attention glow)' },
    switchFill: { ms: 200, ease: 'linear', from: 'kit/NovrinSwitch.qml:32' },
    switchKnob: { ms: 250, ease: 'outBack12', from: 'kit/NovrinSwitch.qml:61-67' },
    dotPulse: { ms: 500, ease: 'inOutSine', loop: true, from: 'kit/StatusDot.qml:62-68 (opacity 1 to .35)' },
    tileMove: { ms: 750, ease: 'outBack', from: 'FullView.qml:866-869 (x, y, width, height)' },
    panelFade: { ms: 300, ease: 'outCubic', from: 'FullView.qml:997 (detail sheet)' },
    sheetFade: { ms: 300, ease: 'outCubic', from: 'FullView.qml:1135 (settings sheet)' },
    step: { ms: 600, ease: 'linear', from: 'FullView.qml:130 (dwell per check; 0 under reduced motion)' },
    deadline: { ms: 15000, ease: 'linear', from: 'FullView.qml:135 (a check that does not answer)' },
  };
  const ease = (name) => EASINGS[TIMING[name].ease];

  // --- the check-up: Mac's nine checks as Linux's six tiles (FullView.qml:38-51) -------------------
  const TILES = [
    { id: 'firewall', name: 'Firewall', emblem: 'emblem-firewall', checks: ['firewall', 'stealth'] },
    { id: 'disk', name: 'Disk encryption', emblem: 'emblem-disk-encryption', checks: ['filevault'] },
    { id: 'dns', name: 'DNS', emblem: 'emblem-dns', checks: ['dns'] },
    { id: 'updates', name: 'Updates', emblem: 'emblem-updates', checks: ['updates'] },
    { id: 'hardening', name: 'Hardening', emblem: 'emblem-hardening', checks: ['sip', 'gatekeeper'] },
    { id: 'sharing', name: 'Sharing and lock', emblem: 'emblem-ports', checks: ['remote', 'screenlock'] },
  ];
  const TONES = ['ok', 'attention', 'unknown'];
  const tone = (s) => (TONES.includes(s) ? s : 'unknown');

  /** A tile's result from its checks' statuses: attention first, then couldn't-be-checked, else ok. */
  function tileResult(statuses) {
    const a = statuses.filter((s) => s === 'attention').length, u = statuses.filter((s) => s !== 'attention' && s !== 'ok').length;
    if (a) return { tone: 'attention', line: a === 1 ? '1 needs attention' : `${a} need attention` };
    if (u || !statuses.length) return { tone: 'unknown', line: "Couldn't be checked" };
    return { tone: 'ok', line: statuses.length === 1 ? 'On' : 'All on' };
  }

  /** state.results (+ state.score) -> Linux-style check events: per tile a step per check, then the
   * tile's result; then done. [] when there are no results yet. */
  function checkEvents(results, score) {
    if (!Array.isArray(results) || !results.length) return [];
    const out = [];
    for (const t of TILES) {
      const statuses = [];
      for (const id of t.checks) {
        const r = results.find((x) => x && x.id === id);
        if (!r) continue;
        statuses.push(tone(r.status));
        out.push({ event: 'step', tile: t.id, id, label: String(r.title || id), status: tone(r.status) });
      }
      out.push({ event: 'tile', tile: t.id, ...tileResult(statuses) });
    }
    const s = score || {};
    out.push({ event: 'done', value: s.value == null ? null : s.value, band: s.band || null });
    return out;
  }

  /** What the window shows after the first `shown` events: per tile its steps and result, the active
   * tile (the first without a result), and done. */
  function replay(events, shown) {
    const tiles = TILES.map(() => ({ steps: [], result: null }));
    let done = null;
    events.slice(0, shown).forEach((e) => {
      const i = TILES.findIndex((t) => t.id === e.tile);
      if (e.event === 'step' && i >= 0) tiles[i].steps.push({ id: e.id, label: e.label, status: e.status });
      else if (e.event === 'tile' && i >= 0) tiles[i].result = { tone: tone(e.tone), line: String(e.line || '') };
      else if (e.event === 'done') done = { value: e.value, band: e.band };
    });
    let active = 0;
    while (active < TILES.length - 1 && tiles[active].result !== null) active++;
    return { tiles, active, done };
  }
  /** Where the replay pauses for TIMING.step each: the first tile's steps shown, then each tile's
   * result with the next tile's steps, the last with done. One stop per tile and one to start. */
  function stops(events) {
    const tiles = [];
    events.forEach((e, n) => { if (e.event === 'tile') tiles.push(n); });
    return tiles.length ? [...tiles, events.length] : [events.length];
  }
  /** The round action's progress (FullView.qml:974): running (step + .5) / tiles, done 1, idle 0. */
  function progress(r, running = true) {
    if (r.done) return 1;
    return running ? (r.active + 0.5) / TILES.length : 0;
  }
  const phase = (checking, replayed) => (checking || (replayed && !replayed.done) ? 'running' : replayed && replayed.done ? 'done' : 'idle');
  /** The round action's label (FullView.qml:975). */
  const actionLabel = (ph) => (ph === 'running' ? 'Stop' : ph === 'done' ? 'Check again' : 'Check');

  // --- layout: FullView.qml:247-267 tileRect, as cells and pixels -----------------------------------
  const LAYOUT = { gutter: 24, gap: 16, heroHeight: 268, doneTop: 136, actionBar: 128 };
  /** Running: a 3x3 grid; the active tile spans 2x2, moving clockwise from the top left; the others
   * fill the free cells in reading order. One {r, c, rs, cs} per tile. */
  function checkLayout(active, n = TILES.length) {
    const [c0, r0] = [[0, 0], [1, 0], [1, 1], [0, 1], [0, 0], [1, 0]][active];
    const free = [], out = [];
    for (let r = 0; r < 3; r++) for (let c = 0; c < 3; c++) if (c < c0 || c > c0 + 1 || r < r0 || r > r0 + 1) free.push([r, c]);
    for (let i = 0; i < n; i++) {
      if (i === active) { out.push({ r: r0, c: c0, rs: 2, cs: 2 }); continue; }
      const [r, c] = free[i < active ? i : i - 1];
      out.push({ r, c, rs: 1, cs: 1 });
    }
    return out;
  }
  /** Idle and done: two rows of three in check order. */
  const doneLayout = (n = TILES.length) => [...Array(n)].map((_, i) => ({ r: Math.floor(i / 3), c: i % 3, rs: 1, cs: 1 }));
  /** Tile i's box on Home (w x h), FullView.qml:250-266 exactly. */
  function tileRect(i, ph, active, w, h, L = LAYOUT) {
    const g = L.gutter, gap = L.gap, gw = w - 2 * g, gh = h - L.actionBar - g, cw = (gw - 2 * gap) / 3;
    if (ph === 'running') {
      const cell = checkLayout(active)[i], ch = (gh - 2 * gap) / 3;
      return { x: g + cell.c * (cw + gap), y: g + cell.r * (ch + gap), w: cell.cs * cw + (cell.cs - 1) * gap, h: cell.rs * ch + (cell.rs - 1) * gap };
    }
    const top = g + (ph === 'done' ? L.doneTop : L.heroHeight) + gap, th = (gh - (top - g) - gap) / 2;
    return { x: g + (i % 3) * (cw + gap), y: top + Math.floor(i / 3) * (th + gap), w: cw, h: th };
  }

  // --- the score ring (kit/ScoreRing.qml) and the round action's ring (kit/RoundAction.qml) --------
  const clamp01 = (x) => (Number.isFinite(x) ? Math.min(1, Math.max(0, x)) : 0);
  const grade = (v) => (v == null ? 'Not known' : v >= 80 ? 'Good' : v >= 50 ? 'Fair' : 'Needs work');
  /** The score's colour: the blue-to-teal gradient from 80, amber below, never red; none when unknown. */
  const scoreTone = (v) => (v == null || !Number.isFinite(v) ? 'none' : v >= 80 ? 'gradient' : 'amber');
  /** Score 0..100 -> the arc on a ring of diameter d and stroke s: radius, circumference, the dash
   * (length drawn) and stroke-dashoffset with pathLength 1. */
  function scoreRing(v, d = 100, s = 6) {
    const f = v == null ? 0 : clamp01(v / 100), r = (d - s) / 2, c = 2 * Math.PI * r;
    return { r, c: +c.toFixed(3), dash: +(c * f).toFixed(3), dashoffset: +(1 - f).toFixed(4), tone: scoreTone(v), grade: grade(v) };
  }
  /** The round action's progress ring: radius 47/104 of the diameter, stroke 3.5, from 12 o'clock. */
  function actionRing(p, d = 104) {
    return { r: +((47 / 104) * d).toFixed(3), stroke: 3.5, dashoffset: +(1 - clamp01(p)).toFixed(4) };
  }
  /** Which hero face shows (kit/HeroCard.qml): connecting while checking, connected when good, else off. */
  const heroFace = (ph, band) => (ph === 'running' ? 'connecting' : ph === 'done' && band === 'good' ? 'connected' : 'off');
  /** The round action's face (kit/RoundAction.qml:123). */
  const actionFace = (ph) => (ph === 'running' ? 'running' : ph === 'done' ? 'done' : 'idle');

  /** A count-up value at time t (ms) of a run of `ms` from a to b, eased. */
  function tween(a, b, t, ms, name = 'outCubic') {
    if (!(ms > 0) || t >= ms) return b;
    return a + (b - a) * EASINGS[name](Math.max(0, t) / ms);
  }
  /** A text's leading number, to count up to: "86 of 100" -> {value 86, decimals 0, rest " of 100"}. */
  function splitNumber(text) {
    const m = /^(\d+(?:\.(\d+))?)(.*)$/s.exec(String(text));
    return m ? { value: Number(m[1]), decimals: m[2] ? m[2].length : 0, rest: m[3] } : null;
  }

  const api = { EASINGS, cssEasing, cssVar, TIMING, ease, TILES, tileResult, checkEvents, replay, stops, progress, phase,
    actionLabel, LAYOUT, checkLayout, doneLayout, tileRect, grade, scoreTone, scoreRing, actionRing, heroFace, actionFace,
    tween, splitNumber };
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.ui = api;
}(typeof window === 'undefined' ? globalThis : window));
