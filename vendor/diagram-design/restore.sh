#!/usr/bin/env bash
# 還原 diagram-design 的 upstream clone 與 Python 環境。
#
# upstream/ 與 .venv/ 被 .gitignore 排除（29MB 第三方 repo + 含絕對路徑的 venv），
# 所以換機器 clone 本 repo 後需要跑這支把它們重建起來。
#
# 冪等：已存在的東西會跳過，可重複執行。
# 需要網路（clone upstream）。字體只檢查不自動安裝。
set -euo pipefail

VENDOR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${VENDOR_DIR}"

# shellcheck source=vendor.env
. "${VENDOR_DIR}/vendor.env"

say() { echo "[diagram-design] $*"; }

# ── 1. upstream clone ────────────────────────────────────────────────
if [ -d "upstream/.git" ]; then
  say "upstream/ 已存在，跳過 clone"
else
  say "clone ${VENDOR_UPSTREAM_URL}"
  git clone --quiet "${VENDOR_UPSTREAM_URL}" upstream
fi

cd upstream

# ── 2. pin 到鎖定 commit ─────────────────────────────────────────────
current="$(git rev-parse HEAD)"
if [ "${current}" != "${VENDOR_PINNED_COMMIT}" ]; then
  say "checkout pinned commit ${VENDOR_PINNED_COMMIT:0:8}"
  git fetch --quiet origin
  git checkout --quiet "${VENDOR_PINNED_COMMIT}"
fi

# ── 3. local-tw 分支 + 套用 patches ──────────────────────────────────
if git show-ref --verify --quiet "refs/heads/${VENDOR_LOCAL_BRANCH}"; then
  say "分支 ${VENDOR_LOCAL_BRANCH} 已存在，跳過 patch 套用"
  git checkout --quiet "${VENDOR_LOCAL_BRANCH}"
else
  say "建立 ${VENDOR_LOCAL_BRANCH} 並套用 patches"
  git checkout --quiet -b "${VENDOR_LOCAL_BRANCH}"
  patch_count=0
  for p in "../${VENDOR_PATCHES_DIR}"/*.patch; do
    [ -e "${p}" ] || { say "找不到 patch 檔，跳過"; break; }
    git am --quiet "${p}"
    patch_count=$((patch_count + 1))
  done
  say "已套用 ${patch_count} 個 patch"
fi

cd "${VENDOR_DIR}"

# ── 4. Python 環境 ───────────────────────────────────────────────────
if [ -x ".venv/bin/python" ]; then
  say ".venv 已存在，跳過建立"
else
  if command -v uv >/dev/null 2>&1; then
    say "建立 .venv（Python 3.12）"
    uv venv --python 3.12 .venv
    uv pip install --quiet --python .venv/bin/python playwright pillow
  else
    say "⚠️ 找不到 uv，略過 .venv 建立。PNG 匯出與 lint 工具將無法使用。"
    say "   安裝方式：brew install uv，然後重跑本腳本"
  fi
fi

# ── 5. Chromium（PNG 匯出用）───────────────────────────────────────────
if [ -x ".venv/bin/playwright" ]; then
  if .venv/bin/playwright install chromium --dry-run 2>/dev/null | grep -q "Install location"; then
    loc="$(.venv/bin/playwright install chromium --dry-run 2>/dev/null | awk '/Install location/{print $3; exit}')"
    if [ -d "${loc}" ]; then
      say "Chromium 已在 cache（${loc##*/}），零下載"
    else
      say "Chromium 未安裝，執行 .venv/bin/playwright install chromium"
      .venv/bin/playwright install chromium
    fi
  fi
fi

# ── 6. 字體（只檢查不自動裝：屬系統層改動）──────────────────────────────
missing_fonts=()
for f in "Geist" "GeistMono" "InstrumentSerif" "NotoSansTC" "NotoSerifTC"; do
  # shellcheck disable=SC2144
  if ! ls "${HOME}/Library/Fonts/${f}"* >/dev/null 2>&1; then
    missing_fonts+=("${f}")
  fi
done
if [ "${#missing_fonts[@]}" -eq 0 ]; then
  say "5 套 OFL 字體皆已安裝"
else
  say "⚠️ 缺少字體：${missing_fonts[*]}"
  say "   繁中會 fallback 到 PingFang TC（document-generation 對 PPTX 管線禁用的字體）"
  say "   安裝：brew install --cask font-geist font-geist-mono font-instrument-serif \\"
  say "                            font-noto-sans-tc font-noto-serif-tc"
fi

say "還原完成。執行 ../../bootstrap/install.sh 建立 symlink，"
say "再跑 ../../scripts/verify-environment.sh 確認狀態。"
