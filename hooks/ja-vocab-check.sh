#!/bin/bash
# ja-vocab-check.sh — 檢查檔案內是否有日文詞組混入繁中
# 用法：ja-vocab-check.sh <file>
# 退出碼：0 = 乾淨（或僅有共用詞提示），1 = 發現日文詞組，2 = 用法錯誤
#
# 版本：1.2.0（2026-10-25，詞表分級降噪）
#   v1.0.0 用 `declare -A VOCAB=(["手順"]="步驟／流程" ...)` 存關聯陣列。
#   macOS 內建 bash 3.2 會把 ["手順"] 這種含非 ASCII 的下標當算術式
#   求值 → syntax error: invalid arithmetic operator → 整個 declare 失敗
#   → 詞表為空 → 迴圈不執行 → 永遠印「✅ 無日文詞組混入」並 exit 0。
#   2026-10-25 實測確認（bash 3.2.57，本機唯一 bash 版本）。
#   v1.1.0 改用「<日文詞組>|<繁中建議>」逐行純文字表格：bash 3.2 / 5.x 行為一致，
#   並把計數從「比對到的行數」改為「實際出現次數」。
#
#   v1.1.0 修復後的新問題：詞表裡的「軽微／確認／設計」是繁中合法用詞，卻與真正
#   的日文詞組（例如「手順」「課題」）一起逐詞告警 → 幾乎每份中文文件都被轟炸，
#   真正要提示的訊號被噪音淹沒（T-053 已預警誤殺率問題）。
#   v1.2.0 分兩級：
#     HARD（真日文詞組，繁中不會這樣用）→ 逐詞告警，exit 1
#     SOFT（中日共用高頻詞，非誤植）→ 彙整成一行提示，不影響 exit code
#
# 詞表來源與政策：見原始私有 repo 的 T-053 評估報告
#   （方案 B：PostToolUse + 路徑白名單；repo 文件區為「警告」不跳過）

set -euo pipefail

FILE="${1:-}"
if [[ -z "$FILE" ]] || [[ ! -f "$FILE" ]]; then
  echo "用法: $0 <file>" >&2
  exit 2
fi

# HARD 詞表：<日文詞組>|<繁中建議>（以 | 分隔，避免引號與空白解析問題）
VOCAB_LIST='
手順|步驟／流程
手順書|手冊
課題|任務／議題
実装|實作
関する|關於
発生|發生
解消|解決
連携|串接／銜接
対応|處理／對應
属性|屬性
仕様|規格／規格說明
納品|交付
リリース|發布／上線
デプロイ|部署
サーバー|伺服器
クライアント|用戶端
'

# SOFT 詞表：中日共用、繁中完全合法，只作語感提醒，不影響 exit code
SOFT_LIST='
軽微|輕微
確認|確認
設計|設計
'

FOUND=0
while IFS='|' read -r word suggest; do
  [ -n "$word" ] || continue
  # 實際出現次數（grep -o 逐一列出比對後計數），不是比對到的行數
  COUNT="$(grep -o -- "$word" "$FILE" 2>/dev/null | wc -l | tr -d ' ' || true)"
  if [ "${COUNT:-0}" -gt 0 ]; then
    # 用 ${word} 而非 $word：bash 在 UTF-8 locale 下會把後面的中文字元
    # （如「）併入變數名，$word「 會變成未定義變數 word「 → set -u 直接中止。
    echo "⚠️  發現日文詞組「${word}」（建議改：${suggest}）：${COUNT} 處" >&2
    FOUND=1
  fi
done <<EOF
${VOCAB_LIST}
EOF

# SOFT 詞彙整成單行提示（不逐詞轟炸，也不影響 exit code）
SOFT_HITS=""
while IFS='|' read -r word suggest; do
  [ -n "$word" ] || continue
  COUNT="$(grep -o -- "$word" "$FILE" 2>/dev/null | wc -l | tr -d ' ' || true)"
  if [ "${COUNT:-0}" -gt 0 ]; then
    SOFT_HITS="${SOFT_HITS} ${word}(${COUNT})"
  fi
done <<EOF
${SOFT_LIST}
EOF
if [ -n "${SOFT_HITS}" ]; then
  echo "ℹ️  另有中日共用詞（非日文誤植，僅供語感參考）：${SOFT_HITS# }" >&2
fi

if [[ $FOUND -eq 0 ]]; then
  echo "✅ 檔案 $FILE 無日文詞組混入"
  exit 0
else
  exit 1
fi
