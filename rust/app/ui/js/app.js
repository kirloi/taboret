// What every view shares: the state from Rust, and the way to change it.

const { invoke, convertFileSrc } = window.__TAURI__.core;

export const label = window.__TAURI_INTERNALS__.metadata.currentWindow.label;
export const ask = invoke;
export const act = (what, more = {}) => invoke('act', { act: { do: what, ...more } });
export const picture = (clip, size) => convertFileSrc('', 'clip') + `${clip}/${size}`;
/** Filled before the first view is drawn, and again whenever something changes. */
export const app = { state: null };
