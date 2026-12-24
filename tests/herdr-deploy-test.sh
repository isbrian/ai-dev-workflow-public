#!/usr/bin/env bash
# herdr/deploy.sh 行為測試：全部在暫時 HOME 下執行，不碰真實 ~/.config 與 ~/.local/bin。
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPLOY="${REPO_ROOT}/herdr/deploy.sh"
pass=0
fail=0
ok() { echo "  PASS: $1"; pass=$((pass + 1)); }
ng() { echo "  FAIL: $1"; fail=$((fail + 1)); }
check() { if eval "$2"; then ok "$1"; else ng "$1"; fi; }

new_home() {
  H="$(mktemp -d)"
  T="${H}/.config/herdr-core/templates"
  B="${H}/.local/bin"
  AGY=""
}
fake_hc() { mkdir -p "${B}"; printf '#!/bin/sh\n' > "${B}/hc"; chmod +x "${B}/hc"; }
fake_agy() { mkdir -p "${B}"; printf '#!/bin/sh\n' > "${B}/agy"; chmod +x "${B}/agy"; AGY="${B}/agy"; }
run() { HOME="${H}" AGY_BIN="${AGY:-${H}/no-agy}" bash "${DEPLOY}" "$@" 2>&1; }

echo "== 1. 沒有 herdr-core：整段略過 =="
new_home
out="$(run)"; rc=$?
check "exit 0" '[ "$rc" -eq 0 ]'
check "提示略過" 'printf "%s" "$out" | grep -q "略過 Herdr 多代理部署"'
check "沒有寫入任何 template" '[ ! -e "${T}" ]'
check "沒有寫入 agy-helper" '[ ! -e "${B}/agy-helper" ]'
rm -rf "${H}"

echo "== 2. 有 hc、沒有 agy：略過 rd-gemini.md 並印出說明 =="
new_home; fake_hc
out="$(run)"; rc=$?
check "exit 0" '[ "$rc" -eq 0 ]'
check "印出略過 rd-gemini 說明" 'printf "%s" "$out" | grep -q "未偵測到 agy，略過 rd-gemini"'
check "只部署 1 個 template（rd-codex.md）" '[ "$(ls "${T}"/*.md 2>/dev/null | wc -l | tr -d " ")" = 1 ] && [ -f "${T}/rd-codex.md" ]'
check "不部署 rd-gemini.md 與 hc-gemini" '[ ! -e "${T}/rd-gemini.md" ] && [ ! -e "${B}/hc-gemini" ]'
check "agy-helper 已部署且具 +x" '[ -x "${B}/agy-helper" ]'
out="$(run --check)"; rc=$?
check "無 agy 狀態下 --check exit 0" '[ "$rc" -eq 0 ]'
check "無 agy 狀態下 --check 回報 1 個 template 與 1 個工具" 'printf "%s" "$out" | grep -q "1 個 template 與 1 個工具"'
rm -rf "${H}"

echo "== 2b. AGY_BIN 指向不可執行檔：視同無 agy =="
new_home; fake_hc
printf '#!/bin/sh\n' > "${H}/non-exec-agy"
AGY="${H}/non-exec-agy"
out="$(run)"; rc=$?
check "exit 0" '[ "$rc" -eq 0 ]'
check "印出略過 rd-gemini 說明" 'printf "%s" "$out" | grep -q "未偵測到 agy，略過 rd-gemini"'
check "不部署 rd-gemini.md" '[ ! -e "${T}/rd-gemini.md" ]'
check "仍部署 rd-codex.md" '[ -f "${T}/rd-codex.md" ]'
rm -rf "${H}"

echo "== 2c. 無 agy 且目標已有 rd-gemini.md：--check 回報殘留、部署備份後移除 =="
new_home; fake_hc
run >/dev/null
echo "stale rd-gemini" > "${T}/rd-gemini.md"
out="$(run --check)"; rc=$?
check "--check exit 1" '[ "$rc" -eq 1 ]'
check "--check 回報殘留 rd-gemini.md" 'printf "%s" "$out" | grep -q "殘留已退役檔案：.*rd-gemini.md"'
check "--check 不刪除檔案" '[ -f "${T}/rd-gemini.md" ]'
out="$(run)"; rc=$?
check "部署 exit 0" '[ "$rc" -eq 0 ]'
check "部署移除 rd-gemini.md" '[ ! -e "${T}/rd-gemini.md" ]'
check "舊 rd-gemini.md 已備份" 'grep -q "stale rd-gemini" "${H}/.claude/backups/herdr/"*/rd-gemini.md'
out="$(run --check)"; rc=$?
check "移除後 --check exit 0" '[ "$rc" -eq 0 ]'
rm -rf "${H}"

