// The clipboard drawer.

import { act, app, ask, picture } from './app.js';
import { button, choices, h, icon, iconButton, openMenu, redraw } from './dom.js';
import { ago } from './format.js';

const KINDS = [[null, 'All'], ['text', 'Text'], ['link', 'Links'], ['image', 'Images'], ['colour', 'Colours'], ['files', 'Files']];
const SYMBOLS = { text: 'text', link: 'link', colour: 'palette', image: 'picture', files: 'file' };

export class ClipboardDrawer {
  constructor() {
    this.element = h('div', { className: 'body clipboard', onkeydown: (e) => this.key(e) });
    this.accessory = h('div', { className: 'row' });
    this.query = '';
    this.kind = null;
    this.selected = 0;
    this.found = [];
    this.previewed = null;
    this.isClearing = false;
  }

  async load() {
    this.found = await ask('clips', { query: this.query, kind: this.kind });
    this.selected = Math.min(this.selected, Math.max(this.found.length - 1, 0));
    this.draw();
  }

  focus() { this.element.querySelector('input')?.focus(); }

  draw() {
    const { settings, unpinned } = app.state;
    redraw(this.accessory, ...(!settings.clipboard ? [] : this.isClearing
      ? [h('small', {}, 'Clear all but pinned?'), button('Clear', () => { this.isClearing = false; act('clearClips'); }, { className: 'red' }),
        button('Cancel', () => { this.isClearing = false; this.draw(); })]
      : [button('Clear…', () => { this.isClearing = true; this.draw(); }, { disabled: !unpinned })]));
    if (!settings.clipboard) {
      redraw(this.element, h('div', { className: 'welcome' }, icon('clipboard'), h('h3', {}, 'Keep what you copy'),
        h('p', {}, 'It stays on this computer, readable only by you. What password managers mark as secret is never kept.'),
        button('Start Keeping History', async () => { await act('keepClips', { on: true }); this.load(); }, { className: 'main' })));
      return;
    }
    const isAll = !this.query && !this.kind;
    redraw(this.element,
      h('input', { type: 'text', className: 'search', placeholder: 'Search', 'aria-label': 'Search the clipboard history', value: this.query, spellcheck: false, data: { key: 'search' },
        oninput: (e) => { this.query = e.target.value; this.selected = 0; this.load(); } }),
      choices('Kind', KINDS, this.kind, (kind) => { this.kind = kind; this.selected = 0; this.load(); }),
      this.found.length
        ? h('div', { className: 'scroll clips', data: { scroll: 'clips' } }, this.found.map((clip, i) => this.row(clip, i)))
        : h('div', { className: 'welcome' }, icon('clipboard'), h('h3', {}, isAll ? 'Nothing copied yet' : 'No matches')),
      h('p', { className: 'keys' }, 'Space preview · Enter copy · Alt+Enter plain · Ctrl+P pin · Ctrl+1–9'),
      this.previewed && this.preview());
  }

  row(clip, i) {
    return h('div', { className: `clip ${clip.kind}`, 'aria-selected': String(i === this.selected), oncontextmenu: (e) => openMenu(e, this.menu(clip)) },
      h('button', { type: 'button', className: 'clip-main', data: { key: `clip ${clip.id}` }, onclick: () => this.use(clip) },
        clip.colour ? h('span', { className: 'thumb', css: { background: `#${clip.colour.hex}` } })
          : clip.kind === 'image' ? h('img', { className: 'thumb', src: picture(clip.id, 'small'), alt: '', width: 80, height: 52 })
            : h('span', { className: 'thumb' }, icon(SYMBOLS[clip.kind])),
        h('span', { className: 'about' }, h('span', {}, clip.title), h('small', {}, [clip.app, ago(clip.age), clip.pinned && 'pinned'].filter(Boolean).join(' · ')))),
      iconButton('Preview (Space)', 'eye', () => this.look(i), { className: 'small on-hover', key: `preview ${clip.id}` }),
      iconButton(clip.pinned ? 'Unpin' : 'Pin', clip.pinned ? 'pinned' : 'pin', () => act('pinClip', { clip: clip.id }), { className: `small ${clip.pinned ? '' : 'on-hover'}`, key: `pin ${clip.id}` }),
      h('small', { className: 'number' }, i < 9 ? `Ctrl+${i + 1}` : ''));
  }

  menu(clip) {
    const own = { clip: clip.id };
    return [
      { title: 'Copy', act: () => this.use(clip) },
      { title: 'Copy as Plain Text', act: () => this.use(clip, true) },
      { title: 'Preview', act: () => this.look(this.found.indexOf(clip)) },
      clip.kind === 'image' && { title: 'Make a Palette from It', act: () => act('paletteFromClip', own) },
      clip.kind === 'link' && { title: 'Open in Browser', act: () => act('openLink', own) },
      { title: clip.pinned ? 'Unpin' : 'Pin', act: () => act('pinClip', own) },
      null,
      { title: 'Delete', act: () => act('deleteClip', own) },
    ];
  }

  async look(i) {
    const clip = this.found[i];
    if (!clip) return;
    this.selected = i;
    const text = clip.kind === 'image' ? null : await ask('clip_text', { clip: clip.id });
    this.previewed = { clip, text };
    this.draw();
    this.focus();
  }

  close() { this.previewed = null; this.draw(); this.focus(); }

  preview() {
    const { clip, text } = this.previewed;
    return h('div', { className: 'preview' },
      clip.kind === 'image' ? h('div', { className: 'paper' }, h('img', { src: picture(clip.id, 'large'), alt: clip.title })) : h('pre', { className: 'paper' }, text ?? ''),
      h('div', { className: 'row' }, h('small', { className: 'grow' }, [clip.kind === 'image' && clip.title, clip.app].filter(Boolean).join(' · ')),
        clip.kind === 'image' && button('Make a Palette', () => { this.close(); act('paletteFromClip', { clip: clip.id }); }),
        button('Copy', () => this.use(clip), { key: 'copy preview' }), button('Close', () => this.close())));
  }

  async use(clip, plain = false) {
    this.previewed = null;
    this.selected = 0;
    await ask('use_clip', { clip: clip.id, plain });
  }

  key(event) {
    if (!app.state.settings.clipboard) return;
    const isSearching = event.target.matches('.search'), clip = this.found[this.selected];
    const does = () => event.preventDefault();
    if (event.ctrlKey && /^Digit[1-9]$/.test(event.code)) {
      does();
      const wanted = this.found[Number(event.code.slice(5)) - 1];
      if (wanted) this.use(wanted);
    } else if (event.ctrlKey && event.code === 'KeyP') {
      does();
      if (clip) act('pinClip', { clip: clip.id });
    } else if (event.key === 'Escape' && this.previewed) {
      does();
      event.stopPropagation();
      this.close();
    } else if (!isSearching) {
      // The rest is for the search field. A button does what buttons do.
    } else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      does();
      if (!clip) return;
      this.selected = Math.min(Math.max(this.selected + (event.key === 'ArrowDown' ? 1 : -1), 0), this.found.length - 1);
      // The arrows walk through the previews too.
      if (this.previewed) this.look(this.selected);
      else this.draw();
      this.element.querySelector('[aria-selected="true"]')?.scrollIntoView({ block: 'nearest' });
    } else if (event.key === ' ' && (!this.query || this.previewed)) {
      // While searching, a space is a space.
      does();
      if (this.previewed) this.close();
      else this.look(this.selected);
    } else if (event.key === 'Enter' && clip) {
      does();
      this.use(clip, event.altKey);
    }
  }
}
