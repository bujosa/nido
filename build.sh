#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
out="$PWD/target/clips"
onza="${ONZA:-onza}"
if ! command -v "$onza" >/dev/null; then
  echo "Install the Onza CLI or set ONZA to the absolute path of the compiler." >&2
  exit 1
fi
"$onza" build --out "$out"
app="$out/Nido.app"
contents="$app/Contents"
helper="$contents/Helpers/NidoUI.app"
resources="$helper/Contents/Resources"
mkdir -p "$resources/extern/events" "$contents/MacOS" "$contents/Resources" "$helper/Contents/MacOS"
cp "$out/web/app.js" "$out/web/styles.css" "$resources/"
cp "$out/web/extern/bridge.mjs" "$resources/extern/"
cp src/events/*.mjs "$resources/extern/events/"
cp assets/nido.svg assets/onza.svg "$resources/"
cp assets/NOTICE.md "$resources/"
cat > "$resources/index.html" <<'HTML'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src clips: 'unsafe-inline'; script-src clips:; img-src clips: data:; base-uri 'none'; form-action 'none'">
  <title>Nido</title>
  <link rel="stylesheet" href="./styles.css">
</head>
<body spellcheck="false" autocorrect="off" autocapitalize="off"><div id="app"></div><script type="module" src="./app.js"></script></body>
</html>
HTML
cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.onza.clips</string>
<key>CFBundleName</key><string>Nido</string>
<key>CFBundleExecutable</key><string>Nido</string>
<key>CFBundleIconFile</key><string>Nido.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleVersion</key><string>10</string>
<key>CFBundleShortVersionString</key><string>0.6.2</string>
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
iconutil -c icns "$icons" -o "$contents/Resources/Nido.icns"
cp "$contents/Info.plist" "$helper/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.onza.clips.ui "$helper/Contents/Info.plist"
plutil -replace CFBundleExecutable -string NidoUI "$helper/Contents/Info.plist"
plutil -remove CFBundleIconFile "$helper/Contents/Info.plist"
plutil -remove NSPasteboardUsageDescription "$helper/Contents/Info.plist"
plutil -lint "$helper/Contents/Info.plist"
swiftc -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -warnings-as-errors -O \
  macos/Library.swift macos/Channel.swift macos/InterfaceAssets.swift macos/Window.swift -o "$helper/Contents/MacOS/NidoUI"
codesign --force --sign - "$helper"
swiftc -swift-version 6 -target "$(uname -m)-apple-macosx14.0" -warnings-as-errors -O \
  macos/Library.swift macos/LibraryEdits.swift macos/LibraryStore.swift macos/ImageCapture.swift \
  macos/Channel.swift macos/Clipboard.swift macos/main.swift -o "$contents/MacOS/Nido"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "Built $app"
