#!/bin/sh
# Compiles Spoof Premium's rewrite against Foundation alone and runs the checks in check.m.
# macOS only, the way the other harnesses are: xcrun clang and the system Foundation.
set -eu
cd "$(dirname "$0")"
mkdir -p build
xcrun clang -fobjc-arc -O2 -Wall -Wextra -Werror -Wno-unused-parameter \
    -I stub -I ../../tweak/Sources \
    check.m \
    ../../tweak/Sources/Shared/AdBlock/Premium.m \
    ../../tweak/Sources/Shared/AdBlock/Protobuf.m \
    ../../tweak/Sources/Core/SGLog.m \
    ../../tweak/Sources/Core/SGPrefs.m \
    -framework Foundation -o build/check
build/check
