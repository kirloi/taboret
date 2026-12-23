# Taboret

A small macOS app for designers: colour first, and the everyday tools in the same drawer.

**Early development.** No download yet; build it from source.

## What it does now

One panel in the menu bar, or as a window, with a drawer for each tool. Colour and
Clipboard are ready; the others are on their way.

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
| ⌃⌥⌘V | Clipboard history |

## Clipboard

Off until you turn it on. Keeps text, links, colours, images and files, 10 to 100 of
them; pinned ones are never removed. Search, filter by type, and copy with or without
formatting.

## Privacy

No network, no tracking, no screen recording.

- **Colours** are picked with the macOS loupe, so Taboret never sees your screen.
- **The clipboard** is read only while its history is on. macOS may ask you to allow it.
  What password managers mark as secret is never kept, and you can exclude apps.
- Everything stays in `~/Library/Application Support/Taboret`. The clipboard history is
  readable only by your user, but it isn't encrypted.

## Build

Apple silicon, macOS 26 or later, Xcode 26 or later.

```sh
swift test
scripts/build-app.sh   # dist/Taboret.app
```

How it works: [docs/TECHNICAL.md](docs/TECHNICAL.md). Licence: GPL-3.0.
