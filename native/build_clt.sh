#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

SDK="$(xcrun --show-sdk-path)"
OVERLAY_DIR="$ROOT/.overlay"
python3 "$ROOT/prepare_overlay.py" "$SDK" "$OVERLAY_DIR"
OV="$OVERLAY_DIR/overlay.yaml"

OUT="$ROOT/build"
APP="$OUT/PrinterReport.app"
APPEX="$APP/Contents/PlugIns/PrinterReportWidgetExtension.appex"

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" \
         "$APPEX/Contents/MacOS" "$APPEX/Contents/Resources"

COMMON=(
  -sdk "$SDK"
  -target arm64-apple-macos14.0
  -parse-as-library
  -O
  -whole-module-optimization
  -Xcc -ivfsoverlay -Xcc "$OV"
  -vfsoverlay "$OV"
)

swiftc "${COMMON[@]}" \
  -framework SwiftUI -framework WidgetKit -framework Foundation \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -o "$APPEX/Contents/MacOS/PrinterReportWidgetExtension" \
  "$ROOT/PrinterReportWidgetExtension/PrinterReportWidget.swift"

swiftc "${COMMON[@]}" \
  -framework AppKit -framework SwiftUI -framework WidgetKit -framework Foundation \
  -o "$APP/Contents/MacOS/PrinterReport" \
  "$ROOT/PrinterReportWidgetApp/PrinterReportWidgetApp.swift"

cp "$ROOT/manual/Info-Widget.plist" "$APPEX/Contents/Info.plist"
cp "$ROOT/manual/Info-App.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

swiftc "${COMMON[@]}" \
  -framework WidgetKit -framework Foundation \
  -o "$APP/Contents/MacOS/WidgetReloader" \
  "$ROOT/WidgetReloader/WidgetReloader.swift"

codesign --force --sign - --timestamp=none "$APP/Contents/MacOS/WidgetReloader"
codesign --force --sign - --timestamp=none \
  --entitlements "$ROOT/PrinterReportWidgetExtension/PrinterReportWidgetExtension.entitlements" \
  "$APPEX"
codesign --force --sign - --timestamp=none \
  --entitlements "$ROOT/PrinterReportWidgetApp/PrinterReportWidgetApp.entitlements" \
  "$APP"

echo "Built: $APP"
