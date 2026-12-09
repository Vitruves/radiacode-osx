#!/bin/bash
# Builds Radiactive.app (release, Apple Silicon and Intel, signed ad hoc) at the root of the package.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64 --arch x86_64 --product Radiactive
BIN_DIR=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)

APP=Radiactive.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Radiactive" "$APP/Contents/MacOS/Radiactive"
cp -R Sources/RadiacodeKit/Resources/OpenGamma "$APP/Contents/Resources/"
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
# Translations: the source strings are French, en.lproj holds the English table.
cp -R Resources/en.lproj Resources/fr.lproj "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Radiactive</string>
    <key>CFBundleDisplayName</key><string>Radiactive</string>
    <key>CFBundleIdentifier</key><string>local.radiactive-osx</string>
    <key>CFBundleDevelopmentRegion</key><string>fr</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>fr</string></array>
    <key>CFBundleExecutable</key><string>Radiactive</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>2.1.1</string>
    <key>CFBundleVersion</key><string>4</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>Protocole USB d'après radiacode (MIT, Maxim Andreev).</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $(pwd)/$APP"
