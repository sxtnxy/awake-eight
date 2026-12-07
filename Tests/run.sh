#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$PROJECT_DIR/.module-cache" "$PROJECT_DIR/build-tests"
xcrun swiftc -swift-version 5 -module-cache-path "$PROJECT_DIR/.module-cache" \
  "$PROJECT_DIR/Sources/Session.swift" "$PROJECT_DIR/Sources/SessionSelection.swift" \
  "$PROJECT_DIR/Sources/LidMonitor.swift" \
  "$PROJECT_DIR/Tests/main.swift" -framework IOKit \
  -o "$PROJECT_DIR/build-tests/SessionTest"
python3 "$PROJECT_DIR/Tests/integration.py" "$PROJECT_DIR/build-tests/SessionTest"
xcrun swiftc -swift-version 5 -module-cache-path "$PROJECT_DIR/.module-cache" \
  "$PROJECT_DIR/Sources/Session.swift" "$PROJECT_DIR/Sources/SessionSelection.swift" \
  "$PROJECT_DIR/Sources/LidMonitor.swift" \
  "$PROJECT_DIR/Sources/CoffeeIcon.swift" "$PROJECT_DIR/Tests/IconPreview/main.swift" \
  -framework AppKit -framework IOKit -o "$PROJECT_DIR/build-tests/IconPreview"
"$PROJECT_DIR/build-tests/IconPreview" "${1:-$PROJECT_DIR/build-tests}"
python3 "$PROJECT_DIR/Tests/controller.py"
