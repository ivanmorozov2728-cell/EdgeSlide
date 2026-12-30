#!/bin/zsh
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=13.0
mkdir -p .build EdgeSlide.app/Contents/MacOS
clang -O2 -Wall -c Sources/Hardware.c -o .build/Hardware.o
swiftc -O -module-cache-path .build/cache -import-objc-header Sources/Hardware.h Sources/*.swift .build/Hardware.o -o EdgeSlide.app/Contents/MacOS/EdgeSlide
mkdir -p EdgeSlide.app/Contents/Resources
cp Assets/EdgeSlide.icns EdgeSlide.app/Contents/Resources/
cp Info.plist EdgeSlide.app/Contents/
# Remove the temporary Finder override before signing the embedded icon.
if [[ -f $'EdgeSlide.app/Icon\r' ]]; then
    swift -module-cache-path .build/cache -e 'import AppKit
    let path = FileManager.default.currentDirectoryPath + "/EdgeSlide.app"
    precondition(NSWorkspace.shared.setIcon(nil, forFile: path, options: []))'
fi
codesign --force --sign - EdgeSlide.app
