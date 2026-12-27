#!/bin/bash
# Builds build/Wallpaper.app. Needs only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Wallpaper

app=build/Wallpaper.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Wallpaper" "$app/Contents/MacOS/Wallpaper"
strip -x "$app/Contents/MacOS/Wallpaper"
cp scripts/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "Built $app"
