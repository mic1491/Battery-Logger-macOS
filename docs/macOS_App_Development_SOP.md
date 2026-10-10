# 🍎 macOS 高效能原生應用程式開發 SOP 標準作業規範
> **版本**：v1.0 (2026 旗艦精準版)  
> **核心目標**：最少 Token 消耗、最高代碼精度、零手動 Xcode 拖沓、全自動一鍵編譯與打包。

---

## 🎯 核心哲學：為什麼這樣做最省、最快、最穩？

傳統 macOS 開發常陷入兩種極端：
1. **龐大巨石單檔（Monolith）**：所有代碼塞在同一個檔案（超過 3,000 行），每次讓 AI 讀寫都會**大量燃燒 Token**，且極容易產生行數截斷、變更衝突與編譯語法丟失。
2. **依賴肥大 `.xcodeproj` 專案檔**：專案設定檔是 XML/PBX 格式，Git 常常衝突，且在命令列或跨電腦遷移時極易缺少依賴。

### 👉 本套 SOP 的致勝三大支柱：
- **【目錄結構高度模組化】**：依職責拆分成小檔案（50~200 行），與 AI 對話時每次僅讀取/修改目標檔案，**節省 85% 以上 Token！**
- **【Shell 驅動原生工具鏈】**：用輕量 `.command` 腳本直接調用 `swiftc` + `clang` + `lipo`，一鍵自動產出 Apple Silicon (arm64) 與 Intel (x86_64) 的 **Universal 雙架構 App**。
- **【一鍵安全打包與分發】**：自帶 `Package DMG.command` 與 Gatekeeper 一鍵解除腳本，零年費也能順暢安裝與私人封閉源碼保留。

---

## 📂 標準專案目錄骨架 (Project Scaffold)

每次新建一個 macOS 專案時，直接套用此目錄架構：

```text
MyMacApp/
├── Sources/
│   ├── App/
│   │   ├── MyApp.swift                   # SwiftUI @main 進入點 (< 60 行)
│   │   └── MyAppDelegate.swift           # NSApplicationDelegate 生命週期與 MenuBar 初始化
│   ├── Models/
│   │   ├── AppEnums.swift                # 全域列舉、主題樣式定義
│   │   ├── AppSnapshot.swift             # 核心資料結構快照 (純 Struct，不可變)
│   │   └── AppModel.swift                # @MainActor ObservableObject 狀態管理器
│   ├── Services/
│   │   ├── TelemetryService.swift        # 系統底層感測 / IOKit / 硬體讀取
│   │   ├── AnomalyDetector.swift         # 演算法 / 數據分析 / 機器學習服務
│   │   └── NotificationManager.swift     # 系統推播通知管理
│   └── Views/
│       ├── Common/                       # 通用 UI (毛玻璃、圓角卡片、自訂按鈕)
│       ├── Dashboard/                    # 主視窗各卡片與分頁
│       ├── MenuBar/                      # 頂部選單列 Extra 面板與 Icon 渲染
│       └── Preferences/                  # 偏好設定視窗
├── AppIcon.icns                          # 應用程式高解析圖示
├── Build App.command                     # 【編譯腳本】自動編譯 Universal Binary 與打包 .app
├── Package DMG.command                   # 【封裝腳本】產出 DMG 與 Gatekeeper 解除工具
├── README.md                             # 專案功能說明
└── .github/workflows/                    # (選用) GitHub CI 自動化編譯流程
```

---

## 🚀 標準開發流程 5 步驟 (Step-by-Step SOP)

### 步驟 1：定義資料契約 (Data Contract First)
* **先寫 `Models/`**：
  - 定義不可變的資料快照 `AppSnapshot.swift`（純 Struct），讓資料讀取與 UI 渲染徹底解耦。
  - 定義全局列舉與設定項目 `AppEnums.swift`。
* **效益**：後續所有 UI 與演算法都有嚴格型別依據，不會邊寫邊改底層資料結構。

### 步驟 2：核心業務與演算法服務 (Services Layer)
* **逐一實現 `Services/` 獨立模組**：
  - 每個服務（如藍牙掃描、演算法計算、AI 串接）都是一個獨立的單例（Singleton）或無狀態純函數。
  - **重要準則**：服務層不直接碰 UI，只提供計算結果或發布數據。
* **Token 最佳化**：修改某一項算法時，只需告訴 AI「請修改 `Sources/Services/XXXService.swift`」，AI 只需讀取該 80 行代碼即可精確動工。

### 步驟 3：組合狀態流 (State Management in AppModel)
* 在 `Models/AppModel.swift` 中：
  - 統一持有 `@Published` 變數。
  - 設定定時器（Timer）或硬體通知回呼，呼叫各個 Service 的計算結果並更新 Snapshot。

### 步驟 4：積木式 UI 拼裝 (Views Layer)
* 每個卡片獨立一個檔案（如 `CpuCard.swift`, `RamCard.swift`），行數控制在 80~150 行內。
* 在主面板（如 `DashboardView.swift`）中以宣告方式依序載入各卡片：
  ```swift
  VStack(spacing: 12) {
      CpuCard(model: model)
      RamCard(model: model)
  }
  ```

