#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
onza="${ONZA:-onza}"
mode="${1:-build}"
case "$mode" in
  build) out="$PWD/target/clips" ;;
  test) out="$PWD/target/test" ;;
  *) echo "Usage: bash build.sh [build|test]" >&2; exit 1 ;;
esac
"$onza" build --target appkit --out "$out"
kit="$out/appkit"
options=(-module-name NidoUI -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -warnings-as-errors)
library=(macos/Library.swift macos/LibraryEdits.swift macos/LibraryStore.swift macos/ImageCapture.swift macos/Clipboard.swift macos/Backups/Backup{Scope,Key,Archive,Schedule}.swift macos/Backups/Drive.swift)
sources=("${library[@]}" macos/Window.swift macos/LibraryAppearance.swift macos/LibraryControls.swift macos/SheetAppearance.swift macos/FieldControls.swift macos/Backups/BackupDialogs.swift "$kit/Program.swift" "$kit/Runtime.swift" "$kit/Controls.swift" "$kit/Source.swift" "$kit/Binding0.swift")
if [[ "$mode" == test ]]; then
  swiftc "${options[@]}" "${library[@]}" tests/ClipboardTests.swift -o "$out/clipboard-tests"
  "$out/clipboard-tests"
  swiftc "${options[@]}" "${library[@]}" tests/BackupTests.swift -o "$out/backup-tests"
  "$out/backup-tests"
  swiftc "${options[@]}" -D ONZA_TEST "${sources[@]}" "$kit/Host.swift" -o "$out/domain-tests"
  "$out/domain-tests"
  swiftc "${options[@]}" "${sources[@]}" tests/BindingTests.swift -o "$out/binding-tests"
  "$out/binding-tests"
  exit
fi
# A new output path prevents an older web bundle from surviving a rebuild.
app="$out/native/Nido.app"
contents="$app/Contents"
resources="$contents/Resources"
mkdir -p "$contents/MacOS" "$resources"
cp assets/nido.svg assets/onza.svg assets/NOTICE.md "$resources/"
cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.onza.clips</string>
<key>CFBundleName</key><string>Nido</string>
<key>CFBundleExecutable</key><string>Nido</string>
<key>CFBundleIconFile</key><string>Nido.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleVersion</key><string>17</string>
<key>CFBundleShortVersionString</key><string>0.9.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSPasteboardUsageDescription</key><string>Nido reads your clipboard to keep a local history of items you copy.</string>
</dict></plist>
PLIST
plutil -lint "$contents/Info.plist"
icons="$out/Nido.iconset"
mkdir -p "$icons"
for n in 16 32 128 256 512; do
  sips -s format png -z "$n" "$n" "$resources/nido.svg" --out "$icons/icon_${n}x${n}.png" >/dev/null
  sips -s format png -z "$((n * 2))" "$((n * 2))" "$resources/nido.svg" --out "$icons/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$resources/Nido.icns"
exe="$contents/MacOS/Nido"
swiftc "${options[@]}" -O "${sources[@]}" macos/main.swift -o "$exe"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
linked="$(otool -L "$exe")"
if [[ "$linked" == *WebKit* || "$linked" == *JavaScriptCore* ]] ||
   [[ -n "$(find "$app" \( -name '*.js' -o -name '*.mjs' -o -name '*.html' -o -name '*.css' -o -name 'NidoUI.app' \) -print -quit)" ]]; then
  echo 'Unexpected web dependency in native build' >&2
  exit 1
fi
echo "Built $app"
