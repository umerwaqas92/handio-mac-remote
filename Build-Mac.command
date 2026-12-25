#!/bin/bash
# Builds Handio for this Mac, puts it in ~/Applications and opens it.
set -eu
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/go/bin:$PATH"
if ! xcode-select -p >/dev/null 2>&1; then
  xcode-select --install
  echo "Apple's tools are installing. When that finishes, run this again."; exit 1
fi
if ! command -v go >/dev/null; then
  echo "Handio needs Go. Install it from https://go.dev/dl/ and run this again."
  open https://go.dev/dl/; exit 1
fi
echo "Building Handio. The first time can take a minute…"
export MACOSX_DEPLOYMENT_TARGET=14.0 CGO_ENABLED=1 CGO_CFLAGS="-O2 -fblocks"
id=local.palm.remote.mac
app="$HOME/Applications/Handio.app"
new=$(mktemp -d); trap 'rm -rf "$new"' EXIT
go build -buildvcs=false -trimpath -ldflags="-s -w" -o "$new/Handio" .

# Only touch the installed copy once the new one has built.
pkill -x Handio || true
pkill -x Palm || true
# Handio used to be called Palm. Rename that copy instead of leaving two apps.
old="$HOME/Applications/Palm.app"
if [ -e "$old" ] && [ ! -e "$app" ]; then mv "$old" "$app"; rm -f "$app/Contents/MacOS/Palm"; fi
# What macOS remembers permissions by.
identity() { codesign -d -r- "$app" 2>/dev/null | grep designated || true; }
before=$(identity)
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp icon/Palm.icns icon/Assets.car "$app/Contents/Resources/"
mv -f "$new/Handio" "$app/Contents/MacOS/Handio"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Handio</string>
<key>CFBundleDisplayName</key><string>Handio</string>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Palm</string>
<key>CFBundleIconName</key><string>Palm</string>
<key>CFBundleExecutable</key><string>Handio</string>
<key>CFBundleShortVersionString</key><string>0.7</string>
<key>CFBundleVersion</key><string>7</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Connect to your paired phone over Wi-Fi.</string>
</dict></plist>
PLIST
# With a developer certificate every build counts as the same app, so permissions stick.
# Without one, macOS treats each build as new and asks again.
cert=$(security find-identity -v -p codesigning | awk '/"(Apple Development|Developer ID Application)/{print $2; exit}')
if [ -z "$cert" ] || ! codesign --force --sign "$cert" "$app"; then codesign --force --sign - "$app"; fi
codesign --verify "$app"
if [ "$before" != "$(identity)" ]; then
  # Permissions given to the old build look turned on but do not work. Clear them so macOS asks properly.
  for p in Accessibility ScreenCapture PostEvent; do tccutil reset $p $id >/dev/null || echo "Could not reset $p. In System Settings, remove Handio from that list and allow it again."; done
fi
touch "$app" # refreshes the icon in Finder
open "$app"
echo "Done. Handio is open. Next time, open it from the Applications folder in your home folder."
