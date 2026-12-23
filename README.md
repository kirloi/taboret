# Taboret

A small macOS app for designers: colour first, and the everyday tools in the same drawer.

**Early development.** No download yet; build it from source.

## What it does now

One panel in the menu bar, or as a window, with a drawer for each tool. Colour is the first drawer; the
others are on their way.

- Pick any colour on the screen, one or several in a row, from anywhere.
- History and palettes.
- Import and export: ASE, macOS colour lists, GIMP, JSON, CSS and SCSS.
- Copy as hex, rgb, hsl, oklch, SwiftUI, AppKit or your own format.
- Smart formats: a different format for each app you are working in.
- WCAG contrast check, with a fix that keeps your hue.

| Shortcut | What it does |
|---|---|
| ⌃⌥⌘P | Pick a colour |
| ⌃⌥⌘O | Pick several, until Esc |

## Privacy

No network, no tracking, and **no permissions at all** in this version. Colours are
picked with the macOS loupe, so Taboret never sees your screen. Your palettes stay in
`~/Library/Application Support/Taboret`.

## Build

Apple silicon, macOS 26 or later, Xcode 26 or later.

```sh
swift test
scripts/build-app.sh   # dist/Taboret.app
```

How it works: [docs/TECHNICAL.md](docs/TECHNICAL.md). Licence: GPL-3.0.
