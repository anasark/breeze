#!/bin/bash
# Downloads the latest Breeze release and installs it into /Applications.
#
#   curl -fsSL https://breeze.anasabdur.com/get.sh | bash
#
set -euo pipefail

URL="${BREEZE_ZIP_URL:-https://github.com/anasark/breeze/releases/latest/download/Breeze.zip}"

fail() { echo "Breeze: $1" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "this app only runs on macOS."
[ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = "1" ] || fail "this build needs a Mac with Apple silicon (M1 or newer)."
MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
[ "$MAJOR" -ge 14 ] || fail "macOS 14 or later is required (this Mac has $(sw_vers -productVersion))."

# Breeze sets the fan speed, so a Mac without a fan (every MacBook Air) has nothing for it to do.
MODEL="$(system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Model Name/ {print $2; exit}')"
case "$MODEL" in
    *"MacBook Air"*) fail "this $MODEL has no fan, so there is nothing for Breeze to control. Breeze needs a MacBook Pro or another Mac with a fan." ;;
esac

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Downloading Breeze…"
curl -fsSL "$URL" -o "$TMP/Breeze.zip" || fail "the download failed. Check your internet connection and try again."
ditto -x -k "$TMP/Breeze.zip" "$TMP"
[ -d "$TMP/Breeze.app" ] || fail "the download did not contain Breeze.app."

# Quit a running copy so the new one can replace it.
pkill -x Breeze 2>/dev/null || true
sleep 1

rm -rf /Applications/Breeze.app
ditto "$TMP/Breeze.app" /Applications/Breeze.app
open /Applications/Breeze.app

echo "Breeze is installed in /Applications and running."
echo "Click \"Enable fan control\" in the Breeze window to let it set the fan speed."
