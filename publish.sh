#!/bin/bash
# Puts the app in build/ where installed copies look for updates: MiniIsland.zip and version.json at the root of this repository.
# Usage: ./build.sh && ./publish.sh "What is new, one line". Then commit and push both files together.
set -euo pipefail
cd "$(dirname "$0")"
NOTES=${1:?one line on what is new}
codesign --verify --deep --strict build/MiniIsland.app
ditto -c -k --norsrc --noextattr --keepParent build/MiniIsland.app MiniIsland.zip
V=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' build/MiniIsland.app/Contents/Info.plist)
S=$(shasum -a 256 MiniIsland.zip | cut -d' ' -f1)
python3 -c 'import json,sys; print(json.dumps(dict(version=sys.argv[1], sha256=sys.argv[2], notes=sys.argv[3]), ensure_ascii=False))' "$V" "$S" "$NOTES" > version.json
cat version.json
