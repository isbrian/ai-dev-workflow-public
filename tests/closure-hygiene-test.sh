#!/usr/bin/env bash
# T-052 行為測試：結案衛生機械檢查（verify-check.py 與 validate-frontmatter.py）
#
# 測什麼：
#   1. ✅ 完成列含「原說明：」→ 警告結案列殘留開單內容
#   2. ✅ 完成列沒有報告 → 警告已完成但沒有執行報告
#   3. ✅ 完成列有報告、說明乾淨 → 沒有警告
#   4. 待執行列含「待做：」→ 沒有警告（未結案可以保留）
#   5. frontmatter 明確宣告 exempt_ids 內的 ID → 沒有結案衛生警告
#   6. 沒有 report/ 目錄 → 跳過執行報告檢查
#   7. frontmatter generated_at 是明天 → validate-frontmatter exit 0 且有「時間在未來」警告
#   8. frontmatter generated_at 是過去 → validate-frontmatter exit 0 且沒有「時間在未來」警告
#   9. 無 frontmatter 的 9 欄派工單含 T-050（✅ 完成 + none/skipped）→ 不再預設豁免，警告 SUSPICIOUS
#  10. 同一份 9 欄派工單加上 frontmatter exempt_ids: [T-050] → 仍然被豁免，無警告
#  11. frontmatter YAML list 格式 exempt_ids 且豁免 ID 為最後一項（含雙引號）→ 正確豁免，無警告
#  12. 報告 frontmatter 時間（started_at / completed_at / generated_at）晚於現在 → verify-check.py exit 0 且輸出報告時間警告
#  13. 報告檔名時間戳記（_YYYY-MM-DD_HHmm_）晚於現在 → verify-check.py exit 0 且輸出檔名時間警告
#  14. 報告 frontmatter 與檔名皆為過去時間 → verify-check.py exit 0 且無報告時間警告
#  15. 報告無 frontmatter、欄位格式錯誤、檔名無時間戳記 → verify-check.py exit 0、不崩潰且不誤報
set -u

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY=""
if [ -n "${PYTHON_BIN:-}" ] && [ -x "${PYTHON_BIN}" ]; then
  PY="${PYTHON_BIN}"
elif [ -x "${REPO_ROOT}/.venv/bin/python" ]; then
  PY="${REPO_ROOT}/.venv/bin/python"
else
  git_common_dir="$(git -C "${REPO_ROOT}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  if [ -n "${git_common_dir}" ]; then
    main_worktree_root="$(dirname "${git_common_dir}")"
    if [ -x "${main_worktree_root}/.venv/bin/python" ]; then
      PY="${main_worktree_root}/.venv/bin/python"
    fi
  fi
fi
if [ -z "${PY}" ]; then
  PY="python3"
fi

VERIFY_SCRIPT="${REPO_ROOT}/hooks/verify-check.py"
VALIDATE_SCRIPT="${REPO_ROOT}/skills/scripts/validate-frontmatter.py"

if [ -n "${TMPDIR:-}" ]; then
  TMP="$(mktemp -d "${TMPDIR%/}/closure-hygiene.XXXXXX")" || exit 1
else
  TMP="$(mktemp -d)" || exit 1
fi
cleanup() {
  chmod -R u+rwX "${TMP}" 2>/dev/null || true
  rm -rf -- "${TMP}"
}
trap cleanup EXIT
TMP="$(cd "${TMP}" && pwd -P)"

pass=0
fail=0
ok()  { echo "  ✅ $1"; pass=$((pass+1)); }
bad() { echo "  ❌ $1"; fail=$((fail+1)); }

# ----------------------------------------------------------------------------
# 案例 1–4：標準 7 欄派工單與 report/ 目錄下的結案衛生檢查
# ----------------------------------------------------------------------------
mkdir -p "${TMP}/r/todo" "${TMP}/r/report"
: > "${TMP}/r/report/T-901_x.md"
: > "${TMP}/r/report/T-903_x.md"

