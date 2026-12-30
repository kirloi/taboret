// The Windows drawer: puts the window in use in one of the layouts.

import { act, app, ask } from './app.js';
import { button, choices, h, icon, redraw, switchRow } from './dom.js';
import { cellsBox } from './format.js';

/** A small screen with the layout filled in. None draws an empty one. */
export function zonePicture(zone) {
  const box = zone && cellsBox(zone.cells);
  return h('span', { className: 'screen', 'aria-hidden': 'true' }, box && h('i', { css: box }));
}

export class WindowsDrawer {
  constructor() {
    this.element = h('div', { className: 'body' });
    this.accessory = h('div');
    this.now = { app: null, snapIsOn: false };
    /** The layout under the pointer, drawn large. */
    this.pointed = null;
    window.addEventListener('focus', () => this.look());
    this.look();
  }

  async look() {
    this.now = await ask('windows_now');
    if (app.state) this.draw();
  }

  draw() {
    if (!this.element.isConnected) return;
    const { settings: { windows }, shortcuts, gaps } = app.state;
    // Changed from the settings: whether Windows still snaps has to be asked again.
    const asked = `${windows.on} ${windows.takesOver}`;
    if (asked !== this.asked) { this.asked = asked; this.look(); }
    if (!windows.on) {
      redraw(this.element, h('div', { className: 'welcome' }, icon('layouts'), h('h3', {}, 'Put windows in their place'),
        h('p', {}, 'With a click here, by shortcut, or by dragging one to an edge of the screen.'),
        button('Turn On', async () => { await act('manageWindows', { on: true }); this.look(); }, { className: 'main' })));
      return;
    }
    const zones = new Map(windows.plan.zones.map((zone) => [`zone ${zone.id}`, zone]));
    const actions = shortcuts.filter(({ action }) => zones.has(action) || action === 'nextScreen' || action === 'putBack');
    this.title = h('p', { className: 'large cut' });
    this.words = h('p', { className: 'quiet' });
    this.screen = h('span', { className: 'screen large-screen', 'aria-hidden': 'true', css: { 'aspect-ratio': `${screen.width} / ${screen.height}` } }, h('i'));
    redraw(this.element,
      h('div', { className: 'hero windows' }, h('div', { className: 'say' }, this.title, this.words), this.screen),
      h('div', { className: 'scroll pad stack', data: { scroll: 'windows' } },
        windows.drags && this.now.snapIsOn && h('div', { className: 'note' },
          h('p', { className: 'grow' }, 'Windows still snaps at the edges itself, so for now it decides what dragging does.'),
          button('Let Taboret Do It', () => this.replaceSnap(true))),
        h('div', { className: 'layouts' }, actions.map((one) => this.tile(one, zones.get(one.action)))),
        h('div', { className: 'row' }, button('Edit Layouts and Shortcuts…', () => act('openSettings', { page: 'windows' }))),
        switchRow('Place windows dragged to an edge', windows.drags, (on) => act('placeByDragging', { on })),
        switchRow('Stop Windows from snapping at the edges', windows.takesOver, (on) => this.replaceSnap(on)),
        h('div', { className: 'row' }, h('span', { className: 'grow' }, 'Gap'), choices('Gap', gaps.map((gap) => [gap, gap ? `${gap} px` : 'None']), windows.gap, (gap) => act('setGap', { gap }), gaps.length, 'gaps')),
        h('div', { className: 'row' }, button('Turn Off', async () => { await act('manageWindows', { on: false }); this.look(); }))));
    this.point(this.pointed);
  }

  async replaceSnap(on) {
    await act('replaceSnap', { on });
    this.look();
  }

  tile({ action, title, keys }, zone) {
    const one = { title, keys, zone };
    return h('button', { type: 'button', className: 'layout', title: keys ? `${title} (${keys})` : title, data: { key: `layout ${action}` },
      onpointerenter: () => this.point(one), onpointerleave: () => this.point(null), onfocus: () => this.point(one), onblur: () => this.point(null),
      onclick: async () => { await act('moveWindow', { action }); this.look(); } },
    zone ? zonePicture(zone) : h('span', { className: 'symbol' }, icon(action === 'nextScreen' ? 'screens' : 'back')), h('small', { className: 'cut' }, title));
  }

  /** Only the top changes: drawing the tiles again under the pointer would never end. */
  point(one) {
    this.pointed = one;
    if (!this.title) return;
    const { app: name } = this.now;
    this.title.textContent = one?.title ?? name ?? 'No window yet';
    this.words.textContent = one ? one.keys ?? 'No shortcut yet' : name ? 'is the one that moves. Choose its place.' : 'Click a window first, then choose its place.';
    const window = this.screen.firstChild, box = one?.zone ? cellsBox(one.zone.cells) : { left: '30%', top: '25%', width: '40%', height: '50%' };
    this.screen.classList.toggle('placed', Boolean(one?.zone));
    for (const [name, value] of Object.entries(box)) window.style.setProperty(name, value);
  }
}
