// Small pieces that need no window, so they can be tested without one.

/** Black or white, whichever reads best on a colour. */
export function inkOn({ red, green, blue }) {
  const light = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
  const luminance = 0.2126 * light(red) + 0.7152 * light(green) + 0.0722 * light(blue);
  return 1.05 / (luminance + 0.05) >= (luminance + 0.05) / 0.05 ? 'white' : 'black';
}

export function ago(seconds) {
  for (const [name, size] of [['d', 86400], ['h', 3600], ['min', 60]]) {
    if (seconds >= size) return `${Math.floor(seconds / size)} ${name} ago`;
  }
  return 'now';
}

/** What there is to say about a new version, or null when nobody asked yet. */
export function updateWords({ available, isReady, isChecking, answer }, { updates }) {
  if (available && isChecking) return `Downloading Taboret ${available}…`;
  // A download that failed says so.
  if (available && answer) return answer;
  if (available && isReady) return `Taboret ${available} is ready${updates ? ', and is installed when you quit' : ''}.`;
  if (available) return `Taboret ${available} is available.`;
  return isChecking ? 'Asking GitHub…' : answer ?? null;
}

const NAMED = { ArrowLeft: 'Left', ArrowRight: 'Right', ArrowUp: 'Up', ArrowDown: 'Down' };
const PLAIN = ['Space', 'Enter', 'Tab', 'Home', 'End', 'PageUp', 'PageDown', 'Insert', 'Delete', 'Backspace',
  'Minus', 'Equal', 'Comma', 'Period', 'Slash', 'Backslash', 'Semicolon', 'Quote', 'BracketLeft', 'BracketRight', 'Backquote'];

/** The keys pressed as a shortcut: `{ keys }`, `{ problem }`, or null while only modifiers are down. */
export function shortcutFrom({ code, ctrlKey, altKey, shiftKey, metaKey }) {
  if (/^(Control|Alt|Shift|Meta|OS)/.test(code)) return null;
  const isFunction = /^F([1-9]|1\d|2[0-4])$/.test(code);
  const key = code.match(/^Key([A-Z])$/)?.[1] ?? code.match(/^Digit(\d)$/)?.[1] ?? NAMED[code] ?? (isFunction || PLAIN.includes(code) ? code : null);
  if (!key) return { problem: 'This key can’t be a shortcut. Try another.' };
  // Shift alone still types letters, so it isn't enough. Function keys need nothing.
  if (!ctrlKey && !altKey && !metaKey && !isFunction) return { problem: 'Add Ctrl, Alt or the Windows key.' };
  return { keys: [ctrlKey && 'Ctrl', altKey && 'Alt', shiftKey && 'Shift', metaKey && 'Super', key].filter(Boolean).join('+') };
}

/** Three at first: the one being copied, then the usual ones. */
export function firstFormats(formats, chosen) {
  const wanted = [chosen, 'hex', 'rgb', 'hsl'];
  return [...new Set(wanted)].map((id) => formats.findIndex((f) => f.id === id)).filter((i) => i >= 0).slice(0, 3);
}
