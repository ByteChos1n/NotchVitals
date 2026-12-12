#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang -O2 -c Sensors.c -o "$work/Sensors.o"
swiftc -target arm64-apple-macos26.0 -O Tests/ChipName.swift Metrics.swift "$work/Sensors.o" \
    -import-objc-header Sensors.h -framework IOKit -o "$work/test"
"$work/test" "$(sysctl -n machdep.cpu.brand_string 2>/dev/null || true)"