cat > "${TMP}/r/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-901 | ✅ 完成 | 實作 | 需求一 | 原說明：舊內容 | 0 | - |
| T-902 | ✅ 完成 | 實作 | 需求二 | 已完成實作並通過檢查 | 0 | - |
| T-903 | ✅ 完成 | 實作 | 需求三 | 已完成實作並通過檢查 | 0 | - |
| T-904 | 待執行 | 實作 | 需求四 | 待做：x | 0 | - |
EOF

out_r="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r/todo/todo.md" 2>&1)"
rc_r=$?

echo "== 案例 1：✅ 完成列含「原說明：」=="
if printf '%s
' "${out_r}" | grep -qF "T-901 結案列殘留開單內容"; then
  ok "輸出含「T-901 結案列殘留開單內容」"
else
  bad "缺少 T-901 殘留開單內容警告（exit=${rc_r}）：${out_r}"
fi

echo
echo "== 案例 2：✅ 完成列沒有報告 =="
if printf '%s
' "${out_r}" | grep -qF "T-902 已完成但沒有執行報告"; then
  ok "輸出含「T-902 已完成但沒有執行報告」"
else
  bad "缺少 T-902 沒有執行報告警告（exit=${rc_r}）：${out_r}"
fi

echo
echo "== 案例 3：✅ 完成列有報告、說明乾淨 =="
if ! printf '%s
' "${out_r}" | grep -qF "T-903"; then
  ok "輸出不含 T-903"
else
  bad "T-903 不應出現警告：${out_r}"
fi

echo
echo "== 案例 4：待執行列含「待做：」與 exit code =="
if ! printf '%s
' "${out_r}" | grep -qF "T-904"; then
  ok "輸出不含 T-904"
else
  bad "T-904 未結案不應警告：${out_r}"
fi
if [ "${rc_r}" -eq 0 ]; then
  ok "verify-check.py 僅輸出警告且 exit code 為 0"
else
  bad "verify-check.py exit code 預期 0，實際 ${rc_r}"
fi

# ----------------------------------------------------------------------------
# 案例 5：frontmatter 明確宣告 exempt_ids 內的 ID 不警告
# ----------------------------------------------------------------------------
echo
echo "== 案例 5：exempt_ids 內的 ID 不警告 =="
mkdir -p "${TMP}/r2/todo" "${TMP}/r2/report"
: > "${TMP}/r2/report/T-901_x.md"
: > "${TMP}/r2/report/T-903_x.md"

cat > "${TMP}/r2/todo/todo.md" <<'EOF'
---
exempt_ids: [T-901, T-902]
---

# 派工單

| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-901 | ✅ 完成 | 實作 | 需求一 | 原說明：舊內容 | 0 | - |
| T-902 | ✅ 完成 | 實作 | 需求二 | 已完成實作並通過檢查 | 0 | - |
| T-903 | ✅ 完成 | 實作 | 需求三 | 已完成實作並通過檢查 | 0 | - |
| T-904 | 待執行 | 實作 | 需求四 | 待做：x | 0 | - |
EOF

out_r2="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r2/todo/todo.md" 2>&1)"
rc_r2=$?
if [ "${rc_r2}" -eq 0 ] \
   && ! printf '%s
' "${out_r2}" | grep -qF "T-901" \
   && ! printf '%s
' "${out_r2}" | grep -qF "T-902"; then
  ok "exempt_ids 內的 T-901 與 T-902 皆無結案衛生警告（exit 0）"
else
  bad "exempt_ids 豁免失敗（exit=${rc_r2}）：${out_r2}"
fi

# ----------------------------------------------------------------------------
# 案例 6：沒有 report/ 目錄時不做執行報告檢查
# ----------------------------------------------------------------------------
echo
echo "== 案例 6：沒有 report/ 目錄不做報告檢查 =="
mkdir -p "${TMP}/r3/todo"
cat > "${TMP}/r3/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-902 | ✅ 完成 | 實作 | 需求二 | 已完成實作並通過檢查 | 0 | - |
EOF

out_r3="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r3/todo/todo.md" 2>&1)"
rc_r3=$?
if [ "${rc_r3}" -eq 0 ] \
   && ! printf '%s
