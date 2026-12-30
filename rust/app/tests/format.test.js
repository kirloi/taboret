import assert from 'node:assert/strict';
import { test } from 'node:test';

import { ago, cellsBetween, cellsBox, cellsWords, firstFormats, inkOn, shortcutFrom, updateWords } from '../ui/js/format.js';

test('text on a colour is the one that reads best', () => {
  assert.equal(inkOn({ red: 1, green: 1, blue: 1 }), 'black');
  assert.equal(inkOn({ red: 0, green: 0, blue: 0.5 }), 'white');
  // The Mac writes in black on this orange.
  assert.equal(inkOn({ red: 0xfb / 255, green: 0x54 / 255, blue: 0x2b / 255 }), 'black');
});

test('what is said about a new version', () => {
  const said = (update, updates = true) => updateWords(update, { updates });
  assert.equal(said({}), null);
  assert.equal(said({ isChecking: true }), 'Asking GitHub…');
  assert.equal(said({ available: '9.0.0' }), 'Taboret 9.0.0 is available.');
  assert.equal(said({ available: '9.0.0', isChecking: true }), 'Downloading Taboret 9.0.0…');
  assert.equal(said({ available: '9.0.0', isReady: true }), 'Taboret 9.0.0 is ready, and is installed when you quit.');
  assert.equal(said({ available: '9.0.0', isReady: true }, false), 'Taboret 9.0.0 is ready.');
  assert.equal(said({ available: '9.0.0', answer: 'It failed.' }), 'It failed.');
});

test('how long ago', () => {
  assert.deepEqual([5, 60, 3599, 7200, 90000].map(ago), ['now', '1 min ago', '59 min ago', '2 h ago', '1 d ago']);
});

test('keys become a shortcut only when they can be one', () => {
  const press = (code, keys = {}) => shortcutFrom({ code, ctrlKey: false, altKey: false, shiftKey: false, metaKey: false, ...keys });
  assert.deepEqual(press('KeyP', { ctrlKey: true, altKey: true, shiftKey: true }), { keys: 'Ctrl+Alt+Shift+P' });
  assert.deepEqual(press('ArrowUp', { metaKey: true }), { keys: 'Super+Up' });
  assert.deepEqual(press('F9'), { keys: 'F9' });
  assert.equal(press('ControlLeft', { ctrlKey: true }), null);
  assert.match(press('KeyP', { shiftKey: true }).problem, /Add Ctrl/);
  assert.match(press('AudioVolumeUp', { ctrlKey: true }).problem, /can’t be a shortcut/);
});

test('three formats at first, the one being copied before the others', () => {
  const formats = ['hex', 'rgb', 'hsl', 'oklch'].map((id) => ({ id }));
  assert.deepEqual(firstFormats(formats, 'hex'), [0, 1, 2]);
  assert.deepEqual(firstFormats(formats, 'oklch'), [3, 0, 1]);
});

test('a layout is drawn from one corner to the other, whichever comes first', () => {
  assert.deepEqual(cellsBetween([8.5 / 12, 5.5 / 6], [4.5 / 12, 2.5 / 6]), { column: 4, row: 2, width: 5, height: 4 });
  assert.deepEqual(cellsBetween([-3, -1], [9, 9]), { column: 0, row: 0, width: 12, height: 6 });
  assert.deepEqual(cellsBox({ column: 6, row: 0, width: 6, height: 3 }), { left: '50%', top: '0%', width: '50%', height: '50%' });
  assert.match(cellsWords({ cells: { column: 0, row: 0, width: 4, height: 6 } }), /^33% wide, 100% high/);
});
