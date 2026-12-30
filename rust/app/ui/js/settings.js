// The settings window.

import { act, app, ask } from './app.js';
import { button, card, choices, h, hint, icon, iconButton, redraw, switchRow } from './dom.js';
import { shortcutFrom, updateWords } from './format.js';
import { Layouts } from './layouts.js';

export class Settings {
  constructor() {
    this.element = h('div', { className: 'settings' });
    this.page = 'general';
    this.recording = null;
    this.problems = {};
    if (app.state.knowsWindows) this.layouts = new Layouts((...about) => this.shortcut(...about), () => { if (this.page === 'windows') this.draw(); });
    ask('starts_at_login').then((on) => { this.login = on; this.draw(); });
    window.addEventListener('keydown', (e) => this.key(e), true);
    // The keys would stay held.
    window.addEventListener('blur', () => this.stop());
  }

  draw() {
    const pages = [['general', 'General', 'gear', () => this.general()], ['formats', 'Formats', 'number', () => this.formats()],
      app.state.knowsApps && ['apps', 'Smart Formats', 'app', () => this.apps()],
      ['clipboard', 'Clipboard', 'clipboard', () => this.clipboard()], this.layouts && ['windows', 'Windows', 'layouts', () => this.layouts.draw()], ['shortcuts', 'Shortcuts', 'keyboard', () => this.shortcuts()]].filter(Boolean);
    redraw(this.element,
      h('nav', { className: 'tabs', 'aria-label': 'Settings' }, pages.map(([id, title, symbol]) => h('button', { type: 'button', 'aria-current': this.page === id ? 'page' : undefined,
        data: { key: `tab ${id}` }, onclick: () => this.open(id) }, icon(symbol), title))),
      h('div', { className: 'pages', data: { scroll: this.page } }, pages.find(([id]) => id === this.page)[3]()));
  }

  open(page) {
    this.stop();
    this.page = page;
    this.draw();
    if (page === 'windows') this.layouts.look();
  }

  general() {
    const { settings, update, version } = app.state;
    return [
      card('Appearance', 'contrast', choices('Appearance', [['', 'System'], ['light', 'Light'], ['dark', 'Dark']], settings.theme, (theme) => act('setTheme', { theme }))),
      card('Startup', 'power', switchRow('Start Taboret when you sign in', this.login ?? false, async (on) => {
        await act('startAtLogin', { on });
        this.login = await ask('starts_at_login');
        this.draw();
      }), hint('Starts in the tray, without opening the window.')),
      card('Updates', 'update', switchRow('Keep Taboret up to date', settings.updates, (on) => act('tellUpdates', { on })),
        hint('Asks GitHub once a day, and installs a new version when you quit. Installed from a .msi or a .deb, Taboret only tells you. It is the only time it goes online, and nothing about you or your work is sent.'),
        h('div', { className: 'row' }, h('span', { className: 'grow' }, updateWords(update, settings) ?? `You have Taboret ${version}.`),
          update.available && update.canInstall ? button('Install and Restart', () => act('installUpdate'), { disabled: update.isChecking })
            : update.available ? button('Download…', () => act('download'), { title: 'Opens the download page in your browser' })
            : button('Check Now', () => act('checkUpdates'), { disabled: update.isChecking }))),
      card('Privacy', 'shield', hint(app.state.knowsApps
        ? 'Taboret reads the screen only while you pick a colour: the few pixels around the pointer, and it keeps only the one you choose. The clipboard is read only while its history is on.'
        : 'Taboret never sees your screen: the desktop’s own picker hands over only the colour you choose. The clipboard is read only while its history is on.')),
    ];
  }

  formats() {
    const { formats, customFormats, defaultFormat, placeholders } = app.state;
    return [
      card('Copy colours as', 'copy', choices('Format', formats.map((f) => [f.id, f.name]), defaultFormat, (format) => act('setFormat', { format }), 2)),
      card('Your formats', 'plus', customFormats.map((f) => h('div', { className: 'row' }, h('span', { className: 'grow' }, f.name), h('span', { className: 'code' }, f.template),
        iconButton(`Delete ${f.name}`, 'trash', () => act('deleteFormat', { format: f.id }), { className: 'small' }))),
      h('form', { className: 'row', onsubmit: (e) => {
        e.preventDefault();
        const [name, template] = e.target.querySelectorAll('input');
        if (!name.value.trim() || !template.value.trim()) return;
        act('addFormat', { name: name.value.trim(), template: template.value });
        name.value = template.value = '';
      } }, h('input', { type: 'text', className: 'short', placeholder: 'Name', 'aria-label': 'Name', data: { key: 'format name' } }),
      h('input', { type: 'text', placeholder: 'Template', 'aria-label': 'Template', spellcheck: false, data: { key: 'format template' } }), h('button', { className: 'tile' }, 'Add')),
      hint(`Placeholders: ${placeholders}`)),
    ];
  }

