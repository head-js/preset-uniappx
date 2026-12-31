#!/bin/bash
# Build this PoC plugin from HBuilderX's local resource export, not debug-base caches.
# No generated Swift sources or framework binaries are committed.
set -euo pipefail

PLUGIN_ROOT="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"
EXPORTED_SRC="$REPO_ROOT/unpackage/resources/app-ios/uni_modules/preset-permission/utssdk/app-ios/src"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

if [ ! -f "$EXPORTED_SRC/index.swift" ]; then
  echo "error: export iOS appResource in HBuilderX before building the plugin" >&2
  exit 1
fi

for SDK in iphoneos iphonesimulator; do
  xcodebuild -quiet -onlyUsePackageVersionsFromResolvedFile \
    -project "$PLUGIN_ROOT/unimodulePresetPermission.xcodeproj" \
    -scheme unimodulePresetPermission -configuration Debug -sdk "$SDK" \
    -destination "generic/platform=$([ "$SDK" = iphoneos ] && echo iOS || echo 'iOS Simulator')" \
    -derivedDataPath "$PLUGIN_ROOT/build/$SDK" \
    -clonedSourcePackagesDirPath "$PLUGIN_ROOT/build/SourcePackages" \
    CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=NO build
  for bundle in "$PLUGIN_ROOT/build/$SDK/Build/Products/Debug-$SDK/"*.bundle; do
    [ -d "$bundle" ] || continue
    cp -R "$bundle" "$PLUGIN_ROOT/build/$SDK/Build/Products/Debug-$SDK/unimodulePresetPermission.framework/"
  done
done

OUTPUT="$PLUGIN_ROOT/build/unimodulePresetPermission.xcframework"
if [ -d "$OUTPUT" ]; then
  rm -rf "$OUTPUT"
fi
xcodebuild -create-xcframework \
  -framework "$PLUGIN_ROOT/build/iphoneos/Build/Products/Debug-iphoneos/unimodulePresetPermission.framework" \
  -framework "$PLUGIN_ROOT/build/iphonesimulator/Build/Products/Debug-iphonesimulator/unimodulePresetPermission.framework" \
  -output "$OUTPUT"
