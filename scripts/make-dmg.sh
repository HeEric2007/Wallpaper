#!/bin/bash
# Builds build/Wallpaper.dmg, the installer people download from the Releases page.
# Uses dmgbuild, which is installed into .build and nowhere else.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh

tools=.build/dmg-tools
if [[ ! -x $tools/bin/dmgbuild ]]; then
  python3 -m venv "$tools"
  "$tools/bin/pip" install --quiet --disable-pip-version-check dmgbuild==2.0.0
fi
rm -f build/Wallpaper.dmg
# Installer.swift looks for this volume name.
"$tools/bin/dmgbuild" -s scripts/dmg-settings.py "Install Wallpaper" build/Wallpaper.dmg > /dev/null
echo "Built build/Wallpaper.dmg ($(du -h build/Wallpaper.dmg | cut -f1 | tr -d ' '))"
