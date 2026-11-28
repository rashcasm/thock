#!/bin/bash
# Builds Thock.app. Run `./build.sh install` to also copy it to /Applications and open it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=build/Thock.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Thock "$APP/Contents/MacOS/Thock"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Thock</string>
    <key>CFBundleDisplayName</key><string>Thock</string>
    <key>CFBundleIdentifier</key><string>local.thock.app</string>
    <key>CFBundleExecutable</key><string>Thock</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signature unless SIGN_ID names a real identity. With ad-hoc signing,
# macOS forgets the Input Monitoring permission every time you rebuild.
# Use the local self-signed "Thock Local Signing" identity when present, so the
# Input Monitoring permission survives rebuilds.
if [[ -z "${SIGN_ID:-}" ]]; then
    SIGN_ID=$(security find-identity -p codesigning 2>/dev/null | awk '/"Thock Local Signing"/ {print $2; exit}')
fi
codesign --force --sign "${SIGN_ID:--}" --identifier local.thock.app "$APP"
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x Thock 2>/dev/null || true
    rm -rf /Applications/Thock.app
    cp -R "$APP" /Applications/
    open /Applications/Thock.app
    echo "Installed to /Applications/Thock.app"
fi
