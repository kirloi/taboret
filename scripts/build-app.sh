#!/bin/bash
# Builds dist/Taboret.app for Apple silicon.
# Signs with the certificate named in SIGN_IDENTITY, or with one called "Taboret Signing"
# if this Mac has it. Without either the signature is ad-hoc: the app runs, but macOS
# forgets its permissions at every build. docs/TECHNICAL.md says how to make one.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(cat VERSION)"
BUILD="$(date +%Y%m%d.%H%M%S)"
# Built apart and swapped in at the end, so a running Taboret is never changed under its feet.
APP=".build/stage/$BUILD/Taboret.app"
CONTENTS="$APP/Contents"

swift build -c release --product Taboret --arch arm64
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$(swift build -c release --arch arm64 --show-bin-path)/Taboret" "$CONTENTS/MacOS/Taboret"
# Debug entries hold the paths of the machine it was built on, user name included.
strip -S -x "$CONTENTS/MacOS/Taboret"
cp LICENSE assets/Taboret.icns assets/menubar.svg assets/menubar-mono.svg "$CONTENTS/Resources/"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Taboret</string>
  <key>CFBundleIdentifier</key><string>io.github.kirloi.taboret</string>
  <key>CFBundleExecutable</key><string>Taboret</string>
  <key>CFBundleIconFile</key><string>Taboret</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.graphics-design</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>To pause and skip songs in Music or Spotify, and to show the cover.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>To show your events in the island. Taboret only reads them.</string>
  <key>NSAudioCaptureUsageDescription</key><string>To change the volume of one app, Taboret plays its sound back at the level you choose. Nothing is recorded.</string>
  <key>NSHumanReadableCopyright</key><string>GPL-3.0</string>
</dict></plist>
PLIST

if [ -z "${SIGN_IDENTITY:-}" ] && security find-identity -p codesigning | grep -q '"Taboret Signing"'; then
  SIGN_IDENTITY="Taboret Signing"
fi
codesign --force --options runtime --entitlements scripts/Taboret.entitlements --sign "${SIGN_IDENTITY:--}" "$APP"
codesign --verify --deep --strict "$APP"
if grep -rlaE "/Users/[A-Za-z0-9._-]+/" "$APP"; then
  echo "These files carry personal paths (above)" >&2; exit 1
fi

mkdir -p dist
[ ! -e dist/Taboret.app ] || mv dist/Taboret.app ".build/stage/$BUILD/previous.app"
mv "$APP" dist/Taboret.app
echo "Built dist/Taboret.app $VERSION"
