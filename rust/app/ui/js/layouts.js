// The Windows page of the settings: draw the layouts, and say what each edge does.

import { act, app, ask } from './app.js';
import { button, card, h, hint, icon, openMenu, switchRow } from './dom.js';
import { cellsBetween, cellsBox, cellsWords } from './format.js';
import { zonePicture } from './windows.js';

const EDGES = [['topLeft', 'Top left corner'], ['top', 'Top edge'], ['topRight', 'Top right corner'], ['left', 'Left edge'], null, ['right', 'Right edge'],
  ['bottomLeft', 'Bottom left corner'], ['bottom', 'Bottom edge'], ['bottomRight', 'Bottom right corner']];

export class Layouts {
  /** `shortcut` draws the row of one, and `redraw` the page. */
  constructor(shortcut, redraw) {
    Object.assign(this, { shortcut, redraw, selected: null, snapIsOn: false });
    window.addEventListener('focus', () => this.look());
    this.look();
  }

  async look() {
    ({ snapIsOn: this.snapIsOn } = await ask('windows_now'));
    this.redraw();
  }

  draw() {
    const { settings: { windows }, otherLayouts } = app.state, { zones, edges } = windows.plan;
    // The first until another is clicked.
    const zone = zones.find((z) => z.id === this.selected) ?? zones[0];
    return [
      !windows.on && card('Windows', 'layouts', h('div', { className: 'row' }, h('p', { className: 'grow hint' }, 'Window layouts are off. You can still prepare everything here.'),
        button('Turn On', () => act('manageWindows', { on: true })))),
      card('Layouts', 'layouts', h('div', { className: 'layouts' }, zones.map((z) => this.choice(z, z === zone)),
        h('button', { type: 'button', className: 'layout add', data: { key: 'add layout' }, 'aria-haspopup': 'menu', onclick: (e) => openMenu(e, [
          { title: 'Draw a New One', act: () => this.add(null) }, otherLayouts.length > 0 && null, ...otherLayouts.map((z) => ({ title: z.name, act: () => this.add(z.id) }))]) },
        h('span', { className: 'symbol' }, icon('plus')), h('small', {}, 'Add'))),
      zone && this.editor(zone)),
      card('Dragging a window to', 'window', switchRow('Place windows dragged to an edge', windows.drags, (on) => act('placeByDragging', { on })),
        switchRow('Stop Windows from snapping at the edges', windows.takesOver, async (on) => { await act('replaceSnap', { on }); this.look(); }),
        hint(windows.drags && this.snapIsOn && windows.on ? 'Windows still snaps at the edges itself, so for now it decides what dragging does.'
          : 'Only while Taboret is open: what you chose in Windows’ settings doesn’t change. Win and the arrow keys work as always.'),
        h('div', { className: 'edges', inert: !windows.drags }, EDGES.map((edge) => (edge ? this.edge(...edge, zones, edges) : hint('A corner left empty does what its edge does.'))))),
      card('Other shortcuts', 'keyboard', this.shortcut('nextScreen'), this.shortcut('putBack')),
      hint('Programs that run as administrator, and those with the whole screen, stay where they are.'),
    ].filter(Boolean);
  }

  choice(zone, isOn) {
    return h('button', { type: 'button', className: 'layout', 'aria-pressed': String(isOn), title: zone.name, data: { key: `choose ${zone.id}` },
      onclick: () => { this.selected = zone.id; this.redraw(); } }, zonePicture(zone), h('small', { className: 'cut' }, zone.name || 'Untitled'));
  }

  async add(ready) {
    const before = new Set(app.state.settings.windows.plan.zones.map((z) => z.id));
    await act('addLayout', { ready });
    const { settings } = await ask('snapshot');
    this.selected = settings.windows.plan.zones.find((z) => !before.has(z.id))?.id ?? null;
    this.redraw();
  }

  editor(zone) {
    const change = (more) => act('changeLayout', { zone: { ...zone, ...more } });
    const size = (name, key) => h('input', { type: 'number', min: 200, max: 10000, value: zone.size[key], 'aria-label': name, data: { key: `${key} ${zone.id}` },
      onchange: (e) => { if (e.target.checkValidity() && e.target.value) change({ size: { ...zone.size, [key]: Math.round(e.target.valueAsNumber) } }); else e.target.value = zone.size[key]; } });
    return h('div', { className: 'editor' }, this.canvas(zone, change),
      h('div', { className: 'stack' },
        h('input', { type: 'text', value: zone.name, placeholder: 'Name', 'aria-label': 'Name', spellcheck: false, data: { key: `name ${zone.id}` }, onchange: (e) => change({ name: e.target.value.trim() }) }),
        this.shortcut(`zone ${zone.id}`, 'Shortcut'),
        zone.size && h('div', { className: 'row sizes' }, size('Width', 'width'), '×', size('Height', 'height'), h('small', {}, 'px')),
        hint(cellsWords(zone)), h('span', { className: 'gap' }),
        h('div', { className: 'row' }, button('Delete', () => { this.selected = null; act('deleteLayout', { zone: zone.id }); }, { className: 'red' }))));
  }

  /** A screen divided in cells: drag from one to another to draw the layout. */
  canvas(zone, change) {
    const fill = h('i', { css: cellsBox(zone.cells) });
    const canvas = h('div', { className: 'canvas', title: 'Drag from one cell to another' }, fill);
    canvas.addEventListener('pointerdown', (down) => {
      if (down.button !== 0) return;
      const box = canvas.getBoundingClientRect();
      const at = (e) => [(e.clientX - box.left) / box.width, (e.clientY - box.top) / box.height];
      const from = at(down);
      let cells;
      const draw = (e) => {
        cells = cellsBetween(from, at(e));
        for (const [name, value] of Object.entries(cellsBox(cells))) fill.style.setProperty(name, value);
      };
      canvas.setPointerCapture(down.pointerId);
      draw(down);
      canvas.addEventListener('pointermove', draw);
      // Saved once, at the end: every change draws the page again, canvas and all.
      canvas.addEventListener('pointerup', () => change({ cells, size: null }), { once: true });
      canvas.addEventListener('pointercancel', () => this.redraw(), { once: true });
    });
    return canvas;
  }

  edge(edge, title, zones, edges) {
    const zone = zones.find((z) => z.id === edges[edge]), set = (id) => act('setEdge', { edge, zone: id });
    const name = zone ? zone.name || 'Untitled' : 'Nothing';
    return h('button', { type: 'button', className: 'edge', title, 'aria-label': `${title}: ${name}`, 'aria-haspopup': 'menu', data: { key: `edge ${edge}` },
      onclick: (e) => openMenu(e, [{ title: 'Nothing', on: !zone, act: () => set(null) }, null, ...zones.map((z) => ({ title: z.name || 'Untitled', on: z === zone, act: () => set(z.id) }))]) },
    zonePicture(zone), h('span', { className: `cut ${zone ? '' : 'quiet'}` }, name));
  }
}
