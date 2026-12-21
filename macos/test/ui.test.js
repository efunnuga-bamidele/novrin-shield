'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const U = require('../renderer/ui');
const { CHECKS } = require('../lib/checks');

const css = fs.readFileSync(path.join(__dirname, '../renderer/style.css'), 'utf8');
const sec = (ms) => `${ms / 1000}s`.replace(/^0\./, '.');

test('ui: Qt curves end where they should; OutBack overshoots', () => {
  for (const f of Object.values(U.EASINGS)) { assert.ok(Math.abs(f(0)) < 1e-12); assert.ok(Math.abs(f(1) - 1) < 1e-12); }
  const peak = (f) => Math.max(...[...Array(101)].map((_, i) => f(i / 100)));
  assert.ok(peak(U.EASINGS.outBack) > 1.09 && peak(U.EASINGS.outBack12) > 1.05 && peak(U.EASINGS.outBack12) < peak(U.EASINGS.outBack));
  assert.ok(Math.abs(U.EASINGS.inOutSine(0.5) - 0.5) < 1e-12);
  assert.match(U.cssEasing('outCubic'), /^linear\(0, 0\.1199, .*, 1\)$/);
  assert.equal(U.cssVar('outBack12'), '--ease-out-back-12');
});

test('ui: style.css publishes every curve exactly as ui.js samples it', () => {
  for (const name of Object.keys(U.EASINGS)) {
    const v = `${U.cssVar(name)}: ${U.cssEasing(name)};`;
    assert.ok(css.includes(v), v);
  }
});

// The animation inventory of the Linux plasmoid: one line per animation, its duration, curve and
// the CSS rule that plays it.
const INVENTORY = [
  ['drift', 24000, 'inOutSine', 'NovrinBackdrop.qml:93-104', 'drift 24s var(--ease-in-out-sine) infinite alternate'],
  ['scoreCount', 1300, 'outCubic', 'ScoreRing.qml:28-31', 'stroke-dashoffset 1.3s var(--ease-out-cubic)'],
  ['heroFace', 900, 'linear', 'HeroCard.qml:37', 'opacity .9s var(--ease-linear)'],
  ['ripple', 2100, 'outCubic', 'HeroCard.qml:60-87', 'ripple-scale 3.5s var(--ease-out-cubic) infinite'],
  ['rippleStagger', 700, 'linear', 'HeroCard.qml:79', 'calc(var(--i, 0) * 700ms)'],
  ['heroGlow', 1800, 'inOutSine', 'HeroCard.qml:198-209', 'breathe 1.8s var(--ease-in-out-sine) infinite alternate'],
  ['emblemFloat', 3000, 'inOutSine', 'HeroCard.qml:210-215', 'float 3s var(--ease-in-out-sine) infinite alternate'],
  ['actionRing', 450, 'outCubic', 'RoundAction.qml:28', 'stroke-dashoffset .45s var(--ease-out-cubic)'],
  ['actionPress', 250, 'outBack', 'RoundAction.qml:109-112', 'transform .25s var(--ease-out-back)'],
  ['actionFace', 500, 'linear', 'RoundAction.qml:123', 'opacity .5s var(--ease-linear)'],
  ['labelPop', 450, 'outBack12', 'RoundAction.qml:169-177', 'label-pop .45s var(--ease-out-back-12)'],
  ['halo', 1800, 'inOutSine', 'RoundAction.qml:185-196', 'halo 1.8s var(--ease-in-out-sine) infinite alternate'],
  ['tileAccent', 300, 'linear', 'GlassTile.qml:59,67', 'opacity .3s var(--ease-linear)'],
  ['switchFill', 200, 'linear', 'NovrinSwitch.qml:32', 'opacity .2s var(--ease-linear)'],
  ['switchKnob', 250, 'outBack12', 'NovrinSwitch.qml:61-67', 'transform .25s var(--ease-out-back-12)'],
  ['dotPulse', 500, 'inOutSine', 'StatusDot.qml:62-68', 'pulse .5s var(--ease-in-out-sine) infinite alternate'],
  ['tileMove', 750, 'outBack', 'FullView.qml:866-869', 'transform .75s var(--ease-out-back), width .75s var(--ease-out-back), height .75s var(--ease-out-back)'],
  ['panelFade', 300, 'outCubic', 'FullView.qml:997', 'fade-in .3s var(--ease-out-cubic)'],
  ['sheetFade', 300, 'outCubic', 'FullView.qml:1135', 'opacity .3s var(--ease-out-cubic)'],
  ['step', 600, 'linear', 'FullView.qml:130', null],
  ['deadline', 15000, 'linear', 'FullView.qml:135', null],
];

