#!/bin/bash
# ja-vocab-check-wrapper.sh — PostToolUse hook wrapper
# 讀 stdin JSON（Claude Code PostToolUse 格式），檢查寫入的檔案路徑：
# - 白名單路徑（~/.claude/、~/.agents/skills/）→ 跳過
# - 其他路徑的 .md/.txt 副檔名 → 觸發 ja-vocab-check.sh
# - 其他副檔名 → 跳過
# 退出碼：0 = 通過/跳過，1 = 發現日文詞組
#
# 版本：1.0.1（2026-10-25）
#   v1.0.0 的白名單含 "<專案目錄>/"。該外接磁碟目前未掛載，
#   該條永不命中，等於失效的設定。依 T-053 方案 B 的原始設計，repo 文件區
#   的定位是「⚠️ 警告（不攔截，只印出提醒）」而非「跳過」——跳過的是
#   ~/.claude/（人工設定區）與 ~/.agents/skills/（skill 文件）。
#   故移除失效條目，不新增替代條目：行為與現況一致，但白名單不再誤導。
#
# 政策依據：原始私有 repo 的 T-053 評估報告

set -euo pipefail

# 讀 stdin JSON
JSON_INPUT=$(cat)

# 用 python3 解 JSON 取得 file_path（jq 不一定裝）
FILE_PATH=$(echo "$JSON_INPUT" | python3 -c "
import json, sys
try:
    data = json.load(sys.stdin)
    # PostToolUse: tool_input.file_path  or tool_input.filePath
    ti = data.get('tool_input', {})
    print(ti.get('file_path', ti.get('filePath', '')))
except Exception:
    print('')
" 2>/dev/null || echo "")

if [[ -z "$FILE_PATH" ]]; then
  exit 0  # 無檔案路徑 → 跳過
fi

# 白名單（跳過檢查的路徑）
# 註：repo 文件區刻意不在白名單 —— T-053 方案 B 定義為「警告不跳過」；
#     跳過的只有人工設定區與 skill 文件區。
SKIP_PATHS=(
  "$HOME/.claude/"
  "$HOME/.agents/skills/"
  "$HOME/.agents/mcp-servers.md"
)

for skip in "${SKIP_PATHS[@]}"; do
  if [[ "$FILE_PATH" == "$skip"* ]]; then
    exit 0  # 白名單命中 → 跳過
  fi
done

# 只檢查文字類檔案
case "$FILE_PATH" in
  *.md|*.txt|*.markdown) ;;
  *) exit 0 ;;  # 非文字檔 → 跳過
esac

# 執行原版檢查
JA_VOCAB_CHECK="$HOME/.claude/scripts/ja-vocab-check.sh"
if [[ ! -x "$JA_VOCAB_CHECK" ]]; then
  exit 0  # 原版不存在 → 跳過（避免 hook 報錯）
fi

# 目標檔已不存在（寫入後被刪除）→ 跳過。
# 不跳過的話 ja-vocab-check.sh 會以 exit 2（用法錯誤）結束，而 exit 2 在
# Claude Code 的 hook 語意裡是「阻擋」，會把 stderr 餵回 Claude，語意不符。
if [[ ! -f "$FILE_PATH" ]]; then
  exit 0
fi

"$JA_VOCAB_CHECK" "$FILE_PATH"
