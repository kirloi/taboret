// The colour drawer: palettes, the board, and contrast.

import { act, app, ask } from './app.js';
import { button, choices, h, icon, iconButton, latest, openMenu, redraw, strip } from './dom.js';
import { firstFormats, inkOn } from './format.js';

const css = (c) => `#${c.hex}`;
const hexed = (hex) => ({ red: parseInt(hex.slice(0, 2), 16) / 255, green: parseInt(hex.slice(2, 4), 16) / 255, blue: parseInt(hex.slice(4), 16) / 255, hex });
const FILES = [['ase', 'Adobe Swatch Exchange'], ['gpl', 'GIMP Palette'], ['json', 'JSON'], ['css', 'CSS Variables'], ['scss', 'SCSS Variables']];
const PARTS = [['Hue', 'hue', 360], ['Saturation', 'saturation', 100], ['Lightness', 'lightness', 100]];

export class ColourDrawer {
  constructor() {
    this.element = h('div', { className: 'body colour' });
    this.accessory = h('div', { className: 'row' });
    this.tool = 'palettes';
    this.open = null;
    this.chosen = null;
    this.sort = 'manual';
    this.isEditing = false;
    this.isDeleting = false;
    this.allFormats = localStorage.getItem('allFormats') === 'true';
    this.boardValue = { hue: 12, saturation: 0.96, lightness: 0.58 };
    this.text = hexed('1D1D1F');
    this.background = hexed('FFFFFF');
    this.pairValues = {};
    this.askBoard = latest((moved) => ask('board', { value: this.boardValue, moved: moved ?? null }), (board) => {
      this.boardNow = board;
      this.boardValue = board.value;
      this.draw();
    });
    this.askPair = latest(() => this.loadPair(), (pair) => { this.pair = pair; this.draw(); });
  }

  show(tool) {
    this.tool = tool;
    if (tool === 'board') this.askBoard();
    if (tool === 'contrast') this.askPair();
    this.draw();
  }

  openSet(id) {
    this.tool = 'palettes';
    this.open = id;
    this.sort = 'manual';
    this.isEditing = this.isDeleting = false;
    this.chosen = this.swatches(id)[0]?.colour ?? null;
    this.draw();
    // Opened low in the list, most of it would be out of sight.
    this.element.querySelector('.set[data-open="true"]')?.scrollIntoView({ block: 'nearest' });
  }

  picked(colour) { this.chosen = colour; this.draw(); }

  swatches(id = this.open) {
    return id === 'history' ? app.state.history : app.state.palettes.find((p) => p.id === id)?.swatches ?? [];
  }

  async pick(into, use) {
    const colour = await ask('pick', { into });
    if (colour) { use(colour); this.draw(); }
    return colour;
  }

  async pickSeveral(into) {
    while (await this.pick(into, (c) => { this.chosen = c; }));
  }

  draw() {
    const views = [['palettes', 'Palettes', 'swatches'], ['board', 'Colour board', 'palette'], ['contrast', 'Contrast', 'contrast']];
    redraw(this.accessory, ...views.map(([tool, title, symbol]) => iconButton(title, symbol, () => this.show(tool), { on: this.tool === tool })),
      h('select', { 'aria-label': 'Copy colours as', title: 'The format colours are copied in. Apps with a format of their own keep theirs.', data: { key: 'format' },
        onchange: (e) => act('setFormat', { format: e.target.value }) },
      app.state.formats.map((f) => h('option', { value: f.id, selected: f.id === app.state.defaultFormat }, f.name))));
    const view = { palettes: () => this.palettes(), board: () => this.board(), contrast: () => this.contrast() }[this.tool];
    redraw(this.element, ...view());
    const hero = this.element.querySelector('.hero');
    const drawer = this.element.closest('.drawer');
    if (drawer && hero) {
      drawer.dataset.ink = hero.dataset.ink ?? '';
      drawer.style.setProperty('--hero', hero.style.getPropertyValue('--hero') || 'var(--hero-plain)');
    }
  }

