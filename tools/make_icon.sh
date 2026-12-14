#!/bin/bash
# Redraws Resources/AppIcon.icns and docs/icon.png from tools/make_icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
swift tools/make_icon.swift "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
cp "$TMP/AppIcon.iconset/icon_256x256@2x.png" docs/icon.png
echo "Wrote Resources/AppIcon.icns and docs/icon.png"
