#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
DELIVERY_DIR="${1:-$PROJECT_DIR/build}"
APP_DIR="$DELIVERY_DIR/Awake Eight.app"
APP_VERSION="$(cat "$PROJECT_DIR/VERSION")"
MAC_ARCHS="${MAC_ARCHS:-arm64 x86_64}"
[[ "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Invalid VERSION' >&2; exit 1; }
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$PROJECT_DIR/.build"
if [[ ! -f "$PROJECT_DIR/Assets/AppIcon.icns" ||
      "$PROJECT_DIR/Assets/AppIcon.png" -nt "$PROJECT_DIR/Assets/AppIcon.icns" ]]; then
  bash "$PROJECT_DIR/Tools/build-icon.sh"
fi
cp "$PROJECT_DIR/Assets/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIconFullBleed.icns"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
BINARIES=()
for TARGET_ARCH in $MAC_ARCHS; do
  case "$TARGET_ARCH" in arm64|x86_64) ;; *) echo "Unsupported architecture: $TARGET_ARCH" >&2; exit 1;; esac
  mkdir -p "$PROJECT_DIR/.module-cache/$TARGET_ARCH"
  BINARY="$PROJECT_DIR/.build/AwakeEight-$TARGET_ARCH"
  xcrun swiftc -O -swift-version 5 -sdk "$SDK_PATH" -target "$TARGET_ARCH-apple-macosx13.0" \
    -module-cache-path "$PROJECT_DIR/.module-cache/$TARGET_ARCH" \
    "$PROJECT_DIR"/Sources/*.swift -framework AppKit -framework Foundation -framework IOKit \
    -o "$BINARY"
  BINARIES+=("$BINARY")
done
xcrun lipo -create "${BINARIES[@]}" -output "$APP_DIR/Contents/MacOS/AwakeEight"
cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>AwakeEight</string>
  <key>CFBundleIdentifier</key><string>local.awake-eight.menubar</string>
  <key>CFBundleName</key><string>Awake Eight</string>
  <key>CFBundleDisplayName</key><string>醒着 8 小时</string>
  <key>CFBundleIconFile</key><string>AppIconFullBleed</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$APP_VERSION</string>
  <key>CFBundleVersion</key><string>$APP_VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
xcrun lipo -info "$APP_DIR/Contents/MacOS/AwakeEight"
printf 'Built: %s\n' "$APP_DIR"
