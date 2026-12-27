#!/bin/bash
# Runs the tests. Works with full Xcode or with only the Command Line Tools installed.
set -euo pipefail
cd "$(dirname "$0")/.."
flags=()
clt=/Library/Developer/CommandLineTools/Library/Developer
if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools ]]; then
  flags=(-Xswiftc -F -Xswiftc "$clt/Frameworks"
         -Xlinker -F -Xlinker "$clt/Frameworks"
         -Xlinker -rpath -Xlinker "$clt/Frameworks"
         -Xlinker -rpath -Xlinker "$clt/usr/lib")
fi
exec swift test ${flags[@]+"${flags[@]}"} "$@"
