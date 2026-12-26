#!/bin/bash
# Build this PoC plugin from HBuilderX's local resource export, not debug-base caches.
# No generated Swift sources or framework binaries are committed.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PLUGIN_ROOT="$REPO_ROOT/ios/uts-deviceinfo"
EXPORTED_SRC="$REPO_ROOT/unpackage/resources/app-ios/uni_modules/lisitede-deviceinfo/utssdk/app-ios/src"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

if [ ! -f "$EXPORTED_SRC/index.swift" ]; then
  echo "error: export iOS appResource in HBuilderX before building the plugin" >&2
  exit 1
fi

for SDK in iphoneos iphonesimulator; do
  xcodebuild -quiet \
    -project "$PLUGIN_ROOT/unimoduleLisitedeDeviceinfo.xcodeproj" \
    -scheme unimoduleLisitedeDeviceinfo -configuration Debug -sdk "$SDK" \
    -destination "generic/platform=$([ "$SDK" = iphoneos ] && echo iOS || echo 'iOS Simulator')" \
    -derivedDataPath "$PLUGIN_ROOT/build/$SDK" \
    CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=NO build
done

OUTPUT="$PLUGIN_ROOT/build/unimoduleLisitedeDeviceinfo.xcframework"
if [ -d "$OUTPUT" ]; then
  rm -rf "$OUTPUT"
fi
xcodebuild -create-xcframework \
  -framework "$PLUGIN_ROOT/build/iphoneos/Build/Products/Debug-iphoneos/unimoduleLisitedeDeviceinfo.framework" \
  -framework "$PLUGIN_ROOT/build/iphonesimulator/Build/Products/Debug-iphonesimulator/unimoduleLisitedeDeviceinfo.framework" \
  -output "$OUTPUT"
