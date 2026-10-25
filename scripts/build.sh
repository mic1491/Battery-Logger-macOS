#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

MODE="release"
INSTALL_TO_APPLICATIONS=false

for arg in "$@"; do
  case "$arg" in
    debug)
      MODE="debug"
      ;;
    release)
      MODE="release"
      ;;
    --install)
      INSTALL_TO_APPLICATIONS=true
      ;;
  esac
done

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "此 Mac 尚未安裝 Xcode Command Line Tools，無法編譯原生 App。"
  echo "請先在 Terminal 執行：xcode-select --install"
  exit 1
fi

VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
BUILD_NUMBER="$(tr -d '[:space:]' < "$ROOT_DIR/BUILD_NUMBER")"

if [[ "$MODE" == "release" ]]; then
  SWIFT_OPT=(-O -whole-module-optimization)
else
  SWIFT_OPT=(-Onone)
fi

echo "Building Battery Logger v${VERSION} (Build ${BUILD_NUMBER}) in ${MODE} mode..."

APP="$ROOT_DIR/Battery Logger.app"
BUILD_CACHE="${TMPDIR:-/private/tmp}/battery-logger-build-$$"
mkdir -p "$BUILD_CACHE/x86_64/modules" "$BUILD_CACHE/arm64/modules"
trap 'rm -rf "$BUILD_CACHE"' EXIT INT TERM

echo "1/4 Compiling C SMC bridge (Universal x86_64 + arm64)..."
xcrun clang -O2 -arch x86_64 -mmacosx-version-min=13.0 -c "Sources/CBridge/SMCTemperature.c" -o "$BUILD_CACHE/x86_64/SMCTemperature.o"
xcrun clang -O2 -arch arm64 -mmacosx-version-min=13.0 -c "Sources/CBridge/SMCTemperature.c" -o "$BUILD_CACHE/arm64/SMCTemperature.o"

echo "2/4 Compiling XPC Privileged Helper (BatteryLoggerHelper)..."
HELPER_SOURCES=(
  "Sources/Helper/main.swift"
  "Sources/Helper/SystemSleepObserver.swift"
  "Sources/Services/BatteryHelperProtocol.swift"
  "Sources/Services/SMCBridge.swift"
  "Sources/Core/Models/AppVersion.swift"
  "Sources/Core/ChargeControl/ChargeController.swift"
)
xcrun swiftc "${SWIFT_OPT[@]}" -module-cache-path "$BUILD_CACHE/x86_64" -target x86_64-apple-macosx13.0 -framework Foundation -framework IOKit "${HELPER_SOURCES[@]}" "$BUILD_CACHE/x86_64/SMCTemperature.o" -o "$BUILD_CACHE/BatteryLoggerHelper-x86_64"
xcrun swiftc "${SWIFT_OPT[@]}" -module-cache-path "$BUILD_CACHE/arm64" -target arm64-apple-macosx13.0 -framework Foundation -framework IOKit "${HELPER_SOURCES[@]}" "$BUILD_CACHE/arm64/SMCTemperature.o" -o "$BUILD_CACHE/BatteryLoggerHelper-arm64"
lipo -create "$BUILD_CACHE/BatteryLoggerHelper-x86_64" "$BUILD_CACHE/BatteryLoggerHelper-arm64" -output "$BUILD_CACHE/BatteryLoggerHelper"

