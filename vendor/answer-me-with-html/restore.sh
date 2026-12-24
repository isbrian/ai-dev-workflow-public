#!/usr/bin/env bash
# 還原 answer-me-with-html 的 upstream clone，並套用本機鎖定設定。
#
# upstream/ 被 .gitignore 排除，換機器 clone 本 repo 後需要跑這支重建。
# 冪等：已存在的東西會跳過，可重複執行。需要網路（clone upstream）。
# 不需要 npm install：CLI 已打包成 upstream/skills/answer-me-with-html/scripts/am.mjs，只需 Node.js 20+。
set -euo pipefail

VENDOR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${VENDOR_DIR}"

# shellcheck source=vendor.env
. "${VENDOR_DIR}/vendor.env"

say() { echo "[answer-me-with-html] $*"; }

# ── 1. Node.js 20+ ───────────────────────────────────────────────────
if ! command -v node >/dev/null 2>&1; then
  say "❌ 找不到 node。安裝：brew install node，然後重跑本腳本"
  exit 1
fi
node_major="$(node -p 'process.versions.node.split(".")[0]')"
if [ "${node_major}" -lt 20 ]; then
  say "❌ Node.js 需 20 以上，目前 $(node --version)"
  exit 1
fi

# ── 2. upstream clone ────────────────────────────────────────────────
if [ -d "upstream/.git" ]; then
  say "upstream/ 已存在，跳過 clone"
else
  say "clone ${VENDOR_UPSTREAM_URL}"
  git clone --quiet "${VENDOR_UPSTREAM_URL}" upstream
fi

# ── 3. local-tw 分支 = 鎖定 commit + patches ──────────────────────────
up=(git -C upstream)
if "${up[@]}" show-ref --verify --quiet "refs/heads/${VENDOR_LOCAL_BRANCH}"; then
  "${up[@]}" checkout --quiet "${VENDOR_LOCAL_BRANCH}"
  # 鎖定 commit 改了（別台機器更新了 vendor.env）但本機 local-tw 還在舊基底上
  if ! "${up[@]}" merge-base --is-ancestor "${VENDOR_PINNED_COMMIT}" HEAD 2>/dev/null; then
    say "❌ ${VENDOR_LOCAL_BRANCH} 不含鎖定 commit ${VENDOR_PINNED_COMMIT:0:8}（vendor.env 已更新）"
    say "   依 PINNED_COMMIT.md「更新上游版本」rebase，或刪掉 upstream/ 後重跑本腳本"
    exit 1
  fi
  # 別台機器新增或移除了 patch，本機 local-tw 還是舊的那組
  n_commits="$("${up[@]}" rev-list --count "${VENDOR_PINNED_COMMIT}..HEAD")"
  n_patches="$(find "${VENDOR_DIR}/${VENDOR_PATCHES_DIR}" -name '*.patch' | wc -l | tr -d ' ')"
  if [ "${n_commits}" != "${n_patches}" ]; then
    say "❌ ${VENDOR_LOCAL_BRANCH} 有 ${n_commits} 個 commit，${VENDOR_PATCHES_DIR}/ 有 ${n_patches} 個 patch"
    say "   重建：git -C upstream checkout --detach && git -C upstream branch -D ${VENDOR_LOCAL_BRANCH}，再重跑本腳本"
    exit 1
  fi
  say "分支 ${VENDOR_LOCAL_BRANCH} 已存在（${n_patches} 個 patch），跳過 patch 套用"
else
  if ! "${up[@]}" cat-file -e "${VENDOR_PINNED_COMMIT}^{commit}" 2>/dev/null; then
    "${up[@]}" fetch --quiet origin
  fi
  say "從 ${VENDOR_PINNED_COMMIT:0:8} 建立 ${VENDOR_LOCAL_BRANCH} 並套用 patches"
  "${up[@]}" checkout --quiet -b "${VENDOR_LOCAL_BRANCH}" "${VENDOR_PINNED_COMMIT}"
  patch_count=0
  for p in "${VENDOR_DIR}/${VENDOR_PATCHES_DIR}"/*.patch; do
    [ -e "${p}" ] || break
    "${up[@]}" am --quiet "${p}"
    patch_count=$((patch_count + 1))
  done
  say "已套用 ${patch_count} 個 patch"
fi

# ── 4. bundle 雜湊比對：實際被執行的是 am.mjs，不是原始碼 ─────────────
bundle="${VENDOR_DIR}/${VENDOR_SKILL_PATH}/${VENDOR_BUNDLE_FILE}"
actual="$(shasum -a 256 "${bundle}" | awk '{print $1}')"
if [ "${actual}" != "${VENDOR_BUNDLE_SHA256}" ]; then
  say "❌ am.mjs SHA-256 不符：預期 ${VENDOR_BUNDLE_SHA256:0:12}…，實際 ${actual:0:12}…"
  say "   不要使用此副本。重新審核後再更新 vendor.env（見 PINNED_COMMIT.md「更新上游版本」）"
  exit 1
fi
say "am.mjs SHA-256 相符（${actual:0:12}…）"

# ── 5. 本機鎖定設定（寫入 ~/.answer-me-with-html/config.json）─────────
# voice=system：影片配音只用 macOS say，即使日後設了 ELEVENLABS_API_KEY 也不外送文字（ADR-0001 不外送門檻）
# update_check=false：關閉每日 GitHub 版本檢查；它建議的 `npx skills update` 會另裝一份未釘版副本
am=(node "${bundle}")
"${am[@]}" config set voice system >/dev/null
"${am[@]}" config set update_check false >/dev/null
say "已設定 voice=system、update_check=false"

say "am 版本：$("${am[@]}" --version)"
say "還原完成。執行 ../../bootstrap/install.sh 建立 symlink，"
say "再跑 ../../scripts/verify-environment.sh 確認狀態。"
