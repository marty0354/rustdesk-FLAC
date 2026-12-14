#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
lib=${1:?Provide the original ARM64 librustdesk.dylib from Mini 625b371}
expected=1dbcdda03c86b46bac26efe6044ca2d031adfdb2fed87a5e50ece63814740400
[[ $(shasum -a 256 "$lib" | cut -d ' ' -f1) == "$expected" ]] || { echo "Wrong bridge version"; exit 1; }
app="out/Mini Idle.app"
dest="$app/Contents"
mkdir -p "$dest/MacOS" "$dest/Frameworks"
cp "$lib" "$dest/Frameworks/librustdesk.dylib"
cp Info.plist "$dest/Info.plist"
bin="$dest/MacOS/MiniIdle"
clang -arch arm64 -mmacosx-version-min=12.0 -fobjc-arc -fblocks -O2 main.m -framework Cocoa -framework QuartzCore -framework CoreGraphics -o "$bin"
[[ $(lipo -archs "$bin") == arm64 ]]
otool -L "$bin"
if otool -L "$bin" | grep -q librustdesk; then exit 1; fi
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ $(uname -m) == arm64 ]]; then "$bin" --smoke-test; fi
ditto -c -k --keepParent "$app" out/Mini-Idle-arm64.zip
