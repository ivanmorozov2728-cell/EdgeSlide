#!/bin/zsh
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=13.0
mkdir -p .build EdgeSlide.app/Contents/MacOS
clang -O2 -Wall -c Sources/Hardware.c -o .build/Hardware.o
clang -O2 -Wall -fobjc-arc -c Sources/Keyboard.m -o .build/Keyboard.o
clang -O2 -Wall -fobjc-arc -c Sources/Mixer.m -o .build/Mixer.o
swiftc -O -whole-module-optimization -module-cache-path .build/cache -import-objc-header Sources/Hardware.h Sources/*.swift .build/Hardware.o .build/Keyboard.o .build/Mixer.o -o EdgeSlide.app/Contents/MacOS/EdgeSlide
mkdir -p EdgeSlide.app/Contents/Resources
cp Assets/EdgeSlide.icns EdgeSlide.app/Contents/Resources/
cp Info.plist EdgeSlide.app/Contents/
# Remove the temporary Finder override before signing the embedded icon.
if [[ -f $'EdgeSlide.app/Icon\r' ]]; then
    swift -module-cache-path .build/cache -e 'import AppKit
    let path = FileManager.default.currentDirectoryPath + "/EdgeSlide.app"
    precondition(NSWorkspace.shared.setIcon(nil, forFile: path, options: []))'
fi
if [[ -n "${EDGESLIDE_BUNDLE_ID:-}" ]]; then
    plutil -replace CFBundleIdentifier -string "$EDGESLIDE_BUNDLE_ID" EdgeSlide.app/Contents/Info.plist
fi
# Use the same signing identity across updates to preserve the app identity.
codesign --force --sign "${EDGESLIDE_SIGN_IDENTITY:--}" EdgeSlide.app
codesign --verify --strict EdgeSlide.app