' "${out_r3}" | grep -qF "T-902 已完成但沒有執行報告"; then
  ok "無 report/ 目錄時不產生缺少執行報告警告（exit 0）"
else
  bad "無 report/ 目錄時不應檢查報告（exit=${rc_r3}）：${out_r3}"
fi

# ----------------------------------------------------------------------------
# 案例 7 & 8：validate-frontmatter.py 未來時間警告與 exit code 驗證
# ----------------------------------------------------------------------------
if ! "${PY}" -B -c 'import yaml, jsonschema' >/dev/null 2>&1; then
  echo
  echo "== 案例 7：frontmatter generated_at 為明天 =="
  echo "  [SKIP] 缺少 Python 依賴"
  echo
  echo "== 案例 8：frontmatter generated_at 為過去 =="
  echo "  [SKIP] 缺少 Python 依賴"
else
  mkdir -p "${TMP}/fm"
  TOMORROW_TS="$(date -v+1d '+%Y-%m-%d_%H%M')"

  cat > "${TMP}/fm/future.md" <<EOF
---
type: task-report
task_id: T-905
name: x
status: ✅ 完成
generated_at: ${TOMORROW_TS}
---

# 測試報告
EOF

  cat > "${TMP}/fm/past.md" <<'EOF'
---
type: task-report
task_id: T-905
name: x
status: ✅ 完成
generated_at: 2020-01-01_0000
---

# 測試報告
EOF

  out_future="$("${PY}" -B "${VALIDATE_SCRIPT}" "${TMP}/fm/future.md" 2>&1)"
  rc_future=$?

  out_past="$("${PY}" -B "${VALIDATE_SCRIPT}" "${TMP}/fm/past.md" 2>&1)"
  rc_past=$?

  echo
  echo "== 案例 7：frontmatter generated_at 為明天 =="
  if [ "${rc_future}" -eq 0 ]; then
    ok "validate-frontmatter.py 正常執行（exit 0）"
    if printf '%s\n' "${out_future}" | grep -qF "時間在未來"; then
      ok "未來時間輸出含「時間在未來」警告"
    else
      bad "未來時間未輸出警告（exit=${rc_future}）：${out_future}"
    fi
  else
    bad "validate-frontmatter.py 執行失敗（exit=${rc_future}，預期 0）：${out_future}"
  fi

  echo
  echo "== 案例 8：frontmatter generated_at 為過去 =="
  if [ "${rc_past}" -eq 0 ]; then
    ok "validate-frontmatter.py 正常執行（exit 0）"
    if ! printf '%s\n' "${out_past}" | grep -qF "時間在未來"; then
      ok "過去時間輸出不含「時間在未來」警告"
    else
      bad "過去時間不應輸出警告：${out_past}"
    fi
  else
    bad "validate-frontmatter.py 執行失敗（exit=${rc_past}，預期 0）：${out_past}"
  fi
fi

# ----------------------------------------------------------------------------
# 案例 9 & 10：T-053 預設豁免清單清空（9 欄派工單 T-050 SUSPICIOUS 檢查與對照）
# ----------------------------------------------------------------------------
echo
echo "== 案例 9：無 frontmatter 的 9 欄派工單，T-050 不再預設豁免 =="
mkdir -p "${TMP}/r4/todo"
cat > "${TMP}/r4/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 需求 | 說明 | 類型 | 重試次數 | 暫停原因 | verify_method | verify_status |
|----|------|------|------|------|----------|----------|---------------|---------------|
| T-050 | ✅ 完成 | 需求 | 已完成實作並通過檢查 | 實作 | 0 | - | none | skipped |
EOF

out_r4="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r4/todo/todo.md" 2>&1)"
rc_r4=$?
if [ "${rc_r4}" -eq 0 ] \
   && printf '%s\n' "${out_r4}" | grep -qF "T-050 (狀態完成但標 none/skipped"; then
  ok "無 frontmatter 時 T-050 不被豁免，產生 SUSPICIOUS 警告（exit 0）"
