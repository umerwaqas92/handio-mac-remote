#!/bin/bash
# Puts Handio.app together: make-app.sh <Handio.app> <built program>
set -eu
cd "$(dirname "$0")"
app=$1
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp icon/Palm.icns icon/Assets.car "$app/Contents/Resources/"
cp -f "$2" "$app/Contents/MacOS/Handio"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Handio</string>
<key>CFBundleDisplayName</key><string>Handio</string>
<key>CFBundleIdentifier</key><string>local.palm.remote.mac</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Palm</string>
<key>CFBundleIconName</key><string>Palm</string>
<key>CFBundleExecutable</key><string>Handio</string>
<key>CFBundleShortVersionString</key><string>0.8</string>
<key>CFBundleVersion</key><string>8</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Connect to your paired phone over Wi-Fi.</string>
</dict></plist>
PLIST
