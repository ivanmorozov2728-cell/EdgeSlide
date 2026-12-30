#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p .build
swiftc -module-cache-path .build/cache Sources/Gesture.swift Tests/main.swift -o .build/tests
.build/tests
clang -Wall -Werror Tests/Frames.c -framework CoreFoundation -o .build/frames
.build/frames
echo "Frame tests passed"
plutil -lint Info.plist
