#!/bin/bash
# Draws what the disk image shows, in assets/dmg: its icon, its background and the places of
# things in the window. Run it again only when one of them changes. Finder lays the window out,
# so a window opens for a moment and macOS may ask to let the terminal control Finder.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="Taboret"
WORK=".build/dmg-art/$(date +%Y%m%d.%H%M%S)"
mkdir -p "$WORK/icon.iconset" "$WORK/stage/.background"

swift - "$NAME" "$WORK" <<'SWIFT'
import SwiftUI

let name = CommandLine.arguments[1], work = URL(filePath: CommandLine.arguments[2])
let mark = NSImage(contentsOfFile: "assets/dmg/kirloi.svg")!
// Finder writes the names in black or in white: on this red both can be read.
let red = Color(.sRGB, red: 0xE0 / 255, green: 0x27 / 255, blue: 0x1D / 255)
let ink = Color(.sRGB, red: 0x1D / 255, green: 0x1D / 255, blue: 0x1F / 255)

struct Background: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("Drag \(name) to Applications").font(.system(size: 28, weight: .bold)).tracking(-0.5)
                Spacer()
                Image(nsImage: mark).resizable().scaledToFit().frame(height: 34)
            }
            .foregroundStyle(.white)
            Image(systemName: "arrow.right").font(.system(size: 40, weight: .bold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 196)
            VStack(alignment: .leading, spacing: 5) {
                Text("The first time you open it").font(.system(size: 14, weight: .bold))
                Text("macOS will say it can’t check \(name). Press **Done**, then go to System Settings, Privacy & Security, and press **Open Anyway**. You only do this once.")
                    .font(.system(size: 13)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(ink)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: .rect(cornerRadius: 14))
            Spacer()
        }
        .padding(24)
        // Finder makes the window as large as this. The room at the foot is for its path bar.
        .frame(width: 640, height: 384)
        .background(red)
        .environment(\.colorScheme, .light)
    }
}

struct DiskIcon: View {
    var body: some View {
        Image(nsImage: mark).resizable().scaledToFit().frame(height: 460)
            .frame(width: 824, height: 824)
            .background(red, in: .rect(cornerRadius: 185, style: .continuous))
            .frame(width: 1024, height: 1024)
    }
}

@MainActor func write(_ view: some View, scale: Double, to path: String) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    let rep = NSBitmapImageRep(cgImage: renderer.cgImage!)
    rep.size = NSSize(width: Double(rep.pixelsWide) / max(scale, 1), height: Double(rep.pixelsHigh) / max(scale, 1))
    try! rep.representation(using: .png, properties: [:])!.write(to: work.appending(path: path))
}

MainActor.assumeIsolated {
    write(Background(), scale: 1, to: "background.png")
    write(Background(), scale: 2, to: "background@2x.png")
    for size in [16, 32, 128, 256, 512] {
        write(DiskIcon(), scale: Double(size) / 1024, to: "icon.iconset/icon_\(size)x\(size).png")
        write(DiskIcon(), scale: Double(size) / 512, to: "icon.iconset/icon_\(size)x\(size)@2x.png")
    }
}
SWIFT
iconutil -c icns "$WORK/icon.iconset" -o assets/dmg/disk.icns
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out assets/dmg/background.tiff

# An image with nothing but stand-ins, for Finder to arrange. Its own path ends up in the
# layout, so it is made where the path says nothing about this Mac.
[ ! -e "/Volumes/$NAME" ] || { echo "Eject $NAME first" >&2; exit 1; }
PLACE="$(mktemp -d /private/tmp/dmg.XXXXXX)"
cp assets/dmg/background.tiff "$WORK/stage/.background/"
mkdir "$WORK/stage/$NAME.app"
ln -s /Applications "$WORK/stage/Applications"
hdiutil create -quiet -srcfolder "$WORK/stage" -volname "$NAME" -fs HFS+ -format UDRW "$PLACE/$NAME.dmg"
hdiutil attach -quiet -noautoopen "$PLACE/$NAME.dmg"
osascript <<APPLESCRIPT
tell application "Finder" to tell disk "$NAME"
    open
    tell container window
        set current view to icon view
        set toolbar visible to false
        set statusbar visible to false
        set bounds to {300, 200, 940, 616}
    end tell
    tell icon view options of container window
        set arrangement to not arranged
        set icon size to 112
        set text size to 13
        set background picture to POSIX file "/Volumes/$NAME/.background/background.tiff"
    end tell
    set position of item "$NAME.app" to {170, 150}
    set position of item "Applications" to {470, 150}
    update without registering applications
    delay 2
    close
end tell
APPLESCRIPT
sync
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "/Volumes/$NAME/.DS_Store" ] && break; sleep 1; done
# Finder also notes which disk of this Mac the image was on. Nobody needs to know.
perl -pe 's/[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}/00000000-0000-0000-0000-000000000000/g' "/Volumes/$NAME/.DS_Store" > assets/dmg/layout
hdiutil detach -quiet "/Volumes/$NAME"
echo "Drew assets/dmg"
