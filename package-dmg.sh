#!/bin/bash
# Build the app and package it as a compressed DMG.
set -euo pipefail
cd "$(dirname "$0")"

dest="${1:-dist}"
mkdir -p "$dest"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)"
./build.sh "$dest"

stage="$(mktemp -d "${TMPDIR:-/tmp}/VirtualHiDPI-DMG.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/Virtual HiDPI"
ditto --norsrc "$dest/Virtual HiDPI.app" "$stage/Virtual HiDPI/Virtual HiDPI.app"
xattr -cr "$stage/Virtual HiDPI/Virtual HiDPI.app" 2>/dev/null || true
xattr -d com.apple.FinderInfo "$stage/Virtual HiDPI/Virtual HiDPI.app" 2>/dev/null || true
xattr -d 'com.apple.fileprovider.fpfs#P' "$stage/Virtual HiDPI/Virtual HiDPI.app" 2>/dev/null || true
ln -s /Applications "$stage/Virtual HiDPI/Applications"

image="$dest/VirtualHiDPI-$version.dmg"
rm -f "$image"
hdiutil create -volname "Virtual HiDPI $version" -srcfolder "$stage/Virtual HiDPI" \
    -ov -format UDZO -imagekey zlib-level=9 "$image"
echo "Built $image"
