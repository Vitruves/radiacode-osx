#!/bin/bash
# Builds Radiactive.app and packs it into Radiactive.dmg, with a shortcut to /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

Scripts/build-app.sh

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R Radiactive.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

rm -f Radiactive.dmg
hdiutil create -volname Radiactive -srcfolder "$STAGE" -format UDZO -ov Radiactive.dmg
echo "Built $(pwd)/Radiactive.dmg"
