#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang -O2 Tests/Sensors.c -framework IOKit -o "$work/sensor-test"
"$work/sensor-test"
clang -O2 -c Sensors.c -o "$work/Sensors.o"
swiftc -target arm64-apple-macos26.0 -O Tests/ChipName.swift Tests/Diagnosis.swift Metrics.swift Diagnostics.swift "$work/Sensors.o" \
    -import-objc-header Sensors.h -framework IOKit -o "$work/test"
"$work/test" "$(sysctl -n machdep.cpu.brand_string 2>/dev/null || true)"
if [ "${1:-}" = "--ui" ]; then
    swiftc -D PANEL_TESTS -target arm64-apple-macos26.0 main.swift Metrics.swift Diagnostics.swift DiagnosticPanel.swift Tests/Panels.swift \
        "$work/Sensors.o" -import-objc-header Sensors.h -framework IOKit -o "$work/panels"
    "$work/panels"
fi
