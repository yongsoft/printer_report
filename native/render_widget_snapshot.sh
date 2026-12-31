#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

ROOT="$(pwd)"
OUT="${1:-$ROOT/../docs/screenshots/widget-dark.png}"
SCALE="${2:-3}"

SDK="$(xcrun --show-sdk-path)"
OVERLAY_DIR="$ROOT/.overlay"
python3 "$ROOT/prepare_overlay.py" "$SDK" "$OVERLAY_DIR"
OV="$OVERLAY_DIR/overlay.yaml"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

swiftc -sdk "$SDK" -target arm64-apple-macos14.0 -parse-as-library -O \
  -whole-module-optimization \
  -Xcc -ivfsoverlay -Xcc "$OV" -vfsoverlay "$OV" \
  -D WIDGET_SNAPSHOT \
  -framework SwiftUI -framework AppKit -framework WidgetKit -framework Foundation \
  -o "$TMP/WidgetSnapshot" \
  "$ROOT/PrinterReportWidgetExtension/PrinterReportWidget.swift" \
  "$ROOT/tools/WidgetSnapshot.swift"

"$TMP/WidgetSnapshot" "$OUT" "$SCALE"
