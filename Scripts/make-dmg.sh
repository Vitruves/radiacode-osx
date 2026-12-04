#!/bin/bash
# Builds Radiacode.app and packs it into Radiacode.dmg, with a shortcut to /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

Scripts/build-app.sh

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R Radiacode.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

rm -f Radiacode.dmg
hdiutil create -volname Radiacode -srcfolder "$STAGE" -format UDZO -ov Radiacode.dmg
echo "Built $(pwd)/Radiacode.dmg"
