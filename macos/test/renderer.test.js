'use strict';
// The window's page: what index.html must load and declare for app.js and style.css to work.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const dir = path.join(__dirname, '..', 'renderer');
const html = fs.readFileSync(path.join(dir, 'index.html'), 'utf8');
const app = fs.readFileSync(path.join(dir, 'app.js'), 'utf8');
const css = fs.readFileSync(path.join(dir, 'style.css'), 'utf8');

test('renderer: index.html loads ui.js before app.js, with the CSP unchanged', () => {
  const ui = html.indexOf('<script src="ui.js"></script>'), main = html.indexOf('<script src="app.js"></script>');
  assert.ok(ui >= 0 && main > ui, 'ui.js, then app.js');
  assert.ok(html.includes(`<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:">`));
});

test('renderer: the gradients style.css refers to are defined once in index.html', () => {
  for (const id of ['score-gradient', 'action-gradient']) {
    assert.ok(css.includes(`url(#${id})`), `style.css uses #${id}`);
    assert.equal(html.split(`id="${id}"`).length - 1, 1, `index.html defines #${id}`);
  }
});

test('renderer: app.js writes no style attributes or <style> (the CSP blocks them)', () => {
  assert.ok(!/style\s*=\s*["'`]/.test(app), 'no style="…" in markup');
  assert.ok(!/<style/i.test(app));
  assert.ok(app.includes('window.ui') && app.includes('ui.checkEvents') && app.includes('ui.tileRect'), 'app.js runs on ui.js');
});
