// Puts a window together: the panel over the tray, the window with the drawers side by side, or the settings.

import { act, app, ask, label } from './app.js';
import { ClipboardDrawer } from './clipboard.js';
import { ColourDrawer } from './colour.js';
import { button, h, icon, iconButton, menuKeys, redraw, strip } from './dom.js';
import { updateWords } from './format.js';
import { RenamerDrawer } from './renamer.js';
import { Settings } from './settings.js';
import { WindowsDrawer } from './windows.js';

const { listen, emit } = window.__TAURI__.event;
const { getCurrentWebview } = window.__TAURI__.webview;
const $ = (id) => document.getElementById(id);
const isPanel = label === 'panel', isSettings = label === 'settings';
document.body.className = label;

const drawers = isSettings ? [] : [
  { id: 'clipboard', title: 'Clipboard', symbol: 'clipboard', view: new ClipboardDrawer() },
  { id: 'colour', title: 'Colour', symbol: 'palette', view: new ColourDrawer() },
  { id: 'renamer', title: 'Renamer', symbol: 'renamer', view: new RenamerDrawer() },
];
// Where windows can be moved, their drawer goes after the clipboard, as on the Mac.
const addWindows = () => drawers.splice(1, 0, { id: 'windows', title: 'Windows', symbol: 'layouts', view: new WindowsDrawer() });
const view = (id) => drawers.find((d) => d.id === id).view;
const settings = isSettings ? new SettingsLater() : null;
let open = 'colour';

/** The settings draw as soon as they are made, so they wait for the state. */
function SettingsLater() { this.draw = () => { this.view ??= new Settings(); if (!$('content').contains(this.view.element)) $('content').replaceChildren(this.view.element); this.view.draw(); };
  this.open = (page) => { this.draw(); this.view.open(page); }; }

function openDrawer(id) {
  // The window always has one open; the panel can have none.
  open = open === id && isPanel ? null : id;
  drawCabinet();
  if (open === 'clipboard') view('clipboard').load().then(() => view('clipboard').focus());
  if (open === 'windows') view('windows').look();
}

function preview({ id }) {
  const { state } = app, count = state.rename.files.length;
  if (id === 'clipboard') return h('small', {}, state.settings.clipboard ? String(state.clips) : 'Off');
  if (id === 'windows') return h('small', {}, state.settings.windows.on ? '' : 'Off');
  if (id === 'renamer') return h('small', {}, count ? String(count) : '');
  const latest = state.palettes.find((p) => p.id === state.activePalette) ?? state.palettes.at(-1);
  return strip((latest?.swatches ?? state.history.slice(0, 8)).map((s) => s.colour), 'mini');
}

function drawCabinet() {
  redraw($('content'), ...drawers.map((drawer) => {
    if (drawer.id !== open) {
      return h('button', { type: 'button', className: 'drawer closed', title: `Open ${drawer.title}`, 'aria-expanded': 'false', data: { key: `drawer ${drawer.id}` }, onclick: () => openDrawer(drawer.id) },
        h('span', { className: 'title' }, drawer.title), h('span', { className: 'symbol' }, icon(drawer.symbol)), preview(drawer), h('span', { className: 'handle' }));
    }
    const title = isPanel
      ? h('button', { type: 'button', className: 'title', 'aria-expanded': 'true', data: { key: `drawer ${drawer.id}` }, onclick: () => openDrawer(drawer.id) }, drawer.title)
      : h('h1', { className: 'title' }, drawer.title);
    return h('section', { className: `drawer open ${drawer.id}`, 'aria-label': drawer.title }, h('header', {}, title, drawer.view.accessory), drawer.view.element, h('span', { className: 'handle' }));
  }));
  if (open) view(open).draw();
}

function drawBar() {
  const { settings: { clipboard, onTop, windows }, knowsWindows } = app.state;
  redraw($('bar'), iconButton('Settings', 'gear', () => act('openSettings')),
    iconButton('Clipboard history', 'clipboard', () => act('keepClips', { on: !clipboard }), { on: clipboard, className: 'tool' }),
    knowsWindows && iconButton('Window layouts', 'layouts', async () => { await act('manageWindows', { on: !windows.on }); view('windows').look(); }, { on: windows.on, className: 'tool' }),
    h('span', { className: 'gap' }),
    isPanel ? iconButton('Open as a window', 'window', () => act('openWindow')) : iconButton('Keep on top of other windows', 'top', () => act('keepOnTop', { on: !onTop }), { on: onTop }),
    iconButton('Quit Taboret', 'power', () => act('quit')));
}

function drawBanners() {
  const { problem, update } = app.state;
  redraw($('banners'), problem && h('div', { className: 'banner' }, h('p', {}, problem), button('OK', () => act('dismiss'))),
    update.available && h('div', { className: 'banner' }, h('p', {}, updateWords(update, app.state.settings)), button('Later', () => act('later')),
      update.canInstall ? button('Install and Restart', () => act('installUpdate'), { disabled: update.isChecking }) : button('Download…', () => act('download'), { title: 'Opens the download page in your browser' })));
}

function use(state) {
  app.state = state;
  if (state.knowsWindows && drawers.length === 3) addWindows();
  if (state.settings.theme) document.documentElement.dataset.theme = state.settings.theme;
  else delete document.documentElement.dataset.theme;
  drawBanners();
  if (isSettings) { settings.draw(); return; }
  drawBar();
  drawCabinet();
}

const showing = {
  clipboard: () => { if (open !== 'clipboard') openDrawer('clipboard'); else view('clipboard').load().then(() => view('clipboard').focus()); },
  renamer: () => { if (open !== 'renamer') openDrawer('renamer'); },
  board: () => { if (open !== 'colour') openDrawer('colour'); view('colour').show('board'); },
  contrast: () => { if (open !== 'colour') openDrawer('colour'); view('colour').show('contrast'); },
};

menuKeys($('menu'));
window.addEventListener('contextmenu', (event) => { if (!event.target.matches('input, textarea, pre')) event.preventDefault(); });
window.addEventListener('keydown', (event) => {
  // It is an app, not a page: nothing to reload or print.
  if (event.key === 'F5' || (event.ctrlKey && ['KeyR', 'KeyP'].includes(event.code))) event.preventDefault();
});

await listen('state', ({ payload }) => use(payload));
if (isSettings) await listen('page', ({ payload }) => settings.open(payload));
use(await ask('snapshot'));
if (!isSettings) {
  await listen('clips', () => view('clipboard').load());
  await listen('palette', ({ payload }) => { if (open === 'colour') view('colour').openSet(payload); });
  await listen('picked', ({ payload }) => view('colour').picked(payload));
  await listen('show', ({ payload }) => showing[payload]());
  view('clipboard').load();
  getCurrentWebview().onDragDropEvent(({ payload }) => {
    document.body.classList.toggle('targeted', payload.type === 'enter' || payload.type === 'over');
    if (payload.type === 'drop' && open) ask('add_files', { drawer: open, paths: payload.paths });
  });
}
if (isPanel) {
  let height = 0;
  const fit = () => {
    const wanted = Math.ceil(document.documentElement.getBoundingClientRect().height);
    if (wanted === height) return;
    ask('fit', { height: wanted, isFirst: height === 0 });
    height = wanted;
  };
  new ResizeObserver(fit).observe(document.documentElement);
}
emit('ready');
