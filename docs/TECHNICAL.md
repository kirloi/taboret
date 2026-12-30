# Technical notes

## Build it

Apple silicon, macOS 26 or later, Xcode 26 or later.

```sh
swift test
scripts/build-app.sh   # dist/Taboret.app
```

The Windows and Linux app is in `rust`. It needs Rust, and on Linux Tauri’s libraries (the list
is in `.github/workflows/rust.yml`).

```sh
cd rust
cargo test && (cd app && node --test "tests/*.test.js")
cargo run -p taboret                                  # TABORET_DATA=<folder> keeps your own data out of it
cd app && npx @tauri-apps/cli@2.13.1 build            # installers, in rust/target/release/bundle
```

## Layout

| Where | What |
|---|---|
| `Sources/TaboretKit` | Colour, formats, contrast, palettes and their files. No interface; tested |
| `Sources/Taboret` | The app: menu bar panel, shortcuts, settings |
| `Sources/Taboret/Cabinet` | The panel and the colour drawer |
| `Sources/Taboret/Clipboard`, `WindowManager`, `Renamer`, `Sound`, `Mouse` | One tool each |
| `rust/taboret-kit` | What `TaboretKit` does, for Windows and Linux. No interface; tested |
| `rust/app/src` | The Windows and Linux app: tray, windows, loupe, clipboard, shortcuts |
| `rust/app/ui` | Its drawers, in plain HTML and JavaScript |
| `rust/app/installer` | The pictures of the installers, drawn by `scripts/make-installer-art.ps1` |

## The cabinet

One view, shown as the menu bar panel (drawers stacked) or as a window (side by side); the Dock icon is there only while the window is open. One drawer is open at a time. In the window the open one takes `Store.openWidth`, which dragging a side changes: the window always follows its content, never the other way around. What is open is kept in
`Store`, because the panel closes while you pick a colour. Alerts would close it too, so
problems and delete confirmations are shown inside it.

## Colour

- Colours are stored as opaque **sRGB**. A wider colour picked from a P3 display is
  clipped to sRGB, so it means the same in every file and format.
- The loupe is `NSColorSampler`: macOS draws it and returns only the chosen colour,
  so no screen recording permission is needed.
- **Fix** in the contrast screen keeps the OKLCH chroma and hue and moves lightness
  just far enough to pass, checking the 8-bit colour you will actually copy.
- **Smart formats** remember which app was in front before Taboret.
- **Names** given to new swatches are the nearest colour in the macOS Crayons list.

## Clipboard

- macOS has no notice for a new copy, so the pasteboard's change count is checked twice
  a second. The content is read only when the count changes, and never while off.
- Anything marked concealed, transient or auto-generated (nspasteboard.org) is skipped.
- Images are PNG files named by their content, up to 20 MB each. Text is kept up to 1 MB,
  its formatting up to 200 kB.
- The folder is mode 700 and the history file 600. Nothing is encrypted.
- Choosing a clip copies it. Pasting it for you would need the Accessibility permission.

## Windows

- Windows are moved with the Accessibility API. Shortcuts are Carbon hot keys, so no other
  key is ever seen. Edge dragging watches only the mouse’s drag and release.
- A window counts as dragged when it has moved without changing size. This is what tells it
  apart from selecting text next to an edge.
- `WindowZone` rounds edges, not sizes, so neighbours always meet. Zones are drawn on 12 by
  6 cells, which hold halves, thirds, quarters and sixths exactly.
- `WindowPlan` holds the zones, the edges and the shortcuts. A corner with nothing set does
  what its edge does.
- A shortcut is recorded only from keys pressed in Taboret’s own window. Meanwhile its own
  shortcuts are let go, so they can be typed.

## Permissions

- `Permissions` keeps what the user chose; macOS keeps what it allows. A tool may use one only
  when both agree.
- Turning one off lets go of whatever uses it, then runs `tccutil reset` for Taboret’s own
  identifier, so macOS asks again next time. The choice alone already stops its use, in case
  macOS keeps the permission.
- macOS doesn’t say whether app volume is allowed, so its switch shows only the choice.

What each one is for:

- **Updates**: off until you turn it on in Settings, General. Then Taboret asks GitHub once a
  day whether there is a new version, without saying anything about you, downloads it, and
  installs it when you quit. This is the only time it goes online.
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

## Renaming

- Files go through a temporary name, so swapping two names and changing only the case both
  work. If one fails, all go back. `moveItem` refuses to overwrite.