  /** The top of all three views: always the same size, with the same buttons in the same places. */
  banner(colour, words, { text, pick } = {}) {
    const ink = colour && inkOn(colour);
    const writable = app.state.palettes.filter((p) => !p.locked);
    return h('div', { className: 'hero', data: ink ? { ink } : {}, css: colour ? { '--hero': css(colour) } : {} },
      h('div', { className: 'say', css: text ? { color: css(text) } : {} },
        colour
          ? [h('p', { className: 'huge', title: words?.meaning ?? '' }, h('strong', {}, words?.grade ?? ''), ` ${words?.ratio ?? ''}`),
            h('p', { className: 'code' }, text ? `${css(text)} on ${css(colour)}` : css(colour))]
          : [h('p', { className: 'huge' }, h('strong', {}, 'No colour yet')), h('p', {}, 'Pick one from the screen.')]),
      iconButton('Copy', 'copy', async () => { await act('remember', { colour }); act('copy', { colour }); }, { disabled: !colour, className: 'big' }),
      iconButton(text ? 'Pick the background' : 'Pick from the screen', 'dropper', pick, { className: 'big' }),
      iconButton('Add to a palette', 'plus', (e) => openMenu(e, [
        ...writable.map((p) => ({ title: p.name || 'Untitled', act: () => act('addTo', { palette: p.id, colour }) })),
        writable.length > 0 && null,
        { title: 'New Palette', act: () => act('addPalette', { name: 'New palette', colours: [colour] }) },
      ]), { disabled: !colour, className: 'big' }));
  }

  // Palettes.

  palettes() {
    const { state } = app;
    const colour = this.chosen ?? state.history[0]?.colour ?? state.palettes.find((p) => p.swatches.length)?.swatches[0].colour ?? null;
    if (colour && this.words?.hex !== colour.hex) {
      this.words = { hex: colour.hex };
      // Black or white on it: the board already answers that.
      Promise.all([ask('board', { value: this.boardValue, moved: { colour } }), ask('formatted', { colour })]).then(([board, formats]) => {
        if (this.words.hex !== colour.hex) return;
        this.words = { hex: colour.hex, ...board.banner, formats };
        this.draw();
      });
    }
    return [
      this.banner(colour, this.words, { pick: () => this.pick('hand', (c) => { this.chosen = c; }) }),
      h('div', { className: 'scroll', data: { scroll: 'sets' } },
        this.set('history', 'History', state.history),
        state.palettes.map((p) => this.set(p.id, p.name, p.swatches, p)),
        h('div', { className: 'row foot' },
          button('New Palette', () => act('addPalette', { name: 'New palette', colours: [] }), {}, 'plus'),
          button('From a Picture', () => ask('choose_files', { kind: 'pictures' }), { title: 'Make a palette from a picture’s colours' }, 'picture'),
          h('span', { className: 'gap' }),
          button('Import…', () => ask('choose_files', { kind: 'palettes' })))),
    ];
  }

  set(id, title, swatches, palette) {
    const isOpen = this.open === id;
    return h('section', { className: 'set', data: { open: isOpen } },
      h('button', { type: 'button', className: 'set-top', 'aria-expanded': String(isOpen), data: { key: `set ${id}` }, onclick: () => this.openSet(isOpen ? null : id) },
        h('span', { className: 'row' }, h('span', { className: 'name' }, title || 'Untitled'),
          palette?.locked && icon('lock'),
          palette && app.state.activePalette === id && h('span', { className: 'red', title: 'Picked colours go here' }, icon('dropper')),
          h('span', { className: 'gap' }), isOpen && h('small', {}, `${swatches.length} ${swatches.length === 1 ? 'colour' : 'colours'}`)),
        strip(swatches.slice(0, palette ? undefined : 24).map((s) => s.colour))),
      isOpen && this.unfolded(id, swatches, palette));
  }

