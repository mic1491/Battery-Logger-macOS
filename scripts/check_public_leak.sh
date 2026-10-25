#!/bin/zsh
# 公開發布目錄防外洩檢查（白名單制）：只允許發布產物與說明文件，其餘任何檔案一律視為外洩
# 使用方式: ./scripts/check_public_leak.sh [公開目錄路徑]
set -euo pipefail

PUBLIC_REPO="${1:-${PUBLIC_REPO:-/Users/matt/Documents/Codex/2026-09-23/new-chat/outputs}}"

if [ ! -d "$PUBLIC_REPO" ]; then
  echo "ℹ️ 公開倉儲目錄不存在，跳過防外洩檢查：$PUBLIC_REPO"
  exit 0
fi

echo "正在以白名單檢查公開目錄: $PUBLIC_REPO"
DISALLOWED=$(cd "$PUBLIC_REPO" && find . -path ./.git -prune -o -type f -print | sed 's|^\./||' | grep -vE \
  -e '\.(dmg|icns|png|svg)$' \
  -e '(^|/)(appcast\.xml|README\.md|LICENSE|\.DS_Store|\.gitignore|\.gitattributes)$' \
  || true)

if [ -n "$DISALLOWED" ]; then
  echo "=========================================================="
  echo "🚨 嚴重安全性警報：公開目錄含有白名單以外的檔案！"
  echo "$DISALLOWED"
  echo "允許：.dmg / .icns / .png / .svg / appcast.xml / README.md / LICENSE"
  echo "已立即中止。請清理公開目錄後重試。"
  echo "=========================================================="
  exit 1
fi
echo "✅ 公開目錄白名單檢查通過。"