  apps() {
    const { appFormats, formats, defaultFormat } = app.state;
    return [card('A format for each app', 'app', hint('When one of these apps is in front, colours are copied in its format.'),
      appFormats.map(([other, format]) => h('div', { className: 'row' }, h('span', { className: 'grow' }, other.name),
        h('select', { 'aria-label': `Format for ${other.name}`, data: { key: `app ${other.id}` }, onchange: (e) => act('setAppFormat', { app: other, format: e.target.value }) },
          formats.map((f) => h('option', { value: f.id, selected: f.id === format }, f.name))),
        iconButton(`Remove ${other.name}`, 'trash', () => act('setAppFormat', { app: other, format: null }), { className: 'small' }))),
      h('div', { className: 'row' }, button('Add App…', async () => {
        const other = await ask('choose_app');
        if (other && !appFormats.some(([a]) => a.id === other.id)) act('setAppFormat', { app: other, format: defaultFormat });
      }, {}, 'plus')))];
  }

  clipboard() {
    const { settings, clipLimit, knowsApps } = app.state;
    return [
      card('History', 'clipboard', switchRow('Keep what you copy', settings.clipboard, (on) => act('keepClips', { on })), this.shortcut('history', 'Shortcut')),
      card('How many to keep', 'number', choices('How many', Array.from({ length: 10 }, (_, i) => [(i + 1) * 10, String((i + 1) * 10)]), clipLimit, (limit) => act('limitClips', { limit }), 5),
        hint('Pinned items are never removed and don’t count. Choosing fewer removes the oldest.')),
      knowsApps && card('Never keep from', 'never', settings.excluded.map((other) => h('div', { className: 'row' }, h('span', { className: 'grow' }, other.name),
        iconButton(`Keep from ${other.name} again`, 'trash', () => act('exclude', { app: other, excluded: false }), { className: 'small' }))),
      h('div', { className: 'row' }, button('Add App…', async () => { const other = await ask('choose_app'); if (other) act('exclude', { app: other, excluded: true }); }, {}, 'plus'))),
    ].filter(Boolean);
  }

  shortcuts() {
    const rows = (...actions) => actions.map((action) => this.shortcut(action));
    return [card('Colour', 'palette', rows('pick', 'pickSeveral', 'board', 'contrast')), card('Clipboard', 'clipboard', rows('history')),
      card('Taboret', 'window', rows('cabinet', 'renamer')), hint('They work in every app. Click one, then press the keys: Esc cancels, × leaves it empty.')];
  }

  shortcut(action, label) {
    const { keys, refused, title } = app.state.shortcuts.find((s) => s.action === action);
    const isRecording = this.recording === action, problem = this.problems[action] ?? (refused ? 'Something else has these keys.' : null);
    return h('div', { className: 'stack tight' }, h('div', { className: 'row' }, h('span', { className: 'grow' }, label ?? title),
      h('button', { type: 'button', className: `keys-field ${isRecording ? 'recording' : ''}`, 'aria-label': `Shortcut for ${title}: ${keys ?? 'none'}`, title: 'Click, then press the keys. Esc cancels.',
        data: { key: `keys ${action}` }, onclick: () => (isRecording ? this.stop() : this.record(action)) }, isRecording ? 'Press the keys…' : keys?.replace('Super', 'Win') ?? 'Add shortcut'),
      iconButton(`Remove the shortcut for ${title}`, 'close', () => this.choose(action, null), { className: 'small', disabled: !keys })),
    problem && h('p', { className: 'problem' }, problem));
  }

  async record(action) {
    this.recording = action;
    this.problems = {};
    this.draw();
    await act('choosingKeys', { on: true });
  }

  stop() {
    if (!this.recording) return;
    this.recording = null;
    act('choosingKeys', { on: false });
    this.draw();
  }

  async choose(action, keys) {
    this.problems = {};
    try { await ask('set_shortcut', { action, keys }); } catch (reason) { this.problems[action] = reason; }
    this.stop();
    this.draw();
  }

  key(event) {
    if (!this.recording) return;
    event.preventDefault();
    event.stopPropagation();
    if (event.key === 'Escape') { this.stop(); return; }
    const read = shortcutFrom(event);
    if (read?.problem) { this.problems = { [this.recording]: read.problem }; this.draw(); }
    if (read?.keys) this.choose(this.recording, read.keys);
  }
}
