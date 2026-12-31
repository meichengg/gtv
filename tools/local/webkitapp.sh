#!/bin/bash
# Dựng ứng dụng thử nhúng WKWebView (`webkitapp.swift`) cho `thu.py webkitapp …`: terminal xterm.js, wterm và các ô thường của WebKit trong một ứng dụng không phải Safari.
set -euo pipefail
H="$(cd "$(dirname "$0")" && pwd)"; A="${GTV_WORK:-$H/../../build/local}/local/webkitapp/GTVThuWebKit.app"
mkdir -p "$A/Contents/MacOS"
swiftc -O -o "$A/Contents/MacOS/GTVThuWebKit" "$H/webkitapp.swift"
cat > "$A/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.gtv.thu.webkit</string>
<key>CFBundleName</key><string>GTVThuWebKit</string>
<key>CFBundleExecutable</key><string>GTVThuWebKit</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
P
codesign -f -s - "$A"
echo "$A"
