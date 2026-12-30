#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "请在装有 Xcode 的 macOS 14 或更高版本运行。" >&2
  exit 2
fi
xcodebuild -version
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library \
  -target "$(uname -m)-apple-macosx14.0" \
  Reelway.swiftpm/App/Media.swift Checks/MediaCheck.swift -o "$temp/TestMedia"
"$temp/TestMedia" "$PWD/Reelway.swiftpm/Resources/Crossing.mp4"
for platform in 'Mac' 'iOS'; do
  if [[ "$platform" == Mac ]]; then
    scheme=ReelwayMac
    destination='platform=macOS'
  else
    scheme=Reelway
    destination='generic/platform=iOS Simulator'
  fi
  xcodebuild -project Reelway.xcodeproj -scheme "$scheme" -configuration Debug \
    -destination "$destination" -derivedDataPath "$temp/Build$platform" \
    CODE_SIGNING_ALLOWED=NO build
done
echo 'macOS 与 iOS 模拟器目标均已编译。请继续进行飞行模式实机检查。'
