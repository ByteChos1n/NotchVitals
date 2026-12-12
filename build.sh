set -eu
cd "$(dirname "$0")"
dir="${APP_DEST:-$HOME/Applications}/NotchVitals.app/Contents"
mkdir -p "$dir/MacOS"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang -O2 -c Sensors.c -o "$work/Sensors.o"
swiftc -target arm64-apple-macos26.0 -O main.swift Metrics.swift Diagnostics.swift DiagnosticPanel.swift "$work/Sensors.o" -import-objc-header Sensors.h -framework IOKit -o "$dir/MacOS/NotchVitals"
cat > "$dir/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>NotchVitals</string>
<key>CFBundleIdentifier</key><string>local.chos1n.NotchVitals</string>
<key>CFBundleName</key><string>NotchVitals</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.3.1</string>
<key>CFBundleVersion</key><string>6</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string></array>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
mkdir -p "$dir/Resources"
cp LICENSE "$dir/Resources/LICENSE.txt"
codesign --force --sign - "$dir/.."
