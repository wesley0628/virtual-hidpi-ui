#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage="$(mktemp -d "${BUILD_TMP:-${TMPDIR:-/tmp}}/VirtualHiDPITests.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
flags=(-D TESTING -parse-as-library -target "$(uname -m)-apple-macos13.0" -import-objc-header Sources/CGVirtualDisplay.h)

case "${1:-}" in
    --extended-screen)
        xcrun swiftc "${flags[@]}" Sources/DisplayPlan.swift Sources/VirtualDisplay.swift Tests/Live.swift -o "$stage/Live"
        "$stage/Live" --extended-screen
        ;;
    --snapshots)
        mkdir -p "${2:-snapshots}"
        destination="$(cd "${2:-snapshots}" && pwd)"
        bundle="$stage/Preview.app/Contents"
        mkdir -p "$bundle/MacOS" "$bundle/Resources"
        cp Info.plist "$bundle/Info.plist"
        plutil -replace CFBundleIdentifier -string local.virtualhidpi.render "$bundle/Info.plist"
        xcrun swiftc -O Tools/Artwork.swift -o "$stage/artwork"
        "$stage/artwork" "$stage"
        cp "$stage/Alpine.png" "$bundle/Resources"
        xcrun swiftc "${flags[@]}" Sources/*.swift Tests/Snapshot.swift Tests/FakeDisplay.swift -o "$bundle/MacOS/VirtualHiDPI"
        "$bundle/MacOS/VirtualHiDPI" "$destination"
        ;;
    "")
        xcrun swiftc "${flags[@]}" Sources/*.swift Tests/Tests.swift Tests/FakeDisplay.swift -o "$stage/Tests"
        "$stage/Tests"
        ;;
    *) echo "Usage: ./test.sh [--extended-screen | --snapshots [folder]]" >&2; exit 2 ;;
esac
