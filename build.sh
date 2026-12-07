#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="Floating Clock.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>FloatingClock</string>
<key>CFBundleIdentifier</key><string>com.colelundstrom.floatingwatchclock.public</string>
<key>CFBundleName</key><string>Floating Clock</string>
<key>CFBundleIconFile</key><string>ClockIcon</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
PYTHON_BIN=${PYTHON_BIN:-python3}
if ! "$PYTHON_BIN" -c 'import PIL' 2>/dev/null; then
  echo "Install Pillow first (see README.md)." >&2
  exit 1
fi
"$PYTHON_BIN" build_art.py "$app/Contents/Resources"
"$PYTHON_BIN" build_refraction.py "$app/Contents/Resources"
iconstage=$(mktemp -d /tmp/floating-clock-icon.XXXXXX)
trap 'rm -rf "$iconstage"' EXIT
"$PYTHON_BIN" build_icon.py "$app/Contents/Resources/dial-resized.png" "$iconstage/ClockIcon.iconset"
iconutil -c icns "$iconstage/ClockIcon.iconset" -o "$app/Contents/Resources/ClockIcon.icns"
xcrun swiftc -target "$(uname -m)-apple-macosx13.0" -O -o "$app/Contents/MacOS/FloatingClock" Clock.swift
codesign --force --sign - "$app"
plutil -lint "$app/Contents/Info.plist"
codesign --verify --strict "$app"
"$app/Contents/MacOS/FloatingClock" --self-test