else
  bad "無 frontmatter 時 T-050 應產生 SUSPICIOUS 警告（exit=${rc_r4}）：${out_r4}"
fi

echo
echo "== 案例 10：加上 frontmatter exempt_ids: [T-050] 時仍然被豁免 =="
mkdir -p "${TMP}/r5/todo"
cat > "${TMP}/r5/todo/todo.md" <<'EOF'
---
exempt_ids: [T-050]
---

# 派工單

| ID | 狀態 | 需求 | 說明 | 類型 | 重試次數 | 暫停原因 | verify_method | verify_status |
|----|------|------|------|------|----------|----------|---------------|---------------|
| T-050 | ✅ 完成 | 需求 | 已完成實作並通過檢查 | 實作 | 0 | - | none | skipped |
EOF

out_r5="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r5/todo/todo.md" 2>&1)"
rc_r5=$?
if [ "${rc_r5}" -eq 0 ] \
   && ! printf '%s\n' "${out_r5}" | grep -qF "T-050"; then
  ok "宣告 exempt_ids: [T-050] 時 T-050 仍然被豁免，無警告（exit 0）"
else
  bad "宣告 exempt_ids: [T-050] 時不應產生警告（exit=${rc_r5}）：${out_r5}"
fi

echo
echo "== 案例 11：YAML list 格式 exempt_ids 最後一項（含雙引號）仍正確豁免 =="
mkdir -p "${TMP}/r6/todo"
cat > "${TMP}/r6/todo/todo.md" <<'EOF'
---
exempt_ids:
  - T-050
  - "T-777"
---

# 派工單

| ID | 狀態 | 需求 | 說明 | 類型 | 重試次數 | 暫停原因 | verify_method | verify_status |
|----|------|------|------|------|----------|----------|---------------|---------------|
| T-050 | ✅ 完成 | 需求一 | 已完成實作並通過檢查 | 實作 | 0 | - | none | skipped |
| T-777 | ✅ 完成 | 需求二 | 已完成實作並通過檢查 | 實作 | 0 | - | none | skipped |
EOF

out_r6="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r6/todo/todo.md" 2>&1)"
rc_r6=$?
if [ "${rc_r6}" -eq 0 ] \
   && ! printf '%s\n' "${out_r6}" | grep -qF "T-050" \
   && ! printf '%s\n' "${out_r6}" | grep -qF "T-777"; then
  ok "YAML list 最後一項 \"T-777\" 與 T-050 皆被豁免，無警告（exit 0）"
else
  bad "YAML list 最後一項豁免失敗（exit=${rc_r6}）：${out_r6}"
fi

# ----------------------------------------------------------------------------
# 案例 12–15：T-057 verify-check.py 報告未來時間檢查
# ----------------------------------------------------------------------------
FUTURE_TS="$("${PY}" -B -c "from datetime import datetime, timedelta; print((datetime.now() + timedelta(days=1)).strftime('%Y-%m-%d_%H%M'))")"

echo
echo "== 案例 12：報告 frontmatter 未來時間警告（started_at / completed_at / generated_at）=="
mkdir -p "${TMP}/r7/todo" "${TMP}/r7/report"
cat > "${TMP}/r7/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-910 | ✅ 完成 | 實作 | 需求一 | 已完成並通過驗證 | 0 | - |
EOF
cat > "${TMP}/r7/report/T-910_future_fm_2020-01-01_0000_執行報告.md" <<EOF
---
type: task-report
task_id: T-910
started_at: ${FUTURE_TS}
completed_at: "${FUTURE_TS}"
generated_at: ${FUTURE_TS}
---
# 報告
EOF

out_r7="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r7/todo/todo.md" 2>&1)"
rc_r7=$?
if [ "${rc_r7}" -eq 0 ] \
   && printf '%s\n' "${out_r7}" | grep -qF "⚠️  報告時間警告" \
   && printf '%s\n' "${out_r7}" | grep -qF "started_at=${FUTURE_TS}" \
   && printf '%s\n' "${out_r7}" | grep -qF "completed_at=${FUTURE_TS}" \
   && printf '%s\n' "${out_r7}" | grep -qF "generated_at=${FUTURE_TS}" \
   && ! printf '%s\n' "${out_r7}" | grep -qF "✅ 全部工單驗收欄位正常，無待辦"; then
  ok "frontmatter 三個未來時間欄位皆輸出報告時間警告且 exit 0"