## Sound

- Each lowered app gets a process tap, muted while tapped, and a private aggregate device
  that plays it to the output through `GainMixer`. If Taboret quits, macOS unmutes the app.
- `GainMixer` runs on the audio thread: no allocation, no locks. Volume changes are spread
  over one buffer, because a jump is heard as a click.
- Volumes per app aren’t saved: an app that starts out quiet would be a mystery.
- macOS gives silence, not an error, when the permission is missing. The drawer says so
  after three seconds without sound.

## Mouse

- An event tap for scroll events only, on its own thread. Wheel notches are swallowed and
  played back as pixel steps at 120 per second; `ScrollSmoother` loses none of them.
- `ScrollRules` says what to do in each app. The app is the one whose window is under the
  pointer, found in macOS's list of windows (their owner and place, never their content or
  title), at most ten times a second and only when there is a rule. Where nothing is smoothed
  the notch passes as it came, only turned around if its direction is.
- Events that are already continuous (trackpad, Magic Mouse) pass untouched.

## Dynamic Island

- **Opening** uses a spring for each side: 0.44 s across and 0.38 s down, swinging a little
  past the size. The content comes in 0.13 s later, from 86% and out of focus. Closing takes
  0.30 and 0.26 s, without a swing. The timings follow Vorssaint's island (GPL-3.0, like this
  app); the code is Taboret's own. With Reduce Motion on, it only fades.
- **The window** grows before the pill and shrinks after it. The view inside is a fixed canvas
  hung from the top centre, so the window's changes never move the pill.
- **Order**: calendar, sound, Claude. The calendar stays while it is on; something just picked
  or copied takes the place of the other two.

- A borderless black panel above the menu bar. Nothing behind it is read. It is never larger
  than what is drawn, or it would take clicks meant for the menu bar. `fullScreenNone` keeps
  it off full screen spaces, where macOS would otherwise show it.
- The sound mark is drawn three times a second. The symbol's own animation redraws the island
  sixty times a second for as long as something plays, some 5% of a core against under 1%.
- Music and Spotify tell every app when a song changes (a distributed notification), so
  no private API is used. For any other app macOS only says that it is playing, not what:
  Core Audio is asked every two seconds, and the pause button presses the keyboard’s play key.
- Covers and controls go through `osascript`, in a process of its own, because macOS’s
  question about permission would freeze the app until answered. Spotify’s cover is only a
  web address, so its icon is shown instead.
- Claude Code keeps a status file per session. Its format isn’t documented and may change;
  a file that isn’t what is expected is ignored. Read every two seconds, only while on.
- Events come from EventKit, which has every account the Mac’s Calendar has.

## Windows and Linux

- **One state, many windows.** `state.rs` holds everything. A change goes through `change`, which
  saves only what it touched and sends every window the whole state again. The windows only draw it.
- **The loupe on Windows** is a window that is never focused or clicked. While it is open, a mouse
  hook takes the clicks, so the app underneath doesn’t see them, and a keyboard hook looks at Esc
  and the arrows only. 11 by 11 pixels are read around the pointer. Both hooks go away with it.
- **The clipboard on Windows** has a number that goes up with every copy, looked at twice a second.
  The content is read only when it changed, and never while the history is off. What is marked
  `ExcludeClipboardContentFromMonitorProcessing`, `Clipboard Viewer Ignore` or
  `CanIncludeInClipboardHistory` = 0 is skipped. On Linux GTK says when something was copied, and
  `x-kde-passwordManagerHint` is skipped.
- **Wayland** shows the clipboard only to the app in front, so on Linux the app asks for X11
  (XWayland). Set `GDK_BACKEND` to choose otherwise.
- **The app in front** is known on Windows only, so formats by app and excluded apps are there only.
- **Window layouts** are on Windows only: under Wayland no app can move another’s windows. The sums
  are in `window_zone.rs` and the rest in `layouts.rs`. Windows says when a window starts and stops
  being moved (`SetWinEventHook`), so neither the mouse nor the keys are watched.
- Windows counts a few invisible pixels around each window. Places are set by what is seen
  (`DWMWA_EXTENDED_FRAME_BOUNDS`), or neighbours would never meet.
