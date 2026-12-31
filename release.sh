#!/bin/zsh
set -eu
cd "$(dirname "$0")"
unset EDGESLIDE_BUNDLE_ID
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
name="EdgeSlide-$version"
mkdir -p .build dist
stage=$(mktemp -d "$PWD/.build/package.XXXXXX")
mkdir "$stage/$name"
# Package only the distributable project, including newly added source files.
cp -R Assets Sources Tests .github .gitignore Info.plist README.md RELEASE_NOTES.md build.sh test.sh release.sh "$stage/$name/"
out="$PWD/dist"
cd "$stage"
export COPYFILE_DISABLE=1
/usr/bin/zip -qrX "$name-source.zip" "$name" -x '*/.DS_Store' '*/._*'
cd "$name"
zsh test.sh
zsh build.sh
arch=$(lipo -archs EdgeSlide.app/Contents/MacOS/EdgeSlide)
binary="$name-$arch.zip"
/usr/bin/zip -qrX "../$binary" EdgeSlide.app -x '*/.DS_Store' '*/._*'
cd ..
mkdir verify
/usr/bin/unzip -q "$binary" -d verify
codesign --verify --strict verify/EdgeSlide.app
test -x verify/EdgeSlide.app/Contents/MacOS/EdgeSlide
test "$(plutil -extract CFBundleIdentifier raw verify/EdgeSlide.app/Contents/Info.plist)" = "$(plutil -extract CFBundleIdentifier raw "$name/Info.plist")"
/usr/bin/unzip -tq "$name-source.zip"
cp "$binary" "$name-source.zip" "$out/"
cp "$name/RELEASE_NOTES.md" "$out/$name-notes.md"
cd "$out"
shasum -a 256 "$binary" "$name-source.zip" > "$name-SHA256.txt"
shasum -a 256 -c "$name-SHA256.txt"