  unfolded(id, all, palette) {
    const swatches = this.sort !== 'manual' && palette && this.sorted?.length ? this.sorted.map((s) => all.find((a) => a.id === s.id)).filter(Boolean) : all;
    const chosen = swatches.find((s) => s.colour.hex === this.chosen?.hex);
    const isLocked = palette?.locked;
    return [
      h('div', { className: 'dots' }, swatches.map((s) => h('button', {
        type: 'button', className: 'dot', title: `${s.name}, copy`, 'aria-label': `Copy ${s.name}, ${css(s.colour)}`, 'aria-pressed': String(s === chosen),
        css: { '--colour': css(s.colour) }, data: { key: `swatch ${s.id}` },
        onclick: () => { this.chosen = s.colour; act('copy', { colour: s.colour }); this.draw(); },
        oncontextmenu: (e) => openMenu(e, this.swatchMenu(s, palette)),
      }))),
      chosen && this.detail(chosen, palette),
      this.isEditing && palette && !isLocked && this.editor(palette),
      this.isDeleting && palette && h('div', { className: 'row' }, h('span', { className: 'grow' }, `Delete “${palette.name}” and its ${all.length} colours?`),
        button('Delete', () => { this.openSet(null); act('deletePalette', { palette: id }); }, { className: 'on-tile red' }),
        button('Cancel', () => { this.isDeleting = false; this.draw(); }, { className: 'on-tile' })),
      h('div', { className: 'row' }, palette
        ? [button('Pick into Palette', () => this.pickSeveral({ palette: id }), { className: 'on-tile', disabled: isLocked, title: 'Picks until you press Esc' }),
          h('span', { className: 'gap' }),
          button('Export', (e) => openMenu(e, FILES.map(([kind, title]) => ({ title, act: () => ask('export', { palette: id, kind }) }))), { className: 'on-tile', disabled: !all.length }),
          iconButton('More', 'more', (e) => openMenu(e, this.paletteMenu(palette)))]
        : [button('Pick Several', () => this.pickSeveral('hand'), { className: 'on-tile', title: 'Picks until you press Esc' }), h('span', { className: 'gap' }),
          button('Clear History', () => { this.chosen = null; act('clearHistory'); }, { className: 'on-tile red', disabled: !all.length })]),
    ];
  }

  swatchMenu(swatch, palette) {
    const { colour } = swatch, own = palette && !palette.locked, others = app.state.palettes.filter((p) => !p.locked && p !== palette);
    const move = (by) => act('moveSwatch', { palette: palette.id, swatch: swatch.id, by });
    return [
      { title: 'Open on the Board', act: () => { this.show('board'); this.askBoard({ colour }); } },
      { title: 'Use as Text in Contrast', act: () => { this.text = colour; this.show('contrast'); } },
      { title: 'Use as Background in Contrast', act: () => { this.background = colour; this.show('contrast'); } },
      others.length > 0 && null,
      ...others.map((p) => ({ title: `Add to ${p.name || 'Untitled'}`, act: () => act('addTo', { palette: p.id, colour }) })),
      null,
      own && this.sort === 'manual' && { title: 'Move Left', act: () => move(-1) },
      own && this.sort === 'manual' && { title: 'Move Right', act: () => move(1) },
      own && { title: 'Remove', act: () => act('removeFrom', { palette: palette.id, swatch: swatch.id }) },
      !palette && { title: 'Remove from History', act: () => act('forget', { colour }) },
      palette?.locked && { title: 'Unlock the Palette to Edit It', act: () => act('lockPalette', { palette: palette.id, locked: false }) },
    ];
  }

  paletteMenu(palette) {
    const { id, locked } = palette, isActive = app.state.activePalette === id;
    const sort = async (kind) => {
      this.sort = kind;
      this.sorted = kind === 'manual' ? null : await ask('sorted', { palette: id, sort: kind });
      this.draw();
    };
    return [
      { title: this.isEditing ? 'Done Editing' : 'Edit…', disabled: locked, act: () => { this.isEditing = !this.isEditing; this.draw(); } },
      { title: isActive ? 'Stop Sending Picks Here' : 'Send Picks Here', act: () => act('sendPicksTo', { palette: isActive ? null : id }) },
      { title: locked ? 'Unlock' : 'Lock', act: () => act('lockPalette', { palette: id, locked: !locked }) },
      null,
      ...[['manual', 'Your Order'], ['hue', 'By Hue'], ['lightness', 'By Lightness'], ['name', 'By Name']].map(([kind, title]) => ({ title, on: this.sort === kind, act: () => sort(kind) })),
      null,
      { title: 'Move Up', act: () => act('movePalette', { palette: id, by: -1 }) },
      { title: 'Move Down', act: () => act('movePalette', { palette: id, by: 1 }) },
      { title: 'Duplicate', act: () => act('duplicatePalette', { palette: id }) },
      { title: 'Delete…', disabled: locked, act: () => { this.isDeleting = true; this.draw(); } },
    ];
  }

