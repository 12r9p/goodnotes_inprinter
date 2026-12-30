#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="GoodNotes Inprinter"
EXECUTABLE_NAME="GoodNotesInprinter"
SHARE_EXECUTABLE_NAME="GoodNotesInprinterShare"
BUNDLE_ID="com.12r9p.goodnotes-inprinter"
SHARE_BUNDLE_ID="com.12r9p.goodnotes-inprinter.share-extension"
URL_SCHEME="goodnotes-inprinter"
VERSION="${1:-1.0.0}"
VERSION="${VERSION#v}"

DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
APPEX_DIR="$APP_DIR/Contents/PlugIns/$SHARE_EXECUTABLE_NAME.appex"
ZIP_PATH="$DIST_DIR/GoodNotesInprinter.app.zip"

echo "==> Building $APP_NAME v$VERSION (release)..."
cd "$ROOT_DIR"
# shellcheck disable=SC2086
swift build -c release ${SWIFT_BUILD_FLAGS:-}

# shellcheck disable=SC2086
BIN_DIR="$(swift build -c release ${SWIFT_BUILD_FLAGS:-} --show-bin-path)"
BIN_PATH="$BIN_DIR/$EXECUTABLE_NAME"
SHARE_BIN_PATH="$BIN_DIR/$SHARE_EXECUTABLE_NAME"

if [ ! -f "$BIN_PATH" ]; then
    echo "Error: Binary not found at $BIN_PATH" >&2
    exit 1
fi
if [ ! -f "$SHARE_BIN_PATH" ]; then
    echo "Error: Share Extension binary not found at $SHARE_BIN_PATH" >&2
    exit 1
fi

rm -rf "$APP_DIR" "$ZIP_PATH"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
mkdir -p "$APPEX_DIR/Contents/MacOS" "$APPEX_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/$EXECUTABLE_NAME"
chmod +x "$APP_DIR/Contents/MacOS/$EXECUTABLE_NAME"

cp "$SHARE_BIN_PATH" "$APPEX_DIR/Contents/MacOS/$SHARE_EXECUTABLE_NAME"
chmod +x "$APPEX_DIR/Contents/MacOS/$SHARE_EXECUTABLE_NAME"

# メインアプリの Info.plist
cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>ja</string>
    <key>CFBundleExecutable</key>
    <string>$EXECUTABLE_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>CFBundleURLName</key>
            <string>$BUNDLE_ID</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>$URL_SCHEME</string>
            </array>
        </dict>
    </array>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>PDF Document</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>com.adobe.pdf</string>
            </array>
        </dict>
    </array>
    <key>NSServices</key>
    <array>
        <dict>
            <key>NSMenuItem</key>
            <dict>
                <key>default</key>
                <string>A3製版 (GoodNotes Inprinter)</string>
            </dict>
            <key>NSMessage</key>
            <string>imposePDFService</string>
            <key>NSPortName</key>
            <string>$EXECUTABLE_NAME</string>
            <key>NSSendFileTypes</key>
            <array>
                <string>com.adobe.pdf</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

# Share Extension (.appex) の Info.plist（Preview.app などの共有メニューに表示）
cat > "$APPEX_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>ja</string>
    <key>CFBundleDisplayName</key>
    <string>A3製版 (GoodNotes Inprinter)</string>
    <key>CFBundleExecutable</key>
    <string>$SHARE_EXECUTABLE_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$SHARE_BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>A3製版 (GoodNotes Inprinter)</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionAttributes</key>
        <dict>
            <key>NSExtensionActivationRule</key>
            <string>SUBQUERY (
                extensionItems,
                \$extensionItem,
                SUBQUERY (
                    \$extensionItem.attachments,
                    \$attachment,
                    ANY \$attachment.registeredTypeIdentifiers UTI-CONFORMS-TO "com.adobe.pdf"
                ).@count &gt;= 1
            ).@count &gt;= 1</string>
        </dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.share-services</string>
        <key>NSExtensionPrincipalClass</key>
        <string>ShareViewController</string>
    </dict>
</dict>
</plist>
EOF

# Share Extension 用 entitlements（macOS の Share Extension は app-sandbox が必要）
SHARE_ENTITLEMENTS="$DIST_DIR/share.entitlements"
cat > "$SHARE_ENTITLEMENTS" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
</dict>
</plist>
EOF

echo "==> Ad-hoc code signing Share Extension & App..."
codesign --force --sign - --entitlements "$SHARE_ENTITLEMENTS" "$APPEX_DIR"
rm -f "$SHARE_ENTITLEMENTS"
codesign --force --sign - "$APP_DIR"

echo "==> Creating release zip..."
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

echo "==> Done!"
echo "  App:   $APP_DIR"
echo "  Appex: $APPEX_DIR"
echo "  Zip:   $ZIP_PATH"
