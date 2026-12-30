#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "请在装有 Apple 开发工具的 macOS 14 或更高版本运行。" >&2
  exit 2
fi
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
compiler=(xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0")
app=Reelway.swiftpm/App
sample="$PWD/Reelway.swiftpm/Resources/Crossing.mp4"
"${compiler[@]}" "$app/Media.swift" Checks/MediaCheck.swift -o "$temp/TestMedia"
"$temp/TestMedia" "$sample"
"${compiler[@]}" "$app/Media.swift" "$app/LocalTransfer.swift" Checks/TransferCheck.swift -o "$temp/TestTransfer"
"$temp/TestTransfer" "$sample"

if [[ "${1:-}" == --local ]]; then
  "${compiler[@]}" "$app"/*.swift -o "$temp/ReelwayMac"
  echo 'macOS 源码已编译。--local 模式不调用 Xcode。'
  exit 0
fi

xcodebuild -version
for platform in 'Mac' 'iOS'; do
  if [[ "$platform" == Mac ]]; then
    scheme=ReelwayMac
    destination="platform=macOS,arch=$(uname -m)"
    info='Debug/ReelwayMac.app/Contents/Info.plist'
  else
    scheme=Reelway
    destination='generic/platform=iOS Simulator'
    info='Debug-iphonesimulator/Reelway.app/Info.plist'
  fi
  xcodebuild -project Reelway.xcodeproj -scheme "$scheme" -configuration Debug \
    -destination "$destination" -derivedDataPath "$temp/Build$platform" \
    CODE_SIGNING_ALLOWED=NO build
  plist="$temp/Build$platform/Build/Products/$info"
  [[ "$(plutil -extract NSBonjourServices.0 raw "$plist")" == "_reelway._tcp" ]]
  plutil -extract NSLocalNetworkUsageDescription raw "$plist"
done
echo 'macOS 与 iOS 模拟器目标均已编译。请继续进行飞行模式实机检查。'
