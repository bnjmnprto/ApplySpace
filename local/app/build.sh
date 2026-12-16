#!/bin/bash
# Build "Career Ops.app" (native SwiftUI dashboard) and install it to ~/Applications,
# with a Desktop alias. No Xcode project needed.
set -euo pipefail

if [[ ${1-} != "" && ${1-} != "--build-only" ]] || [[ $# -gt 1 ]]; then
    echo "Usage: $0 [--build-only]" >&2
    exit 2
fi
cd "$(dirname "$0")"
APP="ApplySpace.app"
BUILD=build
rm -rf "$BUILD" && mkdir -p "$BUILD/$APP/Contents/MacOS" "$BUILD/$APP/Contents/Resources" "$BUILD/icon.iconset"

# Icon
swiftc -O icon/make-icon.swift -o "$BUILD/make-icon"
"$BUILD/make-icon" "$BUILD/icon-1024.png" >/dev/null
for s in 16 32 128 256 512; do
  sips -z $s $s "$BUILD/icon-1024.png" --out "$BUILD/icon.iconset/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2)); sips -z $d $d "$BUILD/icon-1024.png" --out "$BUILD/icon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$BUILD/icon.iconset" -o "$BUILD/$APP/Contents/Resources/AppIcon.icns"

# App
swiftc -parse-as-library -O -swift-version 5 -target arm64-apple-macos14.4 src/*.swift -o "$BUILD/$APP/Contents/MacOS/ApplySpace"
cat > "$BUILD/$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>ApplySpace</string>
<key>CFBundleDisplayName</key><string>ApplySpace</string>
<key>CFBundleIdentifier</key><string>com.benjaminprieto.applyspace</string>
<key>CFBundleExecutable</key><string>ApplySpace</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.4</string>
<key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
<key>NSCalendarsWriteOnlyAccessUsageDescription</key><string>Add only the application event you explicitly confirm to your default calendar. ApplySpace does not read your existing calendar events.</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
cp ../../LICENSE "$BUILD/$APP/Contents/Resources/UPSTREAM-LICENSE.txt"
cp ../../docs/applyspace/THIRD_PARTY_NOTICES.md "$BUILD/$APP/Contents/Resources/THIRD_PARTY_NOTICES.md"
codesign --force --sign - "$BUILD/$APP" >/dev/null 2>&1
codesign --verify --deep --strict "$BUILD/$APP"
echo "built $(pwd)/$BUILD/$APP"

if [[ ${1-} == "--build-only" ]]; then
    exit 0
fi

# Install
mkdir -p "$HOME/Applications"
if [ -d "$HOME/Applications/$APP" ]; then
 mkdir -p ../../local/checkpoints
 COPYFILE_DISABLE=1 tar -czf "../../local/checkpoints/ApplySpace-before-install-$(date +%s).tgz" -C "$HOME/Applications" "$APP"
 rm -rf "$HOME/Applications/$APP"
fi
cp -R "$BUILD/$APP" "$HOME/Applications/$APP"
touch "$HOME/Applications/$APP"
# Desktop shortcut (a Finder alias keeps the custom icon)
rm -f "$HOME/Desktop/ApplySpace" "$HOME/Desktop/ApplySpace alias"
osascript -e "tell application \"Finder\" to make alias file to (POSIX file \"$HOME/Applications/$APP\") at (path to desktop folder)" \
  -e "tell application \"Finder\" to set name of result to \"ApplySpace\"" >/dev/null 2>&1 \
  || ln -sf "$HOME/Applications/$APP" "$HOME/Desktop/ApplySpace"
echo "installed to $HOME/Applications/$APP (+ Desktop shortcut)"
