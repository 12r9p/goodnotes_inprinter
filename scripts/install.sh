#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="GoodNotes Inprinter"
VERSION="${1:-1.0.0}"

"$ROOT_DIR/scripts/build_app.sh" "$VERSION"

SRC_APP="$ROOT_DIR/dist/$APP_NAME.app"
DEST_APP="/Applications/$APP_NAME.app"

echo "==> Installing to $DEST_APP..."
rm -rf "$DEST_APP"
cp -R "$SRC_APP" "$DEST_APP"
xattr -dr com.apple.quarantine "$DEST_APP" 2>/dev/null || true

echo "==> Launching $APP_NAME..."
open -a "$DEST_APP"

echo "==> Installed! メニューバーに常駐し、Finderの右クリックメニュー（クイックアクション）にも登録されます。"