echo "3/4 Compiling main application (BatteryLogger)..."
SWIFT_SOURCES=(
  Sources/App/*.swift
  Sources/Core/**/*.swift
  Sources/State/*.swift
  Sources/Models/*.swift
  Sources/Services/**/*.swift
  Sources/Views/**/*.swift
)
xcrun swiftc -parse-as-library "${SWIFT_OPT[@]}" -module-cache-path "$BUILD_CACHE/x86_64" -target x86_64-apple-macosx13.0 -framework SwiftUI -framework AppKit -framework ServiceManagement -framework Security -framework IOKit -framework IOBluetooth -framework Carbon -framework WidgetKit -framework UserNotifications -framework AVFoundation -framework EventKit -framework Charts "${SWIFT_SOURCES[@]}" "$BUILD_CACHE/x86_64/SMCTemperature.o" -o "$BUILD_CACHE/BatteryLogger-x86_64"
xcrun swiftc -parse-as-library "${SWIFT_OPT[@]}" -module-cache-path "$BUILD_CACHE/arm64" -target arm64-apple-macosx13.0 -framework SwiftUI -framework AppKit -framework ServiceManagement -framework Security -framework IOKit -framework IOBluetooth -framework Carbon -framework WidgetKit -framework UserNotifications -framework AVFoundation -framework EventKit -framework Charts "${SWIFT_SOURCES[@]}" "$BUILD_CACHE/arm64/SMCTemperature.o" -o "$BUILD_CACHE/BatteryLogger-arm64"
lipo -create "$BUILD_CACHE/BatteryLogger-x86_64" "$BUILD_CACHE/BatteryLogger-arm64" -output "$BUILD_CACHE/BatteryLogger"

echo "4/4 Compiling WidgetKit extension (BatteryLoggerWidget)..."
xcrun swiftc -parse-as-library -application-extension -Xlinker -e -Xlinker _NSExtensionMain "${SWIFT_OPT[@]}" -module-cache-path "$BUILD_CACHE/x86_64" -target x86_64-apple-macosx14.0 -framework SwiftUI -framework WidgetKit -framework Charts -framework IOKit "Sources/Widget/BatteryLoggerWidget.swift" -o "$BUILD_CACHE/BatteryLoggerWidget-x86_64"
xcrun swiftc -parse-as-library -application-extension -Xlinker -e -Xlinker _NSExtensionMain "${SWIFT_OPT[@]}" -module-cache-path "$BUILD_CACHE/arm64" -target arm64-apple-macosx14.0 -framework SwiftUI -framework WidgetKit -framework Charts -framework IOKit "Sources/Widget/BatteryLoggerWidget.swift" -o "$BUILD_CACHE/BatteryLoggerWidget-arm64"
lipo -create "$BUILD_CACHE/BatteryLoggerWidget-x86_64" "$BUILD_CACHE/BatteryLoggerWidget-arm64" -output "$BUILD_CACHE/BatteryLoggerWidget"

echo "Assembling Battery Logger.app bundle..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchDaemons"

cp "$BUILD_CACHE/BatteryLogger" "$APP/Contents/MacOS/BatteryLogger"
chmod +x "$APP/Contents/MacOS/BatteryLogger"

cp "$BUILD_CACHE/BatteryLoggerHelper" "$APP/Contents/MacOS/BatteryLoggerHelper"
chmod +x "$APP/Contents/MacOS/BatteryLoggerHelper"

cat > "$APP/Contents/Library/LaunchDaemons/local.codex.batterylogger.helper.plist" <<'DAEMON_PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>local.codex.batterylogger.helper</string>
    <key>BundleProgram</key>
    <string>Contents/MacOS/BatteryLoggerHelper</string>
    <key>AssociatedBundleIdentifiers</key>
    <array>
        <string>local.codex.batterylogger.v2</string>
    </array>
    <key>MachServices</key>
    <dict>
        <key>local.codex.batterylogger.helper</key>
        <true/>
    </dict>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
DAEMON_PLIST