test('ui: TIMING has every inventory line, with its duration, curve and source; the CSS plays it', () => {
  assert.deepEqual(Object.keys(U.TIMING).sort(), INVENTORY.map((l) => l[0]).sort());
  for (const [k, ms, curve, from, rule] of INVENTORY) {
    const t = U.TIMING[k];
    assert.equal(t.ms, ms, k); assert.equal(t.ease, curve, k); assert.ok(t.from.includes(from), `${k}: ${t.from}`);
    if (!rule) continue;
    assert.ok(css.includes(rule), `${k}: ${rule}`);
    if (k !== 'ripple' && k !== 'rippleStagger') assert.ok(rule.includes(sec(ms)) || rule.includes(`${ms}ms`), k);
  }
  // the ripple: 2100 ms moving, then still until the next, a cycle of 2100 + 2 * 700 ms
  assert.equal(sec(U.TIMING.ripple.ms + 2 * U.TIMING.rippleStagger.ms), '3.5s');
  assert.match(css, /@keyframes ripple-scale \{ 0% \{[^}]*\} 60%, 100%/);
  assert.equal(U.TIMING.ripple.ms / (U.TIMING.ripple.ms + 2 * U.TIMING.rippleStagger.ms), 0.6);
  assert.ok((css.match(/@keyframes /g) || []).length >= 10);
  assert.match(css, /@media \(prefers-reduced-motion: reduce\) \{\s*\*, \*::before, \*::after \{ animation-duration: \.001ms !important; animation-iteration-count: 1 !important;[^}]*transition-duration: \.001ms !important/);
});

test('ui: the score is the blue-to-teal gradient from 80, amber below, never red', () => {
  assert.equal(U.scoreTone(100), 'gradient'); assert.equal(U.scoreTone(80), 'gradient');
  assert.equal(U.scoreTone(79), 'amber'); assert.equal(U.scoreTone(0), 'amber');
  assert.equal(U.scoreTone(null), 'none');
  assert.deepEqual([80, 79, 50, 49, null].map(U.grade), ['Good', 'Fair', 'Fair', 'Needs work', 'Not known']);
  const r = U.scoreRing(86);
  assert.equal(r.r, 47); assert.equal(r.c, +(2 * Math.PI * 47).toFixed(3));
  assert.equal(r.dashoffset, 0.14); assert.equal(r.dash, +(2 * Math.PI * 47 * 0.86).toFixed(3));
  assert.equal(U.scoreRing(null).dashoffset, 1); assert.equal(U.scoreRing(140).dashoffset, 0);
  assert.deepEqual(U.actionRing(0.25), { r: 47, stroke: 3.5, dashoffset: 0.75 });
  assert.ok(!/#ef4444|#dc2626|red/i.test(css.match(/\.score-ring[^{]*\{[^}]*\}/g).join('')));
  assert.equal(U.tween(0, 86, 0, 1300), 0); assert.equal(U.tween(0, 86, 1300, 1300), 86);
  assert.equal(U.tween(0, 10, 650, 1300), 10 * U.EASINGS.outCubic(0.5)); assert.equal(U.tween(3, 7, 5, 0), 7);
  assert.deepEqual(U.splitNumber('86 of 100'), { value: 86, decimals: 0, rest: ' of 100' });
  assert.equal(U.splitNumber('Not known'), null);
});

const results = () => CHECKS.map((c) => ({ id: c.id, title: c.title, why: c.why,
  status: c.id === 'stealth' ? 'attention' : c.id === 'updates' ? 'unknown' : 'ok' }));

test('ui: the six tiles hold each of the Mac checks once, with emblems that ship', () => {
  const ids = U.TILES.flatMap((t) => t.checks);
  assert.deepEqual([...ids].sort(), CHECKS.map((c) => c.id).sort());
  assert.equal(U.TILES.length, 6);
  for (const t of U.TILES) assert.ok(fs.existsSync(path.join(__dirname, '../renderer/assets', `${t.emblem}.svg`)), t.emblem);
  assert.ok(fs.existsSync(path.join(__dirname, '../renderer/assets/emblem-shield.svg')));
});

test('ui: check events are per tile its steps then its result, in tile order, then done', () => {
  const ev = U.checkEvents(results(), { value: 85, band: 'good' });
  assert.deepEqual(ev.slice(0, 3).map((e) => e.event), ['step', 'step', 'tile']);
  assert.deepEqual(ev[0], { event: 'step', tile: 'firewall', id: 'firewall', label: 'Firewall', status: 'ok' });
  assert.deepEqual(ev[2], { event: 'tile', tile: 'firewall', tone: 'attention', line: '1 needs attention' });
  assert.deepEqual(ev.at(-1), { event: 'done', value: 85, band: 'good' });
  assert.deepEqual(ev.filter((e) => e.event === 'tile').map((e) => e.tile), U.TILES.map((t) => t.id));
  assert.equal(ev.find((e) => e.event === 'tile' && e.tile === 'updates').tone, 'unknown');
  assert.equal(ev.find((e) => e.event === 'tile' && e.tile === 'hardening').line, 'All on');
  assert.equal(ev.length, CHECKS.length + U.TILES.length + 1);
  assert.deepEqual(U.checkEvents([], {}), []); assert.deepEqual(U.checkEvents(undefined), []);
  assert.equal(U.checkEvents([{ id: 'sip', title: 'x', status: 'weird' }]).find((e) => e.id === 'sip').status, 'unknown');
});

test('ui: replay pauses once per tile; the active tile moves on and progress follows FullView', () => {
  const ev = U.checkEvents(results(), { value: 85, band: 'good' });
  const st = U.stops(ev);
  assert.equal(st.length, U.TILES.length + 1); assert.equal(st[0], 2); assert.equal(st.at(-1), ev.length);
  const r0 = U.replay(ev, st[0]);
  assert.equal(r0.active, 0); assert.deepEqual(r0.tiles[0].steps.map((s) => s.id), ['firewall', 'stealth']);
  assert.equal(r0.tiles[0].result, null); assert.equal(U.progress(r0), 0.5 / 6); assert.equal(U.phase(false, r0), 'running');
  const r1 = U.replay(ev, st[1]);
  assert.equal(r1.active, 1); assert.equal(r1.tiles[0].result.tone, 'attention'); assert.equal(r1.tiles[1].steps.length, 1);
  const all = U.replay(ev, st.at(-1));
  assert.equal(all.active, 5); assert.equal(U.progress(all), 1); assert.deepEqual(all.done, { value: 85, band: 'good' });
  assert.equal(U.phase(false, all), 'done'); assert.equal(U.phase(false, null), 'idle'); assert.equal(U.phase(true, null), 'running');
  assert.equal(U.progress(U.replay([], 0), false), 0);
  assert.deepEqual(['idle', 'running', 'done'].map(U.actionLabel), ['Check', 'Stop', 'Check again']);
  assert.deepEqual(['idle', 'running', 'done'].map(U.actionFace), ['idle', 'running', 'done']);
  assert.deepEqual([['running'], ['done', 'good'], ['done', 'fair'], ['idle']].map((a) => U.heroFace(...a)), ['connecting', 'connected', 'off', 'off']);
  assert.deepEqual(U.stops([]), [0]);
});

test('ui: while checking the active tile grows to 2x2, clockwise, and nothing overlaps', () => {
  const cells = (l) => l.flatMap((c) => [...Array(c.rs * c.cs)].map((_, k) => `${c.r + Math.floor(k / c.cs)},${c.c + (k % c.cs)}`));
  const corner = [[0, 0], [0, 1], [1, 1], [1, 0], [0, 0], [0, 1]];  // [r, c]: FullView.qml:254
  for (let a = 0; a < 6; a++) {
    const l = U.checkLayout(a);
    assert.deepEqual(l[a], { r: corner[a][0], c: corner[a][1], rs: 2, cs: 2 });
    const used = cells(l);
    assert.equal(used.length, 9); assert.equal(new Set(used).size, 9);
  }
  assert.deepEqual(U.checkLayout(1).map((c) => [c.r, c.c]), [[0, 0], [0, 1], [1, 0], [2, 0], [2, 1], [2, 2]]);
  const d = cells(U.doneLayout());
  assert.equal(new Set(d).size, 6); assert.ok(d.every((s) => +s[0] < 2));
  // FullView.qml:250-266 in pixels, for a 900 x 700 Home: running, the active tile is two cells and a gap
  const cw = (900 - 48 - 32) / 3, ch = (700 - 128 - 24 - 32) / 3;
  assert.deepEqual(U.tileRect(0, 'running', 0, 900, 700), { x: 24, y: 24, w: 2 * cw + 16, h: 2 * ch + 16 });
  assert.deepEqual(U.tileRect(1, 'running', 0, 900, 700), { x: 24 + 2 * (cw + 16), y: 24, w: cw, h: ch });
  const th = (700 - 128 - 24 - 136 - 16 - 16) / 2;
  assert.deepEqual(U.tileRect(4, 'done', 0, 900, 700), { x: 24 + cw + 16, y: 24 + 136 + 16 + th + 16, w: cw, h: th });
  assert.equal(U.tileRect(0, 'idle', 0, 900, 700).y, 24 + 268 + 16);
});
