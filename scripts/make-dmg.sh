#!/bin/bash
# Builds a Release copy of Notch Island and packages it as a .dmg with an
# Applications shortcut, so installing is a drag and drop.
#
# The app is ad-hoc signed and NOT notarized. It runs on this Mac. On other
# Macs, macOS blocks it the first time: they open System Settings →
# Privacy & Security and click "Open Anyway". Public releases need a
# Developer ID certificate and notarization (Apple Developer Program,
# release-engineer subagent, Milestone 5).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [ ! -d Vendor/MediaRemoteAdapter/MediaRemoteAdapter.framework ]; then
  echo "Missing the music adapter. Run scripts/build-mediaremote-adapter.sh first." >&2
  exit 1
fi

xcodegen generate --quiet

echo "Building Release…"
xcodebuild -quiet \
  -project NotchIsland.xcodeproj -scheme NotchIsland -configuration Release \
  -derivedDataPath build/DerivedData \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  build

APP="build/DerivedData/Build/Products/Release/Notch Island.app"
codesign --verify --deep --strict "$APP"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

mkdir -p dist
DMG="dist/Notch-Island-$VERSION.dmg"
hdiutil create -volname "Notch Island" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
echo "Created $DMG (ad-hoc signed, not notarized)"
