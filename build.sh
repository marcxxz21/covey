#!/bin/bash
# Builds dist/Covey.app. Pass --run to launch it afterwards.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
app=dist/Covey.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp "$(swift build -c release --show-bin-path)/Covey" "$app/Contents/MacOS/"
strip -S "$app/Contents/MacOS/Covey"   # debugging notes, which name folders on this Mac
cp Info.plist "$app/Contents/"
cp Resources/Covey.icns Resources/Bird*.heic THIRD_PARTY_LICENSES.txt "$app/Contents/Resources/"
# arm64e because /usr/bin/perl, which loads this, is arm64e.
helper="$app/Contents/Frameworks/libCoveyNowPlaying.dylib"
clang -dynamiclib -fobjc-arc -O2 -Wno-objc-method-access -mmacosx-version-min=14.0 \
    -arch arm64 -arch arm64e -framework Foundation -o "$helper" Helper/NowPlaying.m
codesign --force --sign - "$helper"
codesign --force --sign - "$app"
echo "Built $PWD/$app"

if [[ "${1:-}" == "--run" ]]; then
    pkill -x Covey && sleep 0.5 || true
    open "$app"
fi
