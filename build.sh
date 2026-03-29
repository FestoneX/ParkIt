#!/bin/bash
set -e

echo "🅿️  Building ParkIt..."

cd "$(dirname "$0")"

# Kill existing instance
pkill -f "ParkIt.app" 2>/dev/null || true
sleep 0.3

# Clean old bundle
rm -rf ParkIt.app

# Compile
swiftc \
  -sdk $(xcrun --sdk macosx --show-sdk-path) \
  -target arm64-apple-macosx15.0 \
  -framework AppKit \
  -framework SwiftUI \
  -parse-as-library \
  -O \
  -o ParkIt \
  Notchy/BotdockApp.swift \
  Notchy/Models.swift \
  Notchy/ThoughtStore.swift \
  Notchy/CarView.swift \
  Notchy/LotViews.swift \
  Notchy/LotPanelContent.swift \
  Notchy/AppDelegate.swift \
  Notchy/NotchWindow.swift \
  Notchy/TerminalPanel.swift \
  2>&1 | grep "error:" && exit 1 || true

# Create .app bundle
mkdir -p ParkIt.app/Contents/MacOS
mkdir -p ParkIt.app/Contents/Resources
mv ParkIt ParkIt.app/Contents/MacOS/ParkIt

# Copy resources
cp Notchy/LotLayout.json ParkIt.app/Contents/Resources/
cp Notchy/car_white.png ParkIt.app/Contents/Resources/ 2>/dev/null || true
cp Notchy/car_base.png ParkIt.app/Contents/Resources/ 2>/dev/null || true
cp Notchy/tree_large.png ParkIt.app/Contents/Resources/ 2>/dev/null || true
cp Notchy/tree_small.png ParkIt.app/Contents/Resources/ 2>/dev/null || true

cat > ParkIt.app/Contents/Info.plist << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key>
    <string>ParkIt</string>
    <key>CFBundleExecutable</key>
    <string>ParkIt</string>
    <key>CFBundleIdentifier</key>
    <string>com.parkit.app</string>
    <key>CFBundleName</key>
    <string>ParkIt</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "✅ ParkIt.app built!"
echo "   Run with: open ParkIt.app"
