#!/bin/bash
# Packs dist/Taboret.app into dist/Taboret-<version>.dmg, to be dragged to Applications.
# Its look comes from assets/dmg, drawn by make-dmg-art.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="Taboret"
VERSION="$(defaults read "$PWD/dist/$NAME.app/Contents/Info.plist" CFBundleShortVersionString)"
[ "$VERSION" = "$(cat VERSION)" ] || { echo "dist/$NAME.app is $VERSION: run build-app.sh first" >&2; exit 1; }
WORK=".build/dmg/$(date +%Y%m%d.%H%M%S)"
mkdir -p "$WORK/stage/.background" "$WORK/mounted"

ditto "dist/$NAME.app" "$WORK/stage/$NAME.app"
ln -s /Applications "$WORK/stage/Applications"
cp assets/dmg/kirloi-apps.tiff "$WORK/stage/.background/"
cp assets/dmg/layout "$WORK/stage/.DS_Store"
cp assets/dmg/disk.icns "$WORK/stage/.VolumeIcon.icns"
hdiutil create -quiet -srcfolder "$WORK/stage" -volname "$NAME" -fs HFS+ -format UDRW "$WORK/open.dmg"
# Without this mark macOS ignores the disk's icon. It can only be made on the disk itself.
hdiutil attach -quiet -nobrowse -mountpoint "$WORK/mounted" "$WORK/open.dmg"
xcrun SetFile -a C "$WORK/mounted"
hdiutil detach -quiet "$WORK/mounted"
hdiutil convert -quiet "$WORK/open.dmg" -format ULFO -ov -o "dist/$NAME-$VERSION.dmg"
hdiutil verify -quiet "dist/$NAME-$VERSION.dmg"
echo "Made dist/$NAME-$VERSION.dmg"
