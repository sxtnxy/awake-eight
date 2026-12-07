#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_VERSION="$(cat "$PROJECT_DIR/VERSION")"
bash "$PROJECT_DIR/build.sh"
mkdir -p "$PROJECT_DIR/dist"
ARCH_LIST="$(xcrun lipo -archs "$PROJECT_DIR/build/Awake Eight.app/Contents/MacOS/AwakeEight")"
[[ "$ARCH_LIST" == *arm64* && "$ARCH_LIST" == *x86_64* ]] || {
  echo 'Distribution package requires both arm64 and x86_64.' >&2; exit 1;
}
ARCHIVE="AwakeEight-v${APP_VERSION}-universal.zip"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$PROJECT_DIR/build/Awake Eight.app" "$PROJECT_DIR/dist/$ARCHIVE"
(cd "$PROJECT_DIR/dist" && shasum -a 256 "$ARCHIVE" > SHA256SUMS)
printf 'Package: %s\n' "$PROJECT_DIR/dist/$ARCHIVE"
