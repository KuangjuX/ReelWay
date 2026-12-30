#!/bin/bash
# Build a local, ad-hoc signed app with Apple's Command Line Tools. No signing account required.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
temp="$(mktemp -d "$PWD/build/.reelway.XXXXXX")"
trap 'rm -rf "$temp"' EXIT
bundle="$temp/ReelwayMac.app"
contents="$bundle/Contents"
icons="$temp/AppIcon.iconset"
mkdir -p "$contents/MacOS" "$contents/Resources" "$icons"
cp Reelway.swiftpm/Resources/* "$contents/Resources/"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if [[ "$scale" == 2 ]]; then suffix="@2x"; fi
    cp "Assets.xcassets/AppIcon.appiconset/mac-$size-$scale.png" "$icons/icon_${size}x${size}${suffix}.png"
  done
done
iconutil -c icns "$icons" -o "$contents/Resources/AppIcon.icns"
info="$contents/Info.plist"
cp Reelway.swiftpm/LocalNetwork.plist "$info"
plutil -insert CFBundleExecutable -string ReelwayMac "$info"
plutil -insert CFBundlePackageType -string APPL "$info"
plutil -insert CFBundleIdentifier -string app.reelway.personal.mac "$info"
plutil -insert CFBundleName -string 映途 "$info"
plutil -insert CFBundleDisplayName -string 映途 "$info"
plutil -insert CFBundleIconFile -string AppIcon "$info"
plutil -insert CFBundleShortVersionString -string 1.1 "$info"
plutil -insert CFBundleVersion -string 2 "$info"
plutil -insert CFBundleDevelopmentRegion -string zh_CN "$info"
plutil -insert LSMinimumSystemVersion -string 14.0 "$info"
plutil -insert NSPrincipalClass -string NSApplication "$info"
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -O \
  -target "$(uname -m)-apple-macosx14.0" Reelway.swiftpm/App/*.swift -o "$contents/MacOS/ReelwayMac"
codesign --force --sign - --entitlements Mac.entitlements "$bundle"
codesign --verify --strict "$bundle"
if [[ -e build/ReelwayMac.app ]]; then mv build/ReelwayMac.app "$temp/previous.app"; fi
mv "$bundle" build/
echo "已生成 $PWD/build/ReelwayMac.app"
