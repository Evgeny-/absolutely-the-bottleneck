#!/bin/bash
# Builds Bottleneck.app and installs it in ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"

app=build/Bottleneck.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14" Sources/*.swift -o "$app/Contents/MacOS/bottleneck"

# macOS plays a notification's sound only from the app's own folder.
cp /System/Library/Sounds/*.aiff "$app/Contents/Resources/"

set=build/AppIcon.iconset
rm -rf "$set" && mkdir -p "$set"
"$app/Contents/MacOS/bottleneck" --icon build/icon.png
for s in 16 32 128 256 512; do
	sips -z $s $s build/icon.png --out "$set/icon_${s}x$s.png" >/dev/null
	sips -z $((s * 2)) $((s * 2)) build/icon.png --out "$set/icon_${s}x$s@2x.png" >/dev/null
done
iconutil -c icns "$set" -o "$app/Contents/Resources/AppIcon.icns"

cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
	<key>CFBundleIdentifier</key><string>io.github.evgeny-.bottleneck</string>
	<key>CFBundleName</key><string>Bottleneck</string>
	<key>CFBundleExecutable</key><string>bottleneck</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>LSMinimumSystemVersion</key><string>14.0</string>
	<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"

# Move, don't copy: with two copies around, macOS may open the other one at login.
mkdir -p ~/Applications
rm -rf ~/Applications/Bottleneck.app
mv "$app" ~/Applications/
echo "Installed ~/Applications/Bottleneck.app"
