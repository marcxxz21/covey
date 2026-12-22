#!/bin/bash
# Builds Covey and packs it into dist/Covey-<version>.dmg, with a shortcut to Applications.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
dmg="dist/Covey-$version.dmg"
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto dist/Covey.app "$staging/Covey.app"
ln -s /Applications "$staging/Applications"
rm -f "$dmg"
hdiutil create -quiet -volname Covey -srcfolder "$staging" -format UDZO "$dmg"
echo "Packed $dmg"
