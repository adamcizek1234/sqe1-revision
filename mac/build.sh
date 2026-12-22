#!/bin/bash
# Builds dist/SQE1 Revision.app, dist/SQE1-Revision.dmg and the signed update files.
set -euo pipefail
cd "$(dirname "$0")/.."; unset SDKROOT; . mac/config.sh
SDK=$(xcrun --sdk macosx --show-sdk-path); TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
python3 build.py > "$TMP/build.log" || { cat "$TMP/build.log"; exit 1; }
xcrun swiftc -O -sdk "$SDK" mac/sign.swift -o "$TMP/sign"
[ "${1:-}" = "--new-key" ] || [ -f "$KEY" ] || { echo "No signing key at $KEY. Copies already installed only accept updates signed with it. For a first build, run: mac/build.sh --new-key"; exit 1; }
PUB=$("$TMP/sign" key "$KEY")
rm -rf dist; APP="dist/SQE1 Revision.app/Contents"; mkdir -p "$APP/MacOS" "$APP/Resources" "$TMP/i.iconset"
for arch in arm64 x86_64; do xcrun swiftc -O -swift-version 5 -sdk "$SDK" -target $arch-apple-macosx12.0 mac/main.swift -o "$TMP/$arch"; done
lipo -create "$TMP/arm64" "$TMP/x86_64" -output "$APP/MacOS/SQE1 Revision"
xcrun swiftc -sdk "$SDK" mac/icon.swift -o "$TMP/icon"; "$TMP/icon" "$TMP/i.iconset"; iconutil -c icns "$TMP/i.iconset" -o "$APP/Resources/icon.icns"
cp index.html "$APP/Resources/index.html"
cat > "$APP/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>SQE1 Revision</string>
<key>CFBundleExecutable</key><string>SQE1 Revision</string>
<key>CFBundleIdentifier</key><string>app.sqe1revision.mac</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$BUILD</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.education</string>
<key>NSHighResolutionCapable</key><true/>
<key>SQEShell</key><integer>$SHELL_VERSION</integer>
<key>SQEPublicKey</key><string>$PUB</string>
<key>SQEFeed</key><string>https://github.com/$REPO/releases/latest/download/update.json</string>
<key>SQEReplies</key><string>https://raw.githubusercontent.com/$REPO/main/flags/replies.json</string>
<key>SQEPage</key><string>https://github.com/$REPO/releases/latest</string>
</dict></plist>
P
codesign --force --options runtime --sign - "dist/SQE1 Revision.app"
codesign --verify --strict "dist/SQE1 Revision.app"
cp index.html dist/index.html
"$TMP/sign" release "$KEY" dist/index.html "$BUILD" "$VERSION" "$MIN_SHELL" > dist/update.json
mkdir "$TMP/dmg"; cp -R "dist/SQE1 Revision.app" "$TMP/dmg/"; ln -s /Applications "$TMP/dmg/Applications"
hdiutil create -quiet -volname "SQE1 Revision" -srcfolder "$TMP/dmg" -fs HFS+ -format UDZO dist/SQE1-Revision.dmg
echo "Built version $VERSION (build $BUILD)"; ls -lh dist
