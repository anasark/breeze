#!/bin/bash
# Builds Breeze and installs it into /Applications, replacing any older copy.
# Needs only the Xcode command line tools.
set -euo pipefail
cd "$(dirname "$0")"

TARGET=arm64-apple-macos14.0
APP="build/Breeze.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# The SMC access is plain C, shared by the app (reads sensors) and the helper (sets the fan).
clang -c -O2 -target $TARGET Sources/SMC/smc.c -o build/smc.o
SWIFTC=(swiftc -O -swift-version 5 -target $TARGET -import-objc-header Sources/SMC/smc.h)
"${SWIFTC[@]}" Sources/Shared/*.swift Sources/Helper/*.swift build/smc.o -framework IOKit \
    -o "$APP/Contents/Resources/breeze-helper"
"${SWIFTC[@]}" -parse-as-library Sources/Shared/*.swift Sources/App/*.swift build/smc.o -framework IOKit \
    -o "$APP/Contents/MacOS/Breeze"
rm build/smc.o

codesign --force --sign - "$APP/Contents/Resources/breeze-helper"
codesign --force --sign - "$APP"

# Two files for a GitHub release:
#   Breeze.dmg  the download people open and drag to Applications
#   Breeze.zip  what the one-line installer (docs/get.sh) fetches
ditto -c -k --keepParent "$APP" build/Breeze.zip

STAGE="$(mktemp -d)"
ditto "$APP" "$STAGE/Breeze.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Breeze" -srcfolder "$STAGE" -ov -format UDZO -quiet build/Breeze.dmg
rm -rf "$STAGE"

if [ "${1:-}" = "--no-install" ]; then
    echo "Built $APP"
    echo "Release files: build/Breeze.dmg and build/Breeze.zip"
    exit 0
fi

# Quit the running copy first so the new one can take its place.
pkill -x Breeze 2>/dev/null || true
sleep 1

rm -rf /Applications/Breeze.app
ditto "$APP" /Applications/Breeze.app
open /Applications/Breeze.app
echo "Installed /Applications/Breeze.app"
echo "Release files: build/Breeze.dmg and build/Breeze.zip"
