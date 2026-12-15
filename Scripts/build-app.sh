#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

swift build -c release --product WiFiRank -Xswiftc -gnone
bin_dir=$(swift build -c release --show-bin-path)

# Assemble a clean bundle before replacing the previous build.
stage=$(mktemp -d .build/bundle.XXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/WiFiRank.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -X "$bin_dir/WiFiRank" "$app/Contents/MacOS/"
cp -X Resources/Info.plist "$app/Contents/"

cp -X Resources/AppIcon.icns "$app/Contents/Resources/"

plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
if [ -d .build/WiFiRank.app ]; then
    mv .build/WiFiRank.app "$stage/previous.app"
fi
mv "$app" .build/WiFiRank.app
printf '%s\n' '.build/WiFiRank.app'
