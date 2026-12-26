#!/bin/bash
# ime.sh [remove] — dựng và cài "GTV Lab" (bản Debug của cây đang làm, mã riêng) cạnh GTV đang dùng; remove: gỡ sạch.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"; W="${GTV_WORK:-$REPO/build/local}"; B="$W/devbuild"
ID=com.gtv.inputmethod.GTVLab; APP="$HOME/Library/Input Methods/GTVLab.app"; IS="$W/local/may/is"
mkdir -p "$W/local/may"
[ "$IS" -nt "$REPO/tools/lab/is.swift" ] || swiftc -O -o "$IS" "$REPO/tools/lab/is.swift"
[ "$W/local/may/drv" -nt "$REPO/tools/lab/driver.swift" ] || swiftc -O -o "$W/local/may/drv" "$REPO/tools/lab/driver.swift"
pkill -x GTVLabInput 2>/dev/null || true
if [ "${1:-}" = remove ]; then
  "$IS" disable "$ID.vi" || true; "$IS" disable "$ID.en" || true; "$IS" disable "$ID" || true
  rm -rf "$APP"; defaults delete "$ID" 2>/dev/null || true; rm -f "$HOME/Library/Logs/GTVLab-debug.log"; echo "đã gỡ GTV Lab"; exit 0
fi
"$B/build.sh" "${CONF:-debug}" | tail -3
SRC="$HOME/Library/Input Methods/GTVInput.app"; T="$W/local/may/GTVLab.app"; rm -rf "$T"; mkdir -p "$T/Contents/MacOS" "$T/Contents/Resources"
cp "$SRC/Contents/Resources/"*.tiff "$SRC/Contents/Resources/gtv-java-helper.jar" "$T/Contents/Resources/"
cp "$(cd "$B" && swift build -c "${CONF:-debug}" --arch arm64 --show-bin-path 2>/dev/null)/GTVInput" "$T/Contents/MacOS/GTVLabInput"
sed -e 's/com\.gtv\.inputmethod\.GTV/com.gtv.inputmethod.GTVLab/g' <(plutil -convert xml1 -o - "$SRC/Contents/Info.plist") > "$T/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleExecutable GTVLabInput" -c "Set :CFBundleName 'GTV Lab'" -c "Set :CFBundleDisplayName 'GTV Lab'" "$T/Contents/Info.plist"
for l in vi en; do mkdir -p "$T/Contents/Resources/$l.lproj"; printf '"%s" = "GTV Lab";\n"%s.vi" = "GTV Lab Vi";\n"%s.en" = "GTV Lab En";\n' $ID $ID $ID > "$T/Contents/Resources/$l.lproj/InfoPlist.strings"; done
codesign -f -s - "$T" 2>/dev/null
rm -rf "$APP"; ditto "$T" "$APP"
"$IS" register "$APP"; for m in "" .vi .en; do "$IS" enable "$ID$m" || true; done
echo "đã cài: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