echo "== 3. 正常部署（有 agy）：範本部署、佔位符代換與 bin 工具複製 =="
new_home; fake_hc; fake_agy
run >/dev/null
check "2 個 template 已部署" '[ "$(ls "${T}"/*.md 2>/dev/null | wc -l | tr -d " ")" = 2 ]'
check "rd-gemini.md 已部署（agy --mode auto）" 'grep -q "^command: agy --mode auto$" "${T}/rd-gemini.md"'
check "rd-codex.md 已部署" '[ -f "${T}/rd-codex.md" ]'
check "沒有殘留 __HOME__ 佔位符" '! grep -q "__HOME__" "${T}"/*.md'
check "agy-helper 已部署、具 +x 且與正本一致" '[ -x "${B}/agy-helper" ] && cmp -s "${REPO_ROOT}/herdr/bin/agy-helper" "${B}/agy-helper"'

echo "== 3b. 透過 PATH 偵測 agy（不設 AGY_BIN） =="
H_PATH="$(mktemp -d)"
mkdir -p "${H_PATH}/.local/bin"
printf '#!/bin/sh\n' > "${H_PATH}/.local/bin/hc"
printf '#!/bin/sh\n' > "${H_PATH}/.local/bin/agy"
chmod +x "${H_PATH}/.local/bin/hc" "${H_PATH}/.local/bin/agy"
out="$(HOME="${H_PATH}" PATH="${H_PATH}/.local/bin:/usr/bin:/bin" env -u AGY_BIN bash "${DEPLOY}" 2>&1)"; rc=$?
check "PATH 偵測 agy exit 0" '[ "$rc" -eq 0 ]'
check "PATH 偵測 agy 部署 rd-gemini.md" '[ -f "${H_PATH}/.config/herdr-core/templates/rd-gemini.md" ]'
rm -rf "${H_PATH}"

echo "== 4. 重跑冪等 =="
out="$(run)"
check "重跑不寫入任何檔案" '! printf "%s" "$out" | grep -q "deployed:\|updated:\|removed retired:"'
out="$(run --check)"; rc=$?
check "--check exit 0" '[ "$rc" -eq 0 ]'
check "--check 回報 template 與工具數量" 'printf "%s" "$out" | grep -q "2 個 template 與 1 個工具"'

echo "== 5. 目標被改動：--check 抓得到、部署會備份後覆蓋 =="
echo "# 手改" >> "${T}/rd-codex.md"
out="$(run --check)"; rc=$?
check "--check exit 1" '[ "$rc" -eq 1 ]'
check "--check 指出落差檔案" 'printf "%s" "$out" | grep -q "落差：.*rd-codex.md"'
check "--check 不修改檔案" 'grep -q "# 手改" "${T}/rd-codex.md"'
out="$(run)"
check "部署回報 updated" 'printf "%s" "$out" | grep -q "updated: .*rd-codex.md"'
check "舊檔已備份" 'grep -q "# 手改" "${H}/.claude/backups/herdr/"*/rd-codex.md'
check "內容已還原" '! grep -q "# 手改" "${T}/rd-codex.md"'
out="$(run --check)"; rc=$?
check "還原後 --check exit 0" '[ "$rc" -eq 0 ]'

echo "== 5b. agy-helper 內容漂移與 +x 權限漂移：--check 抓得到、部署備份還原並補回 +x =="
echo "# 手改 agy-helper" >> "${B}/agy-helper"
out="$(run --check)"; rc=$?
check "內容漂移 --check exit 1" '[ "$rc" -eq 1 ]'
check "內容漂移 --check 指出 agy-helper 落差" 'printf "%s" "$out" | grep -q "落差：.*agy-helper"'
check "內容漂移 --check 不修改 agy-helper" 'grep -q "# 手改 agy-helper" "${B}/agy-helper"'
out="$(run)"
check "部署回報 updated agy-helper" 'printf "%s" "$out" | grep -q "updated: .*agy-helper"'
check "舊 agy-helper 已備份" 'grep -q "# 手改 agy-helper" "${H}/.claude/backups/herdr/"*/agy-helper'
check "agy-helper 內容已還原且具 +x" '[ -x "${B}/agy-helper" ] && cmp -s "${REPO_ROOT}/herdr/bin/agy-helper" "${B}/agy-helper"'
out="$(run --check)"; rc=$?
check "內容還原後 --check exit 0" '[ "$rc" -eq 0 ]'

