#!/bin/bash
# Builds build/Wallpaper.app for Apple Silicon and Intel. Needs only the Xcode Command Line Tools.
# Pass --native to build for this Mac only, which is faster.
set -euo pipefail
cd "$(dirname "$0")/.."

archs=(arm64 x86_64)
[[ "${1:-}" == --native ]] && archs=("$(uname -m)")
binaries=()
for arch in "${archs[@]}"; do
  options=(-c release --product Wallpaper --triple "$arch-apple-macosx13.0")
  swift build "${options[@]}"
  binaries+=("$(swift build "${options[@]}" --show-bin-path)/Wallpaper")
done

app=build/Wallpaper.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
lipo -create -output "$app/Contents/MacOS/Wallpaper" "${binaries[@]}"
strip -x "$app/Contents/MacOS/Wallpaper" 2>/dev/null
cp scripts/Info.plist "$app/Contents/Info.plist"
cp scripts/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
echo "Built $app ($(lipo -archs "$app/Contents/MacOS/Wallpaper"))"
