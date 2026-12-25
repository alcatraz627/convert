#!/bin/bash
# Build mac-convert.app from the SwiftPM workspace.
#
# Usage:
#   ./build.sh              release build -> ./mac-convert.app
#   ./build.sh --install    also copy to ~/Applications (what Finder and Spotlight use)
#   ./build.sh --test       debug build and run the self-test
#
# It never opens the app: a build must not put a window on the screen.

set -euo pipefail
cd "$(dirname "$0")"
source tools/sdk.sh                      # an SDK the command line tools can build SwiftUI with
source Vendor/ClaudeMacWidget/sign.sh    # app_sign, so macOS keeps folder permissions across builds

if [[ -x ../claude-mac-kit/scripts/kit-sync.sh ]]; then
    ../claude-mac-kit/scripts/kit-sync.sh --check "$(pwd)" >/dev/null ||
        echo "[build] WARN: Vendor differs from ../claude-mac-kit; run ../claude-mac-kit/scripts/kit-sync.sh"
fi

APP="mac-convert.app"
EXEC="mac-convert"
VERSION="$(cat VERSION)"
mode="${1:-}"

if [[ "$mode" == "--test" ]]; then
    swift build -c debug -q
    exec .build/debug/mac-convert --self-test
fi

swift build -c release -q
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"
cp -f .build/release/mac-convert "${APP}/Contents/MacOS/${EXEC}"
cp -f Resources/Info.plist "${APP}/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "${VERSION}" "${APP}/Contents/Info.plist"
plutil -replace CFBundleVersion -string "${VERSION}" "${APP}/Contents/Info.plist"
cp -f CHANGELOG.md "${APP}/Contents/Resources/CHANGELOG.md"
rm -rf .build/AppIcon.iconset
.build/release/mac-convert --render-icon .build/AppIcon.iconset
iconutil -c icns -o "${APP}/Contents/Resources/AppIcon.icns" .build/AppIcon.iconset
app_sign "${APP}"
echo "[build] OK -> ${APP}"

if [[ "$mode" == "--install" ]]; then
    mkdir -p "${HOME}/Applications"
    rsync -a --delete "${APP}/" "${HOME}/Applications/${APP}/"
    # Tells Launch Services what the app opens, so "open -b" and Open With find it.
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "${HOME}/Applications/${APP}"
    echo "[build] installed: ${HOME}/Applications/${APP}"
fi
