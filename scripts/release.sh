#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

PUBLIC_REPO_DEFAULT="/Users/matt/Documents/Codex/2026-09-23/new-chat/outputs"
PUBLIC_REPO="${PUBLIC_REPO:-$PUBLIC_REPO_DEFAULT}"

PUSH_TO_GITHUB=false
for arg in "$@"; do
    case "$arg" in
        --push-github)
            PUSH_TO_GITHUB=true
            ;;
        --help|-h)
            echo "使用方式: ./scripts/release.sh [--push-github]"
            echo "預設只在本地執行測試、編譯 Universal Binary、打包 DMG 並嚴格執行原始碼防外洩檢查。"
            exit 0
            ;;
    esac
done

echo "=========================================================="
echo "  Battery Logger macOS 自動化發布檢查流程"
echo "=========================================================="

VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
BUILD_NUM="$(tr -d '[:space:]' < "$ROOT_DIR/BUILD_NUMBER")"
echo "發布版本: v${VERSION} (Build ${BUILD_NUM})"

# 1. 執行核心單元測試
echo "\n[1/5] 執行 Swift Testing 單元測試..."
swift test

# 2. 編譯 Universal Binary App
echo "\n[2/5] 編譯 Universal Binary App..."
./scripts/build.sh release

# 3. 打包 DMG
echo "\n[3/5] 打包發布用 DMG 映像檔..."
./scripts/package_dmg.sh

DMG_NAME="Battery_Logger_macOS_v${VERSION}.dmg"
if [ ! -f "$ROOT_DIR/$DMG_NAME" ]; then
    echo "錯誤：找不到產生的 DMG 檔案：$DMG_NAME"
    exit 1
fi

DMG_SIZE=$(stat -f%z "$ROOT_DIR/$DMG_NAME" 2>/dev/null || wc -c < "$ROOT_DIR/$DMG_NAME")
echo "DMG 產物大小: $DMG_SIZE 位元組"

# 4. 強制原始碼防外洩檢查 (Critical Source Code Privacy Guard)
echo "\n[4/5] 執行公開發布資料庫原始碼防外洩檢查..."
if [ -d "$PUBLIC_REPO" ]; then
    echo "正在檢查公開倉儲目錄: $PUBLIC_REPO"
    LEAKED_FILES=$(find "$PUBLIC_REPO" -type f \( -name "*.swift" -o -name "*.c" -o -name "*.h" -o -name "*.command" -o -name "*.yml" -o -name "*.yaml" \) 2>/dev/null || true)
    if [ -n "$LEAKED_FILES" ]; then
        echo "=========================================================="
        echo "🚨 嚴重安全性警報：偵測到公開目錄含有原始碼檔案！"
        echo "$LEAKED_FILES"
        echo "已立即中止發布流程。請務必清理公開目錄後重試。"
        echo "=========================================================="
        exit 1
    fi
    echo "✅ 公開目錄安全檢查通過：未含有任何原始碼檔案。"
else
    echo "ℹ️ 公開倉儲目錄不存在，跳過外部檢查。"
fi

# 5. 更新 appcast.xml 條目
echo "\n[5/5] 同步更新 appcast.xml 發布資訊..."
PUB_DATE=$(LC_ALL=en_US.UTF-8 date -u "+%a, %d %b %Y %H:%M:%S +0000")
cat > "$ROOT_DIR/appcast.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
    <channel>
        <title>Battery Logger macOS Updates</title>
        <link>https://github.com/mic1491/Battery-Logger-macOS</link>
        <description>Most recent updates for Battery Logger for macOS.</description>
        <language>zh-Hant</language>
        <item>
            <title>Version ${VERSION}</title>
            <sparkle:releaseNotesLink>https://github.com/mic1491/Battery-Logger-macOS/releases/tag/v${VERSION}</sparkle:releaseNotesLink>
            <pubDate>${PUB_DATE}</pubDate>
            <enclosure
                url="https://github.com/mic1491/Battery-Logger-macOS/releases/download/v${VERSION}/${DMG_NAME}"
                sparkle:version="${BUILD_NUM}"
                sparkle:shortVersionString="${VERSION}"
                length="${DMG_SIZE}"
                type="application/octet-stream" />
        </item>
    </channel>
</rss>
EOF
echo "✅ appcast.xml 已更新完成。"

echo "\n=========================================================="
echo "🎉 本地發布前置檢核全部順利通過！"
echo "產物路徑: $ROOT_DIR/$DMG_NAME"
echo "=========================================================="

if [[ "$PUSH_TO_GITHUB" == "true" ]]; then
    echo "正在發布至 GitHub Releases..."
    if command -v gh >/dev/null 2>&1; then
        gh release create "v${VERSION}" "$ROOT_DIR/$DMG_NAME" --title "Battery Logger macOS v${VERSION}" --notes "Battery Logger macOS v${VERSION} 發布。"
        echo "✅ GitHub Release 發布成功！"
    else
        echo "未找到 gh 指令，請使用 GitHub 網頁版上傳 $DMG_NAME。"
    fi
else
    echo "提示：遵循安全原則，本腳本預設不自動推送至公開 GitHub。"
    echo "若 Matt 後續明確要求發布，可帶上 --push-github 參數執行。"
fi
