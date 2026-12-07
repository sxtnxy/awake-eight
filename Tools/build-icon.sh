#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ICONSET_DIR="$PROJECT_DIR/icon-build/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
xcrun swift -module-cache-path "$PROJECT_DIR/.module-cache" \
  "$PROJECT_DIR/Tools/ValidateIcon.swift" "$PROJECT_DIR/Assets/AppIcon.png"
for ICON_SIZE in 16 32 128 256 512; do
  sips -z "$ICON_SIZE" "$ICON_SIZE" "$PROJECT_DIR/Assets/AppIcon.png" \
    --out "$ICONSET_DIR/icon_${ICON_SIZE}x${ICON_SIZE}.png" >/dev/null
  RETINA_SIZE=$((ICON_SIZE * 2))
  sips -z "$RETINA_SIZE" "$RETINA_SIZE" "$PROJECT_DIR/Assets/AppIcon.png" \
    --out "$ICONSET_DIR/icon_${ICON_SIZE}x${ICON_SIZE}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$PROJECT_DIR/Assets/AppIcon.icns"
