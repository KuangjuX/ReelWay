#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
contents="$temp/LibraryCheck.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Reelway.swiftpm/Resources/* "$contents/Resources/"
cp Reelway.swiftpm/LocalNetwork.plist "$contents/Info.plist"
plutil -insert CFBundleExecutable -string LibraryCheck "$contents/Info.plist"
plutil -insert CFBundleIdentifier -string app.reelway.checks "$contents/Info.plist"
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -D REELWAY_CHECKS \
  -target "$(uname -m)-apple-macosx14.0" Reelway.swiftpm/App/*.swift Checks/LibraryCheck.swift \
  -o "$contents/MacOS/LibraryCheck"
codesign --force --sign - --entitlements Mac.entitlements "$temp/LibraryCheck.app"
"$contents/MacOS/LibraryCheck"
