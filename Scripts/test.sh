#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

# Standalone Command Line Tools can ship Testing outside the SDK search paths.
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
if [ -d "$frameworks/Testing.framework" ]; then
    exec swift test --disable-xctest --enable-swift-testing \
        -Xswiftc -F -Xswiftc "$frameworks" \
        -Xlinker -F -Xlinker "$frameworks" -Xlinker -rpath -Xlinker "$frameworks"
fi
exec swift test