cp "BatteryLoggerIcon.icns" "$APP/Contents/Resources/applet.icns"
if [ -d "Resources" ]; then
  cp -R Resources/* "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>BatteryLogger</string>
<key>CFBundleIdentifier</key><string>local.codex.batterylogger.v2</string>
<key>CFBundleName</key><string>Battery Logger</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>CFBundleShortVersionString</key><string>${VERSION}</string>
<key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
<key>CFBundleDevelopmentRegion</key><string>zh-Hant</string>
<key>CFBundleLocalizations</key>
<array>
  <string>zh-Hant</string>
  <string>en</string>
  <string>ja</string>
</array>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 Matt. All rights reserved.</string>
<key>CFBundleIconFile</key><string>applet</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppleEventsUsageDescription</key><string>電池記錄器需要透過「訊息」發送充電完成的 iMessage 通知至您的 iPhone。</string>
<key>NSCalendarsUsageDescription</key><string>電池記錄器需要讀取行事曆外出行程，以便在您出門前提前建議充飽電。</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>電池記錄器需要讀取已配對的藍牙設備（如 AirPods、巧控滑鼠與鍵盤），以即時監控並顯示其電量狀態。</string>
<key>NSBluetoothPeripheralUsageDescription</key><string>電池記錄器需要讀取已配對的藍牙設備（如 AirPods、巧控滑鼠與鍵盤），以即時監控並顯示其電量狀態。</string>
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleURLName</key><string>local.codex.batterylogger</string>
    <key>CFBundleURLSchemes</key><array><string>batterylogger</string></array>
  </dict>
</array>
</dict></plist>
PLIST

WIDGET="$APP/Contents/PlugIns/BatteryLoggerWidget.appex"
mkdir -p "$WIDGET/Contents/MacOS"
cp "$BUILD_CACHE/BatteryLoggerWidget" "$WIDGET/Contents/MacOS/BatteryLoggerWidget"
chmod +x "$WIDGET/Contents/MacOS/BatteryLoggerWidget"

cat > "$WIDGET/Contents/Info.plist" <<WIDGET_PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>BatteryLoggerWidget</string>
<key>CFBundleIdentifier</key><string>local.codex.batterylogger.v2.widget</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleName</key><string>Battery Logger Widget</string>
<key>CFBundlePackageType</key><string>XPC!</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>CFBundleShortVersionString</key><string>${VERSION}</string>
<key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSExtension</key><dict>
<key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string>
</dict>
</dict></plist>
WIDGET_PLIST

WIDGET_ENTITLEMENTS="$BUILD_CACHE/BatteryLoggerWidget.entitlements"
cat > "$WIDGET_ENTITLEMENTS" <<'ENTITLEMENTS'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
</dict></plist>
ENTITLEMENTS

printf 'APPL????' > "$APP/Contents/PkgInfo"

SIGN_IDENTITY="${DEVELOPER_ID_APP:--}"
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  echo "使用 Developer ID 憑證簽章：$SIGN_IDENTITY"
  SIGN_FLAGS=(--force --sign "$SIGN_IDENTITY" --timestamp --options runtime)
else
  SIGN_FLAGS=(--force --sign -)
fi

codesign "${SIGN_FLAGS[@]}" --identifier "local.codex.batterylogger.v2.widget" --entitlements "$WIDGET_ENTITLEMENTS" "$WIDGET"
codesign "${SIGN_FLAGS[@]}" --identifier "local.codex.batterylogger.helper" "$APP/Contents/MacOS/BatteryLoggerHelper"
codesign "${SIGN_FLAGS[@]}" --identifier "local.codex.batterylogger.v2" "$APP/Contents/MacOS/BatteryLogger"
codesign "${SIGN_FLAGS[@]}" --identifier "local.codex.batterylogger.v2" "$APP"
echo "✅ 已建立 Battery Logger.app (v${VERSION} Build ${BUILD_NUMBER})。"

if [[ "$INSTALL_TO_APPLICATIONS" == "true" ]]; then
  if [ -d "/Applications" ]; then
    STAGING="/Applications/.Battery Logger.app.new.$$"
    rm -rf "$STAGING"
    ditto "$APP" "$STAGING"
    codesign --verify --deep --strict "$STAGING"
    pkill -9 -f "Battery Logger.app/Contents/MacOS/applet" 2>/dev/null || true
    pkill -9 -f "Battery Logger.app/Contents/MacOS/BatteryLogger" 2>/dev/null || true
    sleep 0.8
    rm -rf "/Applications/Battery Logger.app"
    mv "$STAGING" "/Applications/Battery Logger.app"
    echo "✅ 已同步更新至 /Applications/Battery Logger.app。"
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Battery Logger.app"
    /usr/bin/pluginkit -r "$WIDGET" 2>/dev/null || true
    /usr/bin/pluginkit -a "/Applications/Battery Logger.app/Contents/PlugIns/BatteryLoggerWidget.appex" 2>/dev/null || true
    /usr/bin/pluginkit -e use -p com.apple.widgetkit-extension -i local.codex.batterylogger.v2.widget 2>/dev/null || true
    open "/Applications/Battery Logger.app"
  else
    open "$APP"
  fi
fi
