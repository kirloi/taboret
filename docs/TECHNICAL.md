# Technical notes

## Layout

| Where | What |
|---|---|
| `Sources/TaboretKit` | Colour, formats, contrast, palettes and their files. No interface; tested |
| `Sources/Taboret` | The app: menu bar panel, shortcuts, settings |
| `Sources/Taboret/Cabinet` | The panel and its drawers |

## The cabinet

One view, shown as the menu bar panel or as a window; the Dock icon is there only while the window is open. One drawer is open at a time. What is open is kept in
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

## Files

- The library is one JSON file. If it can't be read it is renamed and kept, never
  overwritten.
- ASE: RGB, grey and CMYK entries are read (CMYK only approximately, without a
  profile); Lab entries are skipped. RGB is written.
- CSS and SCSS import reads `--name: #hex` and `$name: #hex`; other values are skipped.

## Privacy

`PrivacyTests` fails if the source mentions a networking or screen capture API.
It is a guard against mistakes, not a proof: macOS itself is what stops the app from
capturing the screen without permission.
