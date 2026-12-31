#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p .build
swiftc -module-cache-path .build/cache Sources/ClickGuard.swift Sources/Gesture.swift Sources/VolumeGate.swift Tests/main.swift -o .build/tests
.build/tests
clang -Wall -Werror Tests/Frames.c -framework CoreFoundation -o .build/frames
.build/frames
echo "Frame tests passed"
plutil -lint Info.plist
clang -Wall -fobjc-arc Tests/Mixer.m -framework CoreAudio -framework Foundation -o .build/mixertests
.build/mixertests