- The edges are those of the screen without its taskbar, where Windows can stop the pointer.
- **Snap**: only `SPI_SETDOCKMOVING` is turned off. Turning all of it off (`SPI_SETWINARRANGING`)
  would also stop a maximised window from being dragged down. It isn’t saved in the user’s profile,
  so it comes back at sign-in even if Taboret ends badly. While Snap is on, Taboret leaves dragging to it.
- Win and an arrow can’t be a shortcut here: Windows keeps those keys even with Snap off.
- **The clipboard test** makes a window station of its own, with a clipboard of its own. The loupe’s
  click test takes the mouse for a moment, so it is run by hand: `cargo test -- --ignored`.
- Data is in `%APPDATA%\io.github.kirloi.taboret` or `~/.local/share/io.github.kirloi.taboret`.

## A new version

1. Change the number in `VERSION` and `rust/Cargo.toml`, run `cargo check` in `rust` so that
   `Cargo.lock` follows, and give the changes a heading in `CHANGELOG.md`.
2. Commit, tag `v<version>` and push both. GitHub makes the installers of every system and a
   draft release with them. When it has no Mac free, that part stops after 15 minutes: run it again.
3. Publish it. Not before every file is there: Taboret tells people about the newest one.

## Logo

`assets/logo.svg` is the logo, `assets/menubar.svg` the same without its white back, and
`assets/menubar-mono.svg` the black one, which macOS turns white on a dark menu bar.
`scripts/make-icon.sh` draws the icon from the first.

## Signing

Releases are built on GitHub without a certificate, so macOS asks for the permissions again at
every version. The rest of this is for the builds you make on your own Mac.

macOS ties permissions to the signature. Without a certificate every build looks like a new
app, and Accessibility has to be given again. A certificate of your own, free, fixes that on
your Mac:

1. Open **Keychain Access**, and in its menu choose Certificate Assistant, Create a Certificate.
2. Name it `Taboret Signing`, Identity Type **Self-Signed Root**, Certificate Type **Code Signing**. Create.
3. Run `scripts/build-app.sh`, which finds it by its name. The first time, macOS asks to use the key: Always Allow.

It is worth nothing on other Macs: to give the app to others without a warning, an Apple
Developer ID is needed.

## The disk image

- `scripts/make-dmg.sh` packs `dist/Taboret.app` into a `.dmg`, with nothing but macOS's tools.
- It was designed in Sketch; `header.svg` is its top part, as outlines.
- Its look is in `assets/dmg`: background, disk icon, and `layout`, which is the `.DS_Store`
  where Finder keeps the window's size and the places of the icons. `scripts/make-dmg-art.sh`
  makes all three again, and takes this Mac's disk identifier and the tab bar out of the last one.
- Over a picture Finder writes the names in black, so the background is one on which black reads.
- With "Prefer tabs: Always" in System Settings, Finder opens the disk as a tab of a window
  already open, at that window's size. The size in `layout` counts only for a window of its own.

## Updates

- `UpdateCheck` asks GitHub's API for the latest release: at most once a day, only with the
  switch on, or when **Check Now** is clicked. No cookies, no cache, no redirects, and the only
  name it gives is `Taboret`. Only digits and dots are taken from the answer.
- A release is a tag `v<version>` equal to `VERSION`, with the disk image. Without one GitHub
  answers 404, which counts as having the latest.
- With the switch on, a new version is downloaded at once and put in as Taboret quits. **Install
  and Restart** does it without the switch. Only files of this repository's releases are taken,
  by the names the installers have now, so those names can't change.
- Mac (`UpdateInstaller.swift`): the app is taken out of the disk image, checked (its identifier,
  version and signature), and swapped with the one that is open. If the one that is open was
  signed with a certificate, the new one must be signed with the same, which also keeps the
  permissions. A release without a disk image, or a Taboret run from one, only gets the download page.
- Windows and Linux (`update_install.rs`): the setup is run without windows, and an AppImage is
  replaced by the new one. The `.msi` and the `.deb` belong to the system, so there Taboret only
  shows the download page.

## Files

- The library is one JSON file. If it can't be read it is renamed and kept, never
  overwritten.
- ASE: RGB, grey and CMYK entries are read (CMYK only approximately, without a
  profile); Lab entries are skipped. RGB is written.
- CSS and SCSS import reads `--name: #hex` and `$name: #hex`; other values are skipped.

## Privacy

`PrivacyTests` fails if the source mentions a screen capture API, or a networking one outside
`UpdateCheck.swift`.
It is a guard against mistakes, not a proof: macOS itself is what stops the app from
capturing the screen without permission.
