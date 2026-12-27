#!/bin/bash
# Builds build/Wallpaper.dmg, the file people download from the Releases page.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh

staging="$(mktemp -d)"
trap 'rm -r "$staging"' EXIT
cp -R build/Wallpaper.app "$staging/"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -volname Wallpaper -srcfolder "$staging" -format UDZO -ov build/Wallpaper.dmg
echo "Built build/Wallpaper.dmg ($(du -h build/Wallpaper.dmg | cut -f1 | tr -d ' '))"
