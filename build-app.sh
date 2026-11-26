#!/bin/zsh
# Builds "Notes Bar.app" (release, universal: Apple silicon + Intel) into ./dist.
# Usage: ./build-app.sh [version]            build only
#        ./build-app.sh [version] --install  build, copy to /Applications, launch
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${1:-0.0.0-dev}"
[[ "$VERSION" == --install ]] && { VERSION="0.0.0-dev"; set -- "$VERSION" --install; }

BINS=()
for ARCH in arm64 x86_64; do
  swift build -c release --arch "$ARCH"
  BINS+=("$(swift build -c release --arch "$ARCH" --show-bin-path)/MenuBarNotes")
done

APP="dist/Notes Bar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/MenuBarNotes"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Notes Bar</string>
  <key>CFBundleDisplayName</key><string>Notes Bar</string>
  <key>CFBundleIdentifier</key><string>io.github.arthurhsmelo.notes-bar</string>
  <key>CFBundleExecutable</key><string>MenuBarNotes</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null
echo "Built $(pwd)/$APP ($VERSION)"

if [[ "${2:-}" == "--install" ]]; then
  pkill -x MenuBarNotes 2>/dev/null || true
  rm -rf "/Applications/Notes Bar.app"
  cp -R "$APP" /Applications/
  open "/Applications/Notes Bar.app"
  echo "Installed and launched /Applications/Notes Bar.app"
fi