  detail(swatch, palette) {
    const { formats, defaultFormat } = app.state, values = this.words?.hex === swatch.colour.hex ? this.words.formats ?? [] : [];
    const shown = this.allFormats ? formats.map((_, i) => i) : firstFormats(formats, defaultFormat);
    return h('div', { className: 'detail' },
      h('div', { className: 'row' },
        palette && !palette.locked
          ? h('input', { type: 'text', className: 'bare', value: swatch.name, 'aria-label': 'Colour name', data: { key: `name ${swatch.id}` },
            onchange: (e) => act('nameSwatch', { palette: palette.id, swatch: swatch.id, name: e.target.value }) })
          : h('strong', { className: 'grow' }, swatch.name),
        h('span', { className: 'code' }, css(swatch.colour))),
      shown.map((i) => h('button', { type: 'button', className: 'line', title: `Copy ${values[i] ?? ''}`, data: { key: `format ${formats[i].id}` },
        onclick: () => act('copy', { colour: swatch.colour, format: formats[i].id }) }, h('span', {}, formats[i].name), h('span', { className: 'code' }, values[i] ?? ''))),
      button(this.allFormats ? 'Fewer Formats' : 'All Formats', () => {
        this.allFormats = !this.allFormats;
        localStorage.setItem('allFormats', this.allFormats);
        this.draw();
      }, { key: 'formats' }));
  }

