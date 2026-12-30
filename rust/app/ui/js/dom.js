/** Makes an element. Text goes in as text, never as HTML: names come from outside. */
export function h(tag, props = {}, ...children) {
  const element = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (value === undefined || value === null || value === false) continue;
    if (key === 'data') Object.assign(element.dataset, value);
    else if (key === 'css') for (const [name, v] of Object.entries(value)) element.style.setProperty(name, v);
    else if (key.startsWith('on')) element.addEventListener(key.slice(2), value);
    else if (key in element && key !== 'list') element[key] = value;
    else element.setAttribute(key, value === true ? '' : value);
  }
  element.append(...children.flat(Infinity).filter((child) => child !== null && child !== undefined && child !== false));
  return element;
}

export function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  const use = document.createElementNS('http://www.w3.org/2000/svg', 'use');
  svg.setAttribute('class', 'icon');
  svg.setAttribute('aria-hidden', 'true');
  use.setAttribute('href', `icons.svg#${name}`);
  svg.append(use);
  return svg;
}

/** Draws a part again without taking the focus, or what is half typed, away from the user.
 *  What can hold the focus says who it is with `data: { key }`. */
export function redraw(place, ...children) {
  const active = place.contains(document.activeElement) ? document.activeElement : null;
  const key = active?.dataset.key;
  const isText = active?.matches('input:not([type="range"]), textarea');
  const typed = isText && { value: active.value, start: active.selectionStart, end: active.selectionEnd };
  const scrolled = [...place.querySelectorAll('[data-scroll]')].map((e) => [e.dataset.scroll, e.scrollTop]);
  place.replaceChildren(...children.flat(Infinity).filter(Boolean));
  for (const [name, top] of scrolled) {
    const element = place.querySelector(`[data-scroll="${CSS.escape(name)}"]`);
    if (element) element.scrollTop = top;
  }
  const next = key && place.querySelector(`[data-key="${CSS.escape(key)}"]`);
  if (!next) return;
  next.focus({ preventScroll: true });
  if (typed) {
    next.value = typed.value;
    next.setSelectionRange(typed.start, typed.end);
  }
}

export function iconButton(title, symbol, onclick, more = {}) {
  const { on, className = '', key = title, ...props } = more;
  return h('button', { type: 'button', className: `round ${className}`, title, 'aria-label': title,
    'aria-pressed': on === undefined ? undefined : String(on), data: { key }, onclick, ...props }, icon(symbol));
}

export function button(title, onclick, props = {}, symbol) {
  const { className = '', key = title, ...rest } = props;
  return h('button', { type: 'button', className: `tile ${className}`, data: { key }, onclick, ...rest }, symbol && icon(symbol), title);
}

/** Every option in view, one click each. */
export function choices(label, options, current, choose, columns = options.length, className = '') {
  return h('div', { className: `choices ${className}`, role: 'radiogroup', 'aria-label': label, css: { '--columns': columns } },
    options.map(([value, title]) => h('button', { type: 'button', className: 'choice', role: 'radio', 'aria-checked': String(value === current),
      data: { key: `${label} ${value}` }, onclick: () => choose(value) }, title)));
}

export function switchRow(title, isOn, change) {
  return h('label', { className: 'switch' }, h('span', {}, title),
    h('input', { type: 'checkbox', role: 'switch', checked: isOn, data: { key: title }, onchange: (e) => change(e.target.checked) }));
}

export function card(title, symbol, ...children) {
  return h('section', { className: 'card' }, h('h2', {}, icon(symbol), title), ...children);
}

export const hint = (text) => h('p', { className: 'hint' }, text);

export function strip(colours, className = '') {
  return h('span', { className: `strip ${className}`, 'aria-hidden': 'true' },
    colours.map((c) => h('i', { css: { background: `#${c.hex}` } })));
}

/** A menu at a button or under the pointer. `null` draws a line between two groups. */
export function openMenu(event, items) {
  event.preventDefault();
  const menu = document.getElementById('menu');
  const from = event.type === 'contextmenu' && event.clientX ? null : event.currentTarget.getBoundingClientRect();
  menu.replaceChildren(...items.filter((item) => item !== false).map((item) => (item === null ? h('hr')
    : h('button', { type: 'button', role: 'menuitem', disabled: item.disabled, onclick: () => { menu.hidePopover(); item.act(); } },
      h('span', { className: 'tick' }, item.on ? '✓' : ''), item.title))));
  menu.showPopover();
  const box = menu.getBoundingClientRect();
  const x = from ? from.right - box.width : event.clientX, y = from ? from.bottom + 4 : event.clientY;
  menu.style.left = `${Math.max(8, Math.min(x, innerWidth - box.width - 8))}px`;
  menu.style.top = `${Math.max(8, Math.min(y, innerHeight - box.height - 8))}px`;
  menu.querySelector('button:enabled')?.focus();
}

export function menuKeys(menu) {
  menu.addEventListener('keydown', (event) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const items = [...menu.querySelectorAll('button:enabled')];
    items[(items.indexOf(document.activeElement) + step + items.length) % items.length]?.focus();
  });
}

/** Only the newest question matters: while one is being answered, the ones in between are dropped. */
export function latest(ask, use) {
  let isBusy = false, waiting = null;
  return async function next(...question) {
    if (isBusy) { waiting = question; return; }
    isBusy = true;
    try {
      const answer = await ask(...question);
      if (!waiting) use(answer);
    } finally {
      isBusy = false;
      const again = waiting;
      waiting = null;
      if (again) next(...again);
    }
  };
}
