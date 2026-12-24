#!/usr/bin/env bash
# Markdown → 自包含 HTML（零外連），並驗證產出確實沒有遠端資源請求。
#
# 用法：md2html.sh <input.md> [output.html]
#   省略 output 時，與輸入同目錄、同檔名、副檔名換成 .html
#
# 為什麼要驗證零外連：ADR-0001 把「資料外送」列為 🔴 硬性淘汰門檻。
# 報告 HTML 一旦引用遠端字體或 script，開啟報告的人（可能是客戶）的
# IP 與 User-Agent 就會送給第三方。這不是最佳實務，是產出的前提。
#
# ponytail: dep: pandoc（已安裝）| upgrade if: 需要 Mermaid 渲染，加 mermaid-filter 前置步驟
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CSS="${SKILL_DIR}/assets/report.css"

if [ $# -lt 1 ]; then
  echo "用法：md2html.sh <input.md> [output.html]" >&2
  exit 2
fi

src="$1"
out="${2:-${src%.md}.html}"

[ -f "${src}" ] || { echo "找不到輸入檔：${src}" >&2; exit 1; }
[ -f "${CSS}" ] || { echo "找不到樣式表：${CSS}" >&2; exit 1; }

command -v pandoc >/dev/null 2>&1 || {
  echo "找不到 pandoc。安裝：brew install pandoc" >&2
  exit 1
}

# ── 前置檢查：來源不得引用遠端圖片 ─────────────────────────────
# --embed-resources 會在產檔時「真的去下載」遠端資源。等事後檢查發現時，
# 請求已經從這台機器送出去了（實測會直接對外連線）。所以必須在跑 pandoc
# 之前就擋掉，不能只靠事後驗證。
if grep -qEi '!\[[^]]*\]\((https?:)?//|<img[^>]+src="(https?:)?//' "${src}"; then
  echo "[md2html] ✗ 來源引用了遠端圖片，pandoc 會在產檔時對外下載：" >&2
  grep -nEi '!\[[^]]*\]\((https?:)?//|<img[^>]+src="(https?:)?//' "${src}" >&2
  echo "[md2html]   請先把圖片下載到本機，改用相對路徑引用。" >&2
  exit 1
fi

# 標題取第一個 H1，pandoc 少了 title 會發警告且 <title> 會空白
title="$(awk '/^# /{sub(/^# /,""); print; exit}' "${src}")"
[ -n "${title}" ] || title="$(basename "${src}" .md)"

# --standalone 會用 metadata title 渲染一個標題區塊，正文的第一個 H1 會再印一次，
# 標題變成重複出現，且 TOC 第一項會指向文件自己。先把正文的第一個 H1 拿掉。
body="$(mktemp)"
awk 'BEGIN { dropped = 0 }
     /^# / && !dropped { dropped = 1; next }
     { print }' "${src}" > "${body}"

# --embed-resources 會把本機 CSS/圖片內嵌成 data URI，產出單一檔案可直接寄送。
# ponytail: one-liner: pandoc --embed-resources | upgrade if: 報告需要互動行為，改走 document-generation
pandoc "${body}" \
  --from=gfm \
  --to=html5 \
  --standalone \
  --embed-resources \
  --toc --toc-depth=2 \
  --css="${CSS}" \
  --resource-path="$(dirname "${src}")" \
  --metadata title="${title}" \
  --metadata lang=zh-Hant \
  --output="${out}"

rm -f "${body}"

# ── 零外連驗證（fail-closed）───────────────────────────────────
# 只擋「被動載入的子資源」。正文裡的 <a href="https://..."> 是使用者點了才連，
# 不算外送，不在阻擋範圍。
#
# 檢查前先剝掉 <pre> 與 <code> 的內容：談論網頁安全的報告本身就會把
# @import、<link href=…> 寫在程式碼區塊裡當範例，不剝會誤報。
# （本 skill 產出的第一份報告就踩到了這個。）
scrubbed="$(mktemp)"
trap 'rm -f "${scrubbed}"' EXIT
perl -0777 -pe 's{<pre\b.*?</pre>}{}gsi; s{<code\b.*?</code>}{}gsi' "${out}" > "${scrubbed}"

leak=0
check() {
  local label="$1" pattern="$2"
  if grep -qEi "${pattern}" "${scrubbed}"; then
    echo "  ✗ ${label}" >&2
    grep -oEi "${pattern}.{0,60}" "${scrubbed}" | head -3 >&2
    leak=1
  fi
}

check "遠端樣式表 <link href=http…>"  '<link[^>]+href="(https?:)?//'
check "遠端 script <script src=http…>" '<script[^>]+src="(https?:)?//'
check "遠端圖片 <img src=http…>"       '<img[^>]+src="(https?:)?//'
check "遠端 CSS @import"               '@import[[:space:]]+(url\()?["'"'"']?(https?:)?//'
check "CSS url(http…)"                 'url\(["'"'"']?(https?:)?//'

if [ "${leak}" -ne 0 ]; then
  echo "[md2html] ✗ 產出含遠端資源，已保留檔案供檢查：${out}" >&2
  exit 1
fi

bytes="$(wc -c < "${out}" | tr -d ' ')"
echo "[md2html] ✓ ${out}（${bytes} bytes，外部請求 0）"
