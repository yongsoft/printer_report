#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

if ! xcode-select -p 2>/dev/null | grep -q "Xcode.app"; then
  echo "需要先安装并激活完整 Xcode："
  echo "  1. 从 App Store 安装 Xcode"
  echo "  2. 打开一次 Xcode，完成组件和协议确认"
  echo "  3. sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

xcodegen generate
rm -rf build
xcodebuild -project PrinterReportWidget.xcodeproj \
  -scheme PrinterReportWidgetApp \
  -configuration Release \
  -derivedDataPath build \
  -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=YES \
  build

APP="$(pwd)/build/Build/Products/Release/PrinterReportWidgetApp.app"
xcrun swiftc -O -parse-as-library -target arm64-apple-macos14.0 \
  -framework WidgetKit -framework Foundation \
  -o "$APP/Contents/MacOS/WidgetReloader" \
  "$(pwd)/WidgetReloader/WidgetReloader.swift"
codesign --force --sign - --timestamp=none "$APP/Contents/MacOS/WidgetReloader"
codesign --force --sign - --timestamp=none "$APP"

echo "Built: $APP"