### 步驟 5：一鍵編譯與 DMG 打包驗證
* 雙擊執行 `./Build App.command`（耗時通常小於 5 秒）。
* 雙擊執行 `./Package DMG.command` 產出對外發布的 DMG。

---

## ⚡️ 與 AI 協作「極致省 Token」三大黃金指令

與 AI Pair-Programming 時，切忌貼入整個專案！請使用以下模式：

| 溝通情境 | ❌ 傳統高消耗方式（燒 Token） | ✅ SOP 精準方式（省 85% Token） |
| :--- | :--- | :--- |
| **新增小功能** | 把幾千行的主檔案全部貼給 AI 叫他改 | 「請在 `Sources/Services/` 新增 `XxxService.swift`，輸入為 `A`，輸出為 `B`」 |
| **調整介面** | 讓 AI 重寫整個主畫面 View | 「請修改 `Sources/Views/Dashboard/CpuCard.swift`，把溫度標籤改成橘色」 |
| **修復編譯錯誤** | 貼上整個專案代碼問哪裡錯 | 只把 Terminal 報錯訊息中的 **那一行** 與前後 5 行貼給 AI |

---

## 🛡️ macOS 權限與沙盒避坑速查表 (TCC Guard)

若 App 調用了敏感硬體或系統功能，**必須在編譯時的 `Info.plist` 中聲明說明文字**，否則啟動時會立即被系統發送 `SIGABRT` 崩潰（未預期的結束）：

| 調用功能 | 必須宣告的 Info.plist Key | 範例說明文字 (繁體中文) |
| :--- | :--- | :--- |
| **藍牙周邊 / 配件** | `NSBluetoothAlwaysUsageDescription`<br>`NSBluetoothPeripheralUsageDescription` | 「需要讀取已配對的藍牙設備，以顯示其電量狀態。」 |
| **行事曆 / 行程** | `NSCalendarsUsageDescription` | 「需要讀取行事曆行程，以提前建議充滿電量。」 |
| **AppleScript / iMessage**| `NSAppleEventsUsageDescription` | 「需要發送通知訊息至您的裝置。」 |
| **開機自啟動** | 採用現代 `SMAppService.mainApp` API | 需引導使用者於「系統設定」>「登入項目」中允許。 |

---

## 💿 標準編譯腳本模板 (`Build App.command`)

將以下模板存於專案根目錄，命名為 `Build App.command` 並賦予執行權限（`chmod +x`）：

```bash
#!/bin/zsh
set -e
cd "$(dirname "$0")"

APP_NAME="MyMacApp"
APP="$(pwd)/${APP_NAME}.app"
BUILD_CACHE="${TMPDIR:-/private/tmp}/${APP_NAME}-build-cache"
mkdir -p "$BUILD_CACHE/x86_64" "$BUILD_CACHE/arm64"

# 1. 自動收集 Sources 目錄下所有模組化檔案
SWIFT_SOURCES=(Sources/App/*.swift Sources/Models/*.swift Sources/Services/*.swift Sources/Views/**/*.swift)

# 2. 編譯 Universal 雙架構二進制檔
xcrun swiftc -parse-as-library -O -target x86_64-apple-macosx13.0 -framework SwiftUI -framework AppKit "${SWIFT_SOURCES[@]}" -o "$BUILD_CACHE/${APP_NAME}-x86_64"
xcrun swiftc -parse-as-library -O -target arm64-apple-macosx13.0 -framework SwiftUI -framework AppKit "${SWIFT_SOURCES[@]}" -o "$BUILD_CACHE/${APP_NAME}-arm64"
lipo -create "$BUILD_CACHE/${APP_NAME}-x86_64" "$BUILD_CACHE/${APP_NAME}-arm64" -output "$BUILD_CACHE/${APP_NAME}"

# 3. 組裝 .app 套件結構
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD_CACHE/${APP_NAME}" "$APP/Contents/MacOS/${APP_NAME}"
chmod +x "$APP/Contents/MacOS/${APP_NAME}"

# 4. 寫入 Info.plist
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>${APP_NAME}</string>
<key>CFBundleIdentifier</key><string>local.dev.${APP_NAME}</string>
<key>CFBundleName</key><string>${APP_NAME}</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST

# 5. Ad-hoc 簽名並安裝
codesign --force --deep --sign - "$APP"
cp -R "$APP" "/Applications/${APP_NAME}.app"
echo "✅ 編譯成功並已同步安裝至 /Applications/${APP_NAME}.app"
```

---

## 🔒 源碼保留與資產備份最佳實踐
1. **GitHub 儲存庫設定為 Private**：
   - 終身封閉源碼：`gh repo edit --visibility private`。
2. **本機離線 Zip 備份**：
   - 每次發布重要版本時，執行一鍵過濾壓縮（排除 `.git`、編譯產物與暫存檔）：
     ```bash
     zip -rq ~/Desktop/${APP_NAME}_Source_Backup_v1.0.zip Sources/ *.command README.md -x "*.DS_Store"
     ```
3. **保持乾淨桌面**：
   - 僅保留最新版的 `.dmg` 與 `_Source_Backup.zip`，舊版定期歸檔。

---
*本 SOP 已由 Battery Logger 2.0.0 實戰驗證，具備頂級商業軟體之穩定度與最少維護成本。*
