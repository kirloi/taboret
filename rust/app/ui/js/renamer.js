// The renamer drawer.

import { act, app, ask } from './app.js';
import { button, choices, h, icon, iconButton, redraw } from './dom.js';

const red = (text) => h('b', {}, text);
/** Each mode drawn as what it does to a name. The part that changes is red. */
const MODES = [
  ['find', 'Find & Replace', () => ['a', red('→b')]], ['sequence', 'Sequence', () => ['0', red('1')]], ['compose', 'Compose', () => [red('{ }')]],
  ['prefix', 'Add Prefix', () => [red('+'), 'ab']], ['suffix', 'Add Suffix', () => ['ab', red('+')]], ['insert', 'Insert', () => ['a', red('+'), 'b']],
  ['remove', 'Remove', () => ['a', h('b', {}, h('s', {}, 'b')), 'c']], ['letters', 'Change Case', () => ['A', red('a')]], ['ext', 'Set Extension', () => ['a', red('.b')]],
  ['advanced', 'Advanced', () => [red('•••')]],
];
const CASES = [['keep', 'Keep'], ['lower', 'lowercase'], ['upper', 'UPPERCASE'], ['title', 'Title Case'], ['web', 'web-friendly']];

export class RenamerDrawer {
  constructor() {
    this.element = h('div', { className: 'body renamer' });
    this.accessory = h('div');
  }

  set(change) {
    // Ours at once, so that typing fast never sends an older rule.
    this.rule = { ...this.rule, ...change };
    act('setRule', { rule: this.rule });
  }

  field(key, placeholder, more = {}) {
    return h('input', { type: 'text', value: this.rule[key], placeholder, 'aria-label': placeholder, spellcheck: false, data: { key: `rule ${key}` }, oninput: (e) => this.set({ [key]: e.target.value }), ...more });
  }

  number(key, title, min, max) {
    return h('label', { className: 'stepper' }, title, h('input', { type: 'number', min, max, value: this.rule[key], data: { key: `rule ${key}` },
      onchange: (e) => this.set({ [key]: Math.min(Math.max(Math.round(Number(e.target.value)) || min, min), max) }) }));
  }

  options() {
    const find = () => h('div', { className: 'row' }, this.field('find', 'Find'), icon('right'), this.field('replace', 'Replace with'),
      h('button', { type: 'button', className: 'choice narrow', role: 'switch', 'aria-checked': String(this.rule.usesRegex), 'aria-label': 'Regular expression', title: 'Find with a regular expression',
        data: { key: 'regex' }, onclick: () => this.set({ usesRegex: !this.rule.usesRegex }) }, '.*'));
    const numbers = () => [this.number('start', 'From', 0, 99999), this.number('digits', 'Digits', 1, 6)];
    const compose = () => [h('div', { className: 'row' },
      this.field('pattern', 'Name pattern', { title: '{name} is the name, {n} the number and {date} the day the file was last changed' }),
      ['{name}', '{n}', '{date}'].map((part) => button(part, () => this.set({ pattern: this.rule.pattern + part }), { title: `Add ${part} to the pattern` }))),
    this.rule.pattern.includes('{n}') && h('div', { className: 'row end' }, numbers())];
    const letters = () => choices('Case', CASES, this.rule.letters, (value) => this.set({ letters: value }));
    const side = () => choices('Count from', [[false, 'From start'], [true, 'From end']], this.rule.fromEnd, (value) => this.set({ fromEnd: value }));
    return {
      find,
      sequence: () => h('div', { className: 'row' }, this.field('text', 'Name before the number'), numbers()),
      compose,
      prefix: () => this.field('text', 'Text before the name'),
      suffix: () => this.field('text', 'Text after the name'),
      insert: () => h('div', { className: 'row' }, this.field('text', 'Text to insert'), this.number('position', 'After', 0, 255), side()),
      remove: () => h('div', { className: 'row' }, this.number('count', 'Remove', 1, 255), this.number('position', 'after', 0, 255), h('span', { className: 'gap' }), side()),
      letters,
      ext: () => this.field('newExtension', 'New extension, such as png'),
      advanced: () => [find(), letters(), compose()],
    }[this.rule.mode]();
  }

  draw() {
    const { rename } = app.state;
    this.rule = rename.rule;
    const first = rename.files.find((f) => f.changes) ?? rename.files[0];
    const old = first?.old ?? 'Holiday photo.jpg', name = first?.new ?? rename.example;
    const choose = () => ask('choose_files', { kind: 'toRename' });
    redraw(this.element,
      h('div', { className: 'hero low' }, h('div', { className: 'say' },
        h('p', { className: 'quiet cut' }, !first && h('strong', {}, 'Example '), old === name ? old : h('s', {}, old)),
        h('p', { className: `large cut ${first?.problem ? 'red' : ''}` }, name))),
      h('div', { className: 'pad stack fill' },
        h('div', { className: 'modes', role: 'radiogroup', 'aria-label': 'Mode' }, MODES.map(([mode, title, sign]) => h('button', { type: 'button', role: 'radio', className: 'mode',
          'aria-checked': String(this.rule.mode === mode), data: { key: `mode ${mode}` }, onclick: () => this.set({ mode }) }, h('span', { 'aria-hidden': 'true' }, sign()), h('small', {}, title)))),
        h('div', { className: 'stack options' }, this.options()),
        rename.files.length
          ? h('div', { className: 'scroll files', data: { scroll: 'files' } }, rename.files.map((f) => h('div', { className: `file ${f.problem ? 'red' : ''}` },
            h('span', { className: 'about' }, h(f.changes ? 'strong' : 'span', {}, f.new), h('small', {}, f.problem ?? (f.changes ? f.old : 'No change'))),
            iconButton('Leave this file out', 'close', () => act('leaveOut', { path: f.path }), { className: 'small on-hover', key: `leave ${f.path}` }))))
          : h('button', { type: 'button', className: 'drop', data: { key: 'drop' }, onclick: choose }, h('strong', {}, 'Drop files here'),
            h('span', {}, 'or click to choose. You see every new name first, and you can undo it.')),
        (rename.files.length > 0 || rename.canUndo) && h('div', { className: 'row' },
          rename.files.length > 0 && [button('Add…', choose), button('Clear', () => act('clearFiles'))],
          rename.canUndo && button('Undo the Last Rename', () => act('undoRename')),
          h('span', { className: 'gap' }),
          rename.message && !rename.changes && h('small', {}, rename.message),
          rename.files.length > 0 && button(rename.changes ? `Rename ${rename.changes}` : 'Rename', () => act('rename'), { className: 'main', key: 'rename', disabled: !rename.canRun }))));
  }
}