chmod -x "${B}/agy-helper"
out="$(run --check)"; rc=$?
check "失去 +x --check exit 1" '[ "$rc" -eq 1 ]'
check "失去 +x --check 指出權限落差" 'printf "%s" "$out" | grep -q "權限落差：.*agy-helper"'
check "失去 +x --check 不改權限" '[ ! -x "${B}/agy-helper" ]'
out="$(run)"
check "部署修復 +x 回報 updated" 'printf "%s" "$out" | grep -q "updated: .*agy-helper"'
check "agy-helper 已補回 +x 且內容一致" '[ -x "${B}/agy-helper" ] && cmp -s "${REPO_ROOT}/herdr/bin/agy-helper" "${B}/agy-helper"'
out="$(run --check)"; rc=$?
check "修復權限後 --check exit 0" '[ "$rc" -eq 0 ]'

echo "== 6. 目標被刪除：--check 回報缺少 =="
rm "${T}/rd-codex.md" "${B}/agy-helper"
out="$(run --check)"; rc=$?
check "--check exit 1" '[ "$rc" -eq 1 ]'
check "--check 回報缺少 rd-codex.md" 'printf "%s" "$out" | grep -q "缺少：.*rd-codex.md"'
check "--check 回報缺少 agy-helper" 'printf "%s" "$out" | grep -q "缺少：.*agy-helper"'
run >/dev/null
check "重跑部署補回 rd-codex.md" '[ -f "${T}/rd-codex.md" ]'
check "重跑部署補回 agy-helper 且具 +x" '[ -x "${B}/agy-helper" ] && cmp -s "${REPO_ROOT}/herdr/bin/agy-helper" "${B}/agy-helper"'

echo "== 7. 舊機殘留舊版 rd-gemini.md 與退役檔（hc-gemini、web-gemini.md、web-gemini-pool.md） =="
echo "old rd-gemini" > "${T}/rd-gemini.md"
echo "#!/bin/sh" > "${B}/hc-gemini"
chmod +x "${B}/hc-gemini"
echo "old web-gemini" > "${T}/web-gemini.md"
echo "old web-gemini-pool" > "${T}/web-gemini-pool.md"
out="$(run --check)"; rc=$?
check "--check exit 1（偵測落差與退役殘留）" '[ "$rc" -eq 1 ]'
check "--check 指出落差 rd-gemini.md" 'printf "%s" "$out" | grep -q "落差：.*rd-gemini.md"'
check "--check 指出殘留 hc-gemini" 'printf "%s" "$out" | grep -q "殘留已退役檔案：.*hc-gemini"'
check "--check 指出殘留 web-gemini.md" 'printf "%s" "$out" | grep -q "殘留已退役檔案：.*web-gemini.md"'
check "--check 指出殘留 web-gemini-pool.md" 'printf "%s" "$out" | grep -q "殘留已退役檔案：.*web-gemini-pool.md"'
out="$(run)"
check "部署覆蓋 rd-gemini.md 為新內容" 'grep -q "^command: agy --mode auto$" "${T}/rd-gemini.md"'
check "部署移除 hc-gemini" '[ ! -e "${B}/hc-gemini" ]'
check "部署移除 web-gemini.md" '[ ! -e "${T}/web-gemini.md" ]'
check "部署移除 web-gemini-pool.md" '[ ! -e "${T}/web-gemini-pool.md" ]'
check "舊 rd-gemini.md 已備份" 'grep -q "old rd-gemini" "${H}/.claude/backups/herdr/"*/rd-gemini.md'
check "舊 hc-gemini 已備份" '[ -f "${H}/.claude/backups/herdr/"*/hc-gemini ]'
check "舊 web-gemini.md 已備份" 'grep -q "old web-gemini" "${H}/.claude/backups/herdr/"*/web-gemini.md'
check "舊 web-gemini-pool.md 已備份" 'grep -q "old web-gemini-pool" "${H}/.claude/backups/herdr/"*/web-gemini-pool.md'
out="$(run --check)"; rc=$?
check "更新與清理後 --check exit 0" '[ "$rc" -eq 0 ]'
rm -rf "${H}"

echo "== 8. 參數錯誤 =="
new_home; fake_hc
out="$(run --bogus)"; rc=$?
check "未知參數 exit 2" '[ "$rc" -eq 2 ]'
rm -rf "${H}"

echo
echo "herdr-deploy-test: ${pass} passed, ${fail} failed"
[ "${fail}" -eq 0 ]
