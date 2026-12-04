#!/bin/zsh
set -eu
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
swift build -c release
mkdir -p dist/RESTmate.app/Contents/{MacOS,Resources}
cp Resources/AppIcon.icns dist/RESTmate.app/Contents/Resources/
cp .build/release/RESTmate dist/RESTmate.app/Contents/MacOS/
cat > dist/RESTmate.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.RESTmate</string><key>CFBundleName</key><string>RESTmate</string><key>CFBundleIconFile</key><string>AppIcon.icns</string><key>CFBundleExecutable</key><string>RESTmate</string><key>CFBundlePackageType</key><string>APPL</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict></dict></plist>
PLIST
codesign --force --sign "${SIGNING_IDENTITY:--}" --entitlements RESTmate.entitlements dist/RESTmate.app
