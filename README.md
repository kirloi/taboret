<p align="center">
  <img src="assets/logo.svg" width="160" alt="Taboret logo">
</p>

<h1 align="center">Taboret</h1>

<p align="center">
  <strong>Your colours, one drawer away.</strong><br>
  Colours, clipboard, windows, file names and sound, in one small app for designers.
</p>

<p align="center">
  <a href="https://github.com/kirloi/taboret/releases/latest"><strong>Download Taboret for Mac, Windows or Linux</strong></a><br>
  <sub>Free and open source. For macOS 26 or later on Apple silicon, Windows 10 or later, and Linux.</sub>
</p>

<p align="center">
  <img src="assets/screenshots/colour.png" width="800" alt="Taboret’s colour drawer, with the colour history and three palettes">
</p>

A taboret is the little cabinet beside an artist’s desk, with everything within reach.
This one lives in your menu bar, and opens as a window when you want more room. Each tool
has its own drawer, and the ones you don’t need stay shut.

## Pick it, keep it, use it anywhere

See a colour you like? Press ⌃⌥⌘P and click it, in any app. Pick several in a row, make a
palette, or drop in a picture and get one from it.

Taboret copies each colour the way you need it: hex, rgb, hsl, oklch, SwiftUI, AppKit or
your own format. It can even remember a different one for each app.

<p align="center">
  <img src="assets/screenshots/board.png" width="800" alt="The colour board in dark mode, with sliders, values and shades">
</p>

Mix on the colour board, get the shades from 50 to 900, and check that text can be read
on its background. If it can’t, Fix finds the closest colour that works. Palettes come and
go as ASE, macOS colour lists, GIMP, JSON, CSS or SCSS.

## Copy now, paste later

The clipboard drawer remembers text, links, colours, images and files. Search it, pin what
you use every day, and press Space to see a clip in full.

<p align="center">
  <img src="assets/screenshots/clipboard.png" width="800" alt="The clipboard drawer in dark mode, with text, colours, a file and a link">
</p>

## Goodbye, IMG_4021

Rename a whole folder in one go: number the files, find and replace, change the case, or
do several things together. You see every new name first, nothing is overwritten, and the
last rename can be undone.

<p align="center">
  <img src="assets/screenshots/renamer.png" width="800" alt="The renamer giving four photos a new name and a number">
</p>

## The rest of the day, at the top of the screen

Turn on the Dynamic Island for your next event, the music that’s playing, and the colours
and clips you’ve just taken. Use Claude Code? It shows how long it has been working, too.
It keeps out of the way of full screen apps.

<p align="center">
  <img src="assets/screenshots/island.png" width="480" alt="The Dynamic Island open, with the month, two events, a song and recent colours">
</p>

<p align="center"><sub>The names, events and files in these pictures are made up.</sub></p>

## Made to stay out of your way

- **Put windows in their place.** With a click, a shortcut, or by dragging them to an edge.
  Start with five layouts, or draw your own.
- **Turn down one app, not all of them.** Each app that’s playing has its own volume.
- **Scroll smoothly with a wheel mouse.** Leave some apps out, or give one its own feel.
- **Use your own shortcuts.** Change any of them, or leave them empty.
- **Turn on only what you want.** The clipboard, windows, scrolling and island start off.
- **Light or dark.** With a menu bar icon in colour or in black and white.

## On Windows and Linux

It has the Colour, Clipboard and Renamer drawers, and on Windows the window layouts too. It
lives in the tray, near the clock, and picks a colour with Ctrl+Alt+Shift+P. The volume of
each app and smooth scrolling are on the Mac only for now, and the Dynamic Island is a Mac
thing.

On Windows, Taboret can stop the system’s own snapping at the edges while it is open, so that
your layouts take its place. Programs that run as administrator can’t be moved.

On Linux, some desktops (GNOME, for one) need an extension to show tray icons. Under Wayland,
the shortcuts may not work in every app.

## Your work stays yours

Everything stays on your computer, with no account and no tracking. What password managers
mark as secret is never kept.

Taboret never records your screen. On a Mac and on Linux, the system’s own picker hands over
only the colour you choose. Windows has none, so there Taboret reads the few pixels around the
pointer, only while you pick, and keeps only the one you choose.

On a Mac it asks for a permission only when a tool needs it, and Settings has a switch to take
each one back.

It goes online for one thing only, and only if you turn it on: asking GitHub once a day
whether there’s a new version, and downloading it. [See what each permission is for](docs/TECHNICAL.md#permissions).

## Get started

**On a Mac**

1. [Download the latest version](https://github.com/kirloi/taboret/releases/latest), open
   it, and drag Taboret to the Applications folder.
2. Open it. macOS will block it the first time, because the app isn’t signed with an
   Apple developer certificate. Press **Done**.
3. Go to System Settings, Privacy & Security, and press **Open Anyway**.

**On Windows**, download the `.exe` and open it. The app isn’t signed, so Windows warns you
the first time: press **More info**, then **Run anyway**.

**On Linux**, take the `.deb` for Debian and Ubuntu, or the `.AppImage` for other systems.

Found a bug, or missing something? [Open an issue](https://github.com/kirloi/taboret/issues).

---

<sub>Curious how it works, or want to build it yourself? Read the
[technical notes](docs/TECHNICAL.md). Taboret is free software under the
[GPL-3.0](LICENSE). It isn’t affiliated with Apple or Anthropic.</sub>
