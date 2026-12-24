<img src="assets/logo.svg" width="96" alt="">

# Taboret

A small macOS app for designers: colour first, and the everyday tools in the same drawer.

**[Download Taboret](https://github.com/kirloi/taboret/releases/latest)**, free and open source,
for Apple silicon and macOS 26 or later.

Open the disk image and drag Taboret to Applications. It isn’t signed with an Apple developer
certificate, so the first time macOS stops it: press Done, go to System Settings, Privacy & Security, and press **Open Anyway**.

## What it does

A drawer for each tool: stacked in the menu bar, side by side in the window, which you
can drag wider. The menu bar icon can be in colour or in black and white.

### Colour

- Pick any colour on the screen, one or several in a row, from anywhere.
- History and palettes.
- Import and export: ASE, macOS colour lists, GIMP, JSON, CSS and SCSS.
- Copy as hex, rgb, hsl, oklch, SwiftUI, AppKit or your own format.
- Smart formats: a different format for each app you are working in.
- A colour board with hue, saturation and lightness sliders, and shades from 50 to 900.
- A palette from any picture: choose it, or drop it on the drawer.
- WCAG contrast check, with a fix that keeps your hue, and how the pair looks with colour
  blindness.

| Shortcut | What it does |
|---|---|
| ⌃⌥⌘P | Pick a colour |
| ⌃⌥⌘O | Pick several, until Esc |
| ⌃⌥⌘V | Clipboard history |

Settings, Shortcuts has these, the windows’ and more that start empty: change any of them.

### Clipboard

Off until you turn it on. Keeps text, links, colours, images and files, 10 to 100 of
them; pinned ones are never removed. Search, filter by type, and copy with or without
formatting. Space shows an image or a text in full.

### Windows

Off until you turn it on. Starts with five layouts: left half, right half, bottom left,
maximise and centre at 1200 × 720. In Settings, draw your own or add ready-made quarters and thirds, give each a shortcut (none is
set at first), and choose what each edge and corner of the screen does when you drag a
window there. Optional gaps.

### Renamer

Rename many files at once, in ten ways: find and replace, sequence, compose, add a prefix or a
suffix, insert, remove, change case, set extension, or several together. Every new name is
shown first, nothing is ever overwritten, and the last rename can be undone.

### Sound

The output, its volume, and a volume for each app that is playing.

### Dynamic Island

In Settings, off until you turn it on. A solid black pill at the top of the screen, which
opens when you point at it or, if you prefer, with a click. It never shows over a full screen app. In this order, it shows your next
event of the day, the music or app that is playing, and how long your Claude Code sessions have
been working, with the colours and clips you have just taken. Open, it has the month and the
day's events from Calendar. Each part has its own switch.

### Mouse

In Settings, off until you turn it on. Smooth scrolling for a mouse with a wheel; trackpads
are left alone. Leave some apps out, smooth only the ones you choose, or give one its own
distance, glide and direction.

## Privacy

No tracking, no screen recording, and no network unless you ask for it.

- **Updates**: off until you turn it on in Settings, General. Then Taboret asks GitHub once a
  day whether there is a new version, without saying anything about you, and shows a link. It
  downloads nothing by itself. This is the only time it goes online.
- **Colours** are picked with the macOS loupe, so Taboret never sees your screen.
- **The clipboard** is read only while its history is on. macOS may ask you to allow it.
  What password managers mark as secret is never kept, and you can exclude apps.
- **Accessibility** is asked for only if you turn on Windows or smooth scrolling. It is used
  to move windows and to read the wheel, never the keyboard.
- **System audio** is asked for only if you lower an app’s volume. macOS then sends that
  app’s sound through Taboret, which plays it back quieter and keeps none of it. The purple
  dot is macOS saying so. At 100% the app is left alone.
- **Automation** is asked for only if the island shows music, to pause it and get the cover.
- **Calendars** is asked for only if the island shows your events. Taboret only reads them.
- **Claude** needs no permission: the island reads each session’s status file in
  `~/.claude/sessions` (its name, state and time), never the conversations.
- Settings, General has a switch for every permission. Off, Taboret stops using it at once
  and hands it back to macOS.
- Everything stays in `~/Library/Application Support/Taboret`. The clipboard history is
  readable only by your user, but it isn't encrypted.

## Build

Apple silicon, macOS 26 or later, Xcode 26 or later.

```sh
swift test
scripts/build-app.sh   # dist/Taboret.app
```

How it works: [docs/TECHNICAL.md](docs/TECHNICAL.md). Licence: GPL-3.0.