else
  bad "frontmatter 未來時間檢查異常（exit=${rc_r7}）：${out_r7}"
fi

echo
echo "== 案例 13：報告檔名未來時間戳記警告 =="
mkdir -p "${TMP}/r8/todo" "${TMP}/r8/report"
cat > "${TMP}/r8/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-911 | ✅ 完成 | 實作 | 需求二 | 已完成並通過驗證 | 0 | - |
EOF
cat > "${TMP}/r8/report/T-911_future_name_${FUTURE_TS}_執行報告.md" <<'EOF'
---
type: task-report
task_id: T-911
generated_at: 2020-01-01_0000
---
# 報告
EOF

out_r8="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r8/todo/todo.md" 2>&1)"
rc_r8=$?
if [ "${rc_r8}" -eq 0 ] \
   && printf '%s\n' "${out_r8}" | grep -qF "⚠️  報告時間警告" \
   && printf '%s\n' "${out_r8}" | grep -qF "檔名時間=${FUTURE_TS}"; then
  ok "檔名未來時間輸出報告時間警告且 exit 0"
else
  bad "檔名未來時間檢查異常（exit=${rc_r8}）：${out_r8}"
fi

echo
echo "== 案例 14：報告過去時間不警告 =="
mkdir -p "${TMP}/r9/todo" "${TMP}/r9/report"
cat > "${TMP}/r9/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-912 | ✅ 完成 | 實作 | 需求三 | 已完成並通過驗證 | 0 | - |
EOF
cat > "${TMP}/r9/report/T-912_past_2020-01-01_0000_執行報告.md" <<'EOF'
---
type: task-report
task_id: T-912
started_at: 2020-01-01_0000
completed_at: 2020-01-01_0010
generated_at: 2020-01-01_0015
---
# 報告
EOF

out_r9="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r9/todo/todo.md" 2>&1)"
rc_r9=$?
if [ "${rc_r9}" -eq 0 ] \
   && ! printf '%s\n' "${out_r9}" | grep -qF "報告時間警告" \
   && printf '%s\n' "${out_r9}" | grep -qF "✅ 全部工單驗收欄位正常，無待辦"; then
  ok "過去時間不產生警告且輸出全部正常（exit 0）"
else
  bad "過去時間不應警告（exit=${rc_r9}）：${out_r9}"
fi

echo
echo "== 案例 15：無 frontmatter、欄位格式錯誤、檔名無時間戳記不崩潰 =="
mkdir -p "${TMP}/r10/todo" "${TMP}/r10/report"
cat > "${TMP}/r10/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-913 | ✅ 完成 | 實作 | 需求四 | 已完成並通過驗證 | 0 | - |
EOF
cat > "${TMP}/r10/report/T-913_no_frontmatter.md" <<'EOF'
# 沒有 frontmatter 的報告
EOF
cat > "${TMP}/r10/report/T-913_bad_format_2026-02-30_2599_報告.md" <<'EOF'
---
started_at: not-a-date
completed_at: 2026-02-30_2599
generated_at: ""
---
# 格式錯誤的報告
EOF

out_r10="$("${PY}" -B "${VERIFY_SCRIPT}" "${TMP}/r10/todo/todo.md" 2>&1)"
rc_r10=$?
if [ "${rc_r10}" -eq 0 ] \
   && ! printf '%s\n' "${out_r10}" | grep -qF "報告時間警告" \
   && printf '%s\n' "${out_r10}" | grep -qF "✅ 全部工單驗收欄位正常，無待辦"; then
  ok "無 frontmatter／格式錯誤／無時間戳記檔名皆安全略過不崩潰（exit 0）"
else
  bad "格式錯誤邊界案例處理異常（exit=${rc_r10}）：${out_r10}"
fi

echo
echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
