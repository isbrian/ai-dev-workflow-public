#!/usr/bin/env bash
# statusline-test.sh — Claude Code statusLine 腳本的行為規格
#
# ⚠️ **狀態：尚未實測**。本檔會執行第三方程式（上游 aqua5230/usage，AGPL-3.0），
#    執行需要明文授權；維護者 2026-10-25 決定暫不授權，因此這份測試只作為
#    「行為應該是什麼」的規格紀錄保留，**不要當成已通過的測試**。
#    實測需明確授權後執行；預期結果見下方各情境的「期望」欄。
#
# 測的是「本機實際安裝的」~/.claude/usage-statusline.py（不在 repo 內，
# 因為它是第三方 AGPL 程式，repo 只記釘版資訊）。測試用暫存 HOME 執行，
# 不會動到本機的 usage-status.json / usage-status.lock。
#
# 情境（依 usage_statusline.py 的 main() 行為）：
#   1. 空 stdin          → 靜默結束（exit 0，無輸出）
#   2. 非法 JSON        → 印 "usage" 降級字串（exit 0）
#   3. 合法 JSON        → 渲染狀態列（exit 0，非空輸出）＋ 落地 status 檔
#
# 用法：./tests/statusline-test.sh [腳本路徑]
#   預設測 ~/.claude/usage-statusline.py
set -uo pipefail

if [ "${ALLOW_THIRD_PARTY_EXEC:-0}" != "1" ]; then
  echo '⏭️ [SKIP] statusline-test.sh：未設定 ALLOW_THIRD_PARTY_EXEC=1（依 2026-10-25 決策預設不執行第三方 AGPL 程式）'
  exit 0
fi

TARGET="${1:-${HOME}/.claude/usage-statusline.py}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

pass=0
fail=0
check() { # check <名稱> <期望 exit> <實際 exit> [說明]
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
    printf '  ✅ %-34s exit=%s\n' "$1" "$3"
  else
    fail=$((fail + 1))
    printf '  ❌ %-34s 期望=%s 實際=%s  %s\n' "$1" "$2" "$3" "${4:-}"
  fi
}

if [ ! -f "${TARGET}" ]; then
  echo "❌ 找不到 statusline 腳本：${TARGET}"
  echo "   釘版資訊見 third_party/usage-statusline/PINNED_COMMIT.md"
  exit 1
fi

run_statusline() { # run_statusline <名稱> <stdin 內容> <期望 exit>
  local name="$1" input="$2" want="$3" rc
  printf '%s' "${input}" | HOME="${TMP_DIR}" python3 "${TARGET}" \
    >"${TMP_DIR}/${name}.out" 2>"${TMP_DIR}/${name}.err"
  rc=$?
  check "${name}" "${want}" "${rc}" "$(head -c 100 "${TMP_DIR}/${name}.err" | tr '\n' ' ')"
}

echo "== statusLine 腳本：${TARGET} =="

run_statusline empty-stdin "" 0
if [ -s "${TMP_DIR}/empty-stdin.out" ]; then
  fail=$((fail + 1)); echo "  ❌ empty-stdin 應無輸出，實際有：$(head -c 60 "${TMP_DIR}/empty-stdin.out")"
else
  pass=$((pass + 1)); echo "  ✅ empty-stdin 無輸出"
fi

run_statusline invalid-json "not-json{" 0
if grep -q "usage" "${TMP_DIR}/invalid-json.out"; then
  pass=$((pass + 1)); echo "  ✅ invalid-json 降級輸出 usage"
else
  fail=$((fail + 1)); echo "  ❌ invalid-json 應降級輸出 usage，實際：$(head -c 60 "${TMP_DIR}/invalid-json.out")"
fi

VALID_JSON='{"session_id":"probe","cwd":"/tmp","model":{"id":{"display_name":"probe"}},"workspace":{"current_dir":"/tmp"},"context_window":{}}'
run_statusline valid-json "${VALID_JSON}" 0
if [ -s "${TMP_DIR}/valid-json.out" ]; then
  pass=$((pass + 1)); echo "  ✅ valid-json 有渲染輸出"
else
  fail=$((fail + 1)); echo "  ❌ valid-json 應有輸出"
fi
if [ -f "${TMP_DIR}/.claude/usage-status.json" ]; then
  pass=$((pass + 1)); echo "  ✅ valid-json 已落地 status 檔（暫存 HOME 內）"
else
  fail=$((fail + 1)); echo "  ❌ valid-json 未落地 status 檔"
fi

echo
echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
