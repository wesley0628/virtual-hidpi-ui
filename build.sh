#!/bin/bash
# ./build.sh [destination folder]  (defaults to dist/ here)
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-dist}"
mkdir -p "$dest"
stage="$(mktemp -d "${BUILD_TMP:-${TMPDIR:-/tmp}}/VirtualHiDPI.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
bundle="$stage/Virtual HiDPI.app"
resources="$bundle/Contents/Resources"
executable="$bundle/Contents/MacOS/VirtualHiDPI"
mkdir -p "$resources" "$bundle/Contents/MacOS"
cp Info.plist "$bundle/Contents/"
cp LICENSE "$resources/LICENSE.txt"
plutil -lint "$bundle/Contents/Info.plist"

echo "Drawing wallpaper and icon…"
xcrun swiftc -O Tools/Artwork.swift -o "$stage/artwork"
"$stage/artwork" "$stage"
cp "$stage/Alpine.png" "$resources/"
iconutil -c icns "$stage/AppIcon.iconset" -o "$resources/AppIcon.icns"

slices=()
for arch in ${ARCHS:-$(uname -m)}; do
    echo "Building for ${arch}..."
    out="$stage/VirtualHiDPI-$arch"
    xcrun swiftc -O -whole-module-optimization -target "$arch-apple-macos13.0" \
        -import-objc-header Sources/CGVirtualDisplay.h Sources/*.swift -o "$out"
    slices+=("$out")
done
xcrun lipo -create "${slices[@]}" -output "$executable"
# File providers can attach Finder metadata to a newly created package.
xattr -d com.apple.FinderInfo "$bundle" 2>/dev/null || true
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
ditto --norsrc "$bundle" "$dest/Virtual HiDPI.app"
# Finder and file-provider metadata can be attached when the bundle is copied
# into a shared folder. Remove it before final verification and packaging.
xattr -cr "$dest/Virtual HiDPI.app" 2>/dev/null || true
xattr -d com.apple.FinderInfo "$dest/Virtual HiDPI.app" 2>/dev/null || true
xattr -d 'com.apple.fileprovider.fpfs#P' "$dest/Virtual HiDPI.app" 2>/dev/null || true
codesign --verify --deep "$dest/Virtual HiDPI.app"
echo "Built $dest/Virtual HiDPI.app"
