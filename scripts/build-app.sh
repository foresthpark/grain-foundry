#!/bin/zsh
# Builds dist/Grain Foundry.app (Apple Silicon, ad-hoc signed) for local testing.
set -euo pipefail
cd "${0:A:h}/.."

VERSION="${VERSION:-0.1.0}"
APP="dist/Grain Foundry.app"

swift build -c release --arch arm64 --product GrainFoundryApp
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"
cp .build/arm64-apple-macosx/release/GrainFoundryApp "$APP/Contents/MacOS/GrainFoundry"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleExecutable</key><string>GrainFoundry</string>
    <key>CFBundleIdentifier</key><string>com.doubletreestudios.GrainFoundry</string>
    <key>CFBundleName</key><string>Grain Foundry</string>
    <key>CFBundleDisplayName</key><string>Grain Foundry</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.photography</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>Copyright © 2026 Double Tree Studio Inc. MIT License. Film looks are downloaded separately: RawTherapee Film Simulation Collection by Pat David, Pavlov Dmitry and Michael Ezra, CC BY-SA 4.0. Not affiliated with Capture One.</string>
</dict>
</plist>
PLIST

# Ad-hoc signature: enough to run on this Mac; distribution needs a Developer ID and notarization.
codesign --force --sign - "$APP"
echo "Built $APP"
