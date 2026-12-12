set -eu
cd "$(dirname "$0")"
dir="${APP_DEST:-$HOME/Applications}/NotchVitals.app/Contents"
mkdir -p "$dir/MacOS"
clang -O2 -c Sensors.c
swiftc -target arm64-apple-macos26.0 -O main.swift Metrics.swift Sensors.o -import-objc-header Sensors.h -framework IOKit -o "$dir/MacOS/NotchVitals"
cat > "$dir/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>NotchVitals</string>
<key>CFBundleIdentifier</key><string>local.chos1n.NotchVitals</string>
<key>CFBundleName</key><string>NotchVitals</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
mkdir -p "$dir/Resources"
cp LICENSE "$dir/Resources/LICENSE.txt"
codesign --force --sign - "$dir/.."
