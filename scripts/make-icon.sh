#!/bin/bash
# Draws assets/Taboret.icns from assets/logo.svg. Run it again when the logo changes.
set -euo pipefail
cd "$(dirname "$0")/.."
SET=".build/Taboret.iconset"
mkdir -p "$SET"
swift - "$SET" <<'SWIFT'
import AppKit
let logo = NSImage(contentsOfFile: "assets/logo.svg")!
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        // macOS's grid: the shape takes 824 of 1024, and the rest is room for its shadow.
        let side = Double(pixels) * 824 / 1024, edge = (Double(pixels) - side) / 2
        logo.draw(in: NSRect(x: edge, y: edge, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(filePath: CommandLine.arguments[1]).appending(path: name))
    }
}
SWIFT
iconutil -c icns "$SET" -o assets/Taboret.icns
echo "Drew assets/Taboret.icns"
