#!/bin/bash
# Build CareerOpsMonitor.app from src/ (no Xcode project needed).
set -euo pipefail

if [[ ${1-} != "" && ${1-} != "--build-only" ]] || [[ $# -gt 1 ]]; then
    echo "Usage: $0 [--build-only]" >&2
    exit 2
fi
cd "$(dirname "$0")"
APP="ApplySpace Monitor.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -parse-as-library -O -target arm64-apple-macos14.0 src/*.swift ../app/src/Model.swift ../app/src/MatchModel.swift ../app/src/Metrics.swift ../app/src/PriorityTone.swift ../app/src/Theme.swift ../app/src/Brand.swift ../app/src/Workspace.swift ../app/src/SearchControls.swift -o "$APP/Contents/MacOS/CareerOpsMonitor"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>ApplySpace Monitor</string>
<key>CFBundleIdentifier</key><string>com.benjaminprieto.applyspace.monitor</string>
<key>CFBundleExecutable</key><string>CareerOpsMonitor</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
cp "../app/build/ApplySpace.app/Contents/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp ../../LICENSE "$APP/Contents/Resources/UPSTREAM-LICENSE.txt"
codesign --force --sign - "$APP" >/dev/null 2>&1
codesign --verify --deep --strict "$APP"
echo "built $(pwd)/$APP"
if [[ ${1-} == "--build-only" ]]; then
    exit 0
fi

# Existing personal data and credential associations remain outside the bundle.
mkdir -p "$HOME/Applications"
if [ -d "$HOME/Applications/$APP" ]; then
 COPYFILE_DISABLE=1 tar -czf "../../local/checkpoints/ApplySpace-Monitor-before-install-$(date +%s).tgz" -C "$HOME/Applications" "$APP"
 rm -rf "$HOME/Applications/$APP"
fi
cp -R "$APP" "$HOME/Applications/$APP"
echo "installed $HOME/Applications/$APP"
