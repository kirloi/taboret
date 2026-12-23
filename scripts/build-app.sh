#!/bin/bash
# Builds dist/Taboret.app for Apple silicon.
# Set SIGN_IDENTITY to sign with a certificate; without it the app gets an ad-hoc
# signature, good for this Mac.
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
cp LICENSE "$CONTENTS/Resources/LICENSE"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Taboret</string>
  <key>CFBundleIdentifier</key><string>io.github.kirloi.taboret</string>
  <key>CFBundleExecutable</key><string>Taboret</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.graphics-design</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>GPL-3.0</string>
</dict></plist>
PLIST

codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$APP"
codesign --verify --deep --strict "$APP"
if grep -rlaE "/Users/[A-Za-z0-9._-]+/" "$APP"; then
  echo "These files carry personal paths (above)" >&2; exit 1
fi

mkdir -p dist
[ ! -e dist/Taboret.app ] || mv dist/Taboret.app ".build/stage/$BUILD/previous.app"
mv "$APP" dist/Taboret.app
echo "Built dist/Taboret.app $VERSION"
