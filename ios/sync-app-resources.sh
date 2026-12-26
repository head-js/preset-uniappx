#!/bin/bash
# Sync exported uni-app x resources into the iOS host project.
# Usage: ./sync-app-resources.sh   (run from repo root or anywhere)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APPID=$(grep -m1 '"appid"' "$REPO_ROOT/manifest.json" | sed 's/.*"appid"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')
SRC="$REPO_ROOT/unpackage/resources/app-ios/$APPID"
DST="$REPO_ROOT/ios/PresetApp/PresetApp/uni-app-x/apps/$APPID"

if [ ! -d "$SRC/www" ]; then
  echo "error: $SRC/www not found. Run first:"
  echo "  /Applications/HBuilderX.app/Contents/MacOS/cli publish app-ios --type appResource --project $REPO_ROOT"
  exit 1
fi

mkdir -p "$(dirname "$DST")"
rm -rf "$DST"
cp -R "$SRC" "$DST"
echo "synced $SRC -> $DST"