  editor(palette) {
    const id = palette.id;
    const add = async (input) => {
      const [, hex] = input.value.trim().match(/^#?([0-9a-f]{3}|[0-9a-f]{6})$/i) ?? [];
      if (!hex) return;
      const colour = hexed((hex.length === 3 ? hex.replace(/./g, '$&$&') : hex).toUpperCase());
      input.value = '';
      this.chosen = colour;
      await act('addTo', { palette: id, colour });
    };
    return h('div', { className: 'stack' },
      h('input', { type: 'text', value: palette.name, placeholder: 'Palette name', 'aria-label': 'Palette name', data: { key: 'palette name' }, onchange: (e) => act('namePalette', { palette: id, name: e.target.value }) }),
      h('input', { type: 'text', value: palette.notes, placeholder: 'Description', 'aria-label': 'Description', data: { key: 'palette notes' }, onchange: (e) => act('describePalette', { palette: id, notes: e.target.value }) }),
      h('form', { className: 'row', onsubmit: (e) => { e.preventDefault(); add(e.target.querySelector('input')); } },
        h('input', { type: 'text', placeholder: 'Hex colour', 'aria-label': 'Hex colour', spellcheck: false, data: { key: 'palette hex' } }),
        h('button', { className: 'tile on-tile' }, 'Add')));
  }

  // The board.

  sliders(name, board, move) {
    return PARTS.map(([part, key, top], i) => {
      const value = board.value[key] * (key === 'hue' ? 1 : 100);
      const change = (typed) => {
        const number = Number(typed);
        if (Number.isFinite(number)) move({ ...board.value, [key]: Math.min(Math.max(number, 0), top) / (key === 'hue' ? 1 : 100) });
      };
      return { part, slider: h('input', { type: 'range', min: 0, max: top, step: key === 'hue' ? 1 : 0.5, value, 'aria-label': `${name} ${part}`.trim(), data: { key: `${name} ${part}` },
        css: { '--track': `linear-gradient(to right, ${board.stops[i].map((c) => `#${c}`).join()})`, '--colour': css(board.colour) }, oninput: (e) => change(e.target.value) }),
      number: () => h('input', { type: 'text', inputMode: 'numeric', className: 'number', value: Math.round(value), 'aria-label': `${part} value`, data: { key: `${part} value` }, onchange: (e) => change(e.target.value) }) };
    });
  }

  board() {
    const board = this.boardNow;
    if (!board) return [this.banner(null, null, {})];
    const move = (value) => { this.boardValue = value; this.askBoard(); };
    const drag = (e) => {
      if (e.type === 'pointerdown') this.square = e.currentTarget.getBoundingClientRect();
      if (!(e.buttons & 1) || !this.square) return;
      e.preventDefault();
      const { left, top, width, height } = this.square;
      this.askBoard({ square: { across: (e.clientX - left) / width, up: 1 - (e.clientY - top) / height } });
      if (e.type === 'pointerdown') {
        // On the window, because the square is drawn again while it is dragged.
        const end = () => { this.square = null; window.removeEventListener('pointermove', drag); };
        window.addEventListener('pointermove', drag);
        window.addEventListener('pointerup', end, { once: true });
      }
    };
    const [across, up] = board.square;
    return [
      this.banner(board.colour, board.banner, { pick: () => this.pick('window', (colour) => this.askBoard({ colour })) }),
      h('div', { className: 'scroll pad stack' },
        // The sliders under it do the same, one value at a time, for the keyboard.
        h('div', { className: 'square', 'aria-hidden': 'true', onpointerdown: drag, css: { '--pure': `hsl(${board.value.hue} 100% 50%)` } },
          h('i', { css: { left: `clamp(10px, ${across * 100}%, calc(100% - 10px))`, top: `clamp(10px, ${(1 - up) * 100}%, calc(100% - 10px))`, background: css(board.colour) } })),
        h('div', { className: 'sliders' }, this.sliders('', board, move).map(({ part, slider, number }) => [h('span', { 'aria-hidden': 'true' }, part[0]), slider, number()])),
        h('div', { className: 'values' }, board.fields.map(([field, text]) => h('div', { className: 'value' }, h('label', {}, field,
          h('input', { type: 'text', value: text, spellcheck: false, data: { key: `field ${field}` }, onchange: (e) => this.askBoard({ typed: { field, text: e.target.value } }) })),
        iconButton(`Copy ${field}`, 'copy', () => act('copyText', { text }), { className: 'small' }))),
        button('Save Shades', () => act('addShades', { colour: board.colour }), { title: 'Make a palette of the shades below' })),
        h('div', { className: 'strip tall' }, board.shades.map(({ colour }) => h('button', { type: 'button', title: `Copy ${css(colour)}`, 'aria-label': `Copy ${css(colour)}`,
          css: { background: css(colour) }, onclick: () => act('copy', { colour }) })))),
    ];
  }

  // Contrast.

  /** Each colour with its sliders, which remember the hue that greys forget. */
  async loadPair() {
    const load = async (name) => {
      const colour = this[name], old = this.pairValues[name];
      const value = old?.value ?? this.boardValue;
      return ask('board', { value, moved: old?.colour.hex === colour.hex ? null : { colour } });
    };
    const [text, background, pair] = await Promise.all([load('text'), load('background'), ask('contrast', { foreground: this.text, background: this.background })]);
    this.pairValues = { text, background };
    return pair;
  }

  setPair(name, colour) { this[name] = colour; this.askPair(); }

  contrast() {
    const { pair } = this;
    if (!pair) return [this.banner(this.background, null, { text: this.text })];
    const column = (name, title, fixed) => {
      const board = this.pairValues[name];
      const move = async (value) => {
        const next = await ask('board', { value, moved: null });
        this.pairValues[name] = next;
        this.setPair(name, next.colour);
      };
      return h('div', { className: 'stack' },
        h('div', { className: 'row' }, h('span', { className: 'dot still', css: { '--colour': css(this[name]) } }),
          h('span', { className: 'with-button' },
            h('input', { type: 'text', value: css(this[name]), spellcheck: false, 'aria-label': `${title} colour`, data: { key: `${name} hex` },
              onchange: async (e) => this.setPair(name, (await ask('board', { value: board.value, moved: { typed: { field: 'HEX', text: e.target.value } } })).colour) }),
            iconButton(`Pick ${title}`, 'dropper', () => this.pick('window', (c) => this.setPair(name, c)), { className: 'small' })),
          button('Fix', () => this.setPair(name, fixed), { key: `fix ${name}`, disabled: !fixed, title: fixed ? `Change it to ${css(fixed)}, which reaches ${pair.goal}` : 'Nothing to fix here' })),
        this.sliders(title, board, move).map((s) => s.slider));
    };
    return [
      this.banner(this.background, pair.banner, { text: this.text, pick: () => this.pick('window', (c) => this.setPair('background', c)) }),
      h('div', { className: 'scroll pad stack loose' },
        h('p', { className: 'quiet' }, pair.banner.meaning),
        h('div', { className: 'pair' }, column('text', 'Text', pair.fixedText),
          iconButton('Swap', 'swap', () => { [this.text, this.background] = [this.background, this.text]; this.askPair(); }),
          column('background', 'Background', pair.fixedBackground)),
        h('div', { className: 'stack' }, h('h3', {}, 'How others see it'),
          h('div', { className: 'seen' }, pair.seen.map((s) => h('div', { title: `${s.ratio} : 1`, css: { color: `#${s.text}`, background: `#${s.background}` } },
            h('strong', {}, 'Aa'), h('span', {}, s.name)))))),
    ];
  }
}
