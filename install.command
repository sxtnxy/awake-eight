#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_VERSION="$(cat "$PROJECT_DIR/VERSION")"
ARCHIVE="$PROJECT_DIR/dist/AwakeEight-v${APP_VERSION}-universal.zip"
TARGET_APP="$HOME/Applications/Awake Eight.app"
[[ -f "$ARCHIVE" ]] || { echo '缺少安装包。请先运行 bash package.sh。' >&2; exit 1; }
(cd "$PROJECT_DIR/dist" && shasum -a 256 -c SHA256SUMS)
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/awake-eight-install.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
/usr/bin/ditto -x -k "$ARCHIVE" "$STAGING_DIR"
NEW_APP="$STAGING_DIR/Awake Eight.app"
codesign --verify --deep --strict "$NEW_APP"
if [[ -e "$TARGET_APP" ]]; then
  BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$TARGET_APP/Contents/Info.plist")"
  [[ "$BUNDLE_ID" == 'local.awake-eight.menubar' ]] || {
    echo '目标位置存在其他 App，已停止安装。' >&2; exit 1;
  }
fi
"$NEW_APP/Contents/MacOS/AwakeEight" --quit-running
mkdir -p "$HOME/Applications"
BACKUP_APP=""
if [[ -e "$TARGET_APP" ]]; then
  BACKUP_DIR="$HOME/Library/Application Support/AwakeEight/Backups/$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$BACKUP_DIR"
  mv "$TARGET_APP" "$BACKUP_DIR/Awake Eight.app"
  BACKUP_APP="$BACKUP_DIR/Awake Eight.app"
fi
if ! /usr/bin/ditto "$NEW_APP" "$TARGET_APP" || ! codesign --verify --deep --strict "$TARGET_APP"; then
  rm -rf "$TARGET_APP"
  if [[ -n "$BACKUP_APP" ]]; then mv "$BACKUP_APP" "$TARGET_APP"; fi
  echo '安装未完成，已恢复原有 App。' >&2
  exit 1
fi
open "$TARGET_APP"
printf '已安装：%s\n' "$TARGET_APP"
