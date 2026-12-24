#!/usr/bin/env bash
# T-021 殘餘 A：frontmatter validator 的「未納入契約的 type」處理行為測試
#
# 測什麼：
#   1. 已知但未納入契約的 type（目前：analysis-report）→ 跳過、**不算錯誤**（exit 0），
#      且輸出**明確列出**是哪個 type、幾份、為什麼不驗（不可靜默跳過）
#   2. 契約內的 type 缺必填欄位 → 仍然報錯（exit 1）——防「為了不報錯而放寬驗證」
#   3. 沒有 frontmatter／沒有 type 的文件 → 維持既有行為（跳過、不算錯誤，
#      且**不**出現在未契約清單裡——那是「無法判斷」，不是「已知未納入契約」）
#   4. --quiet 模式仍列出未契約摘要（但只印摘要行，不印檔案清單）
#   5. repo 現況：--dir report/ 的通過數符合獨立文件盤點、0 錯誤，並明列 analysis-report 的實際份數
#
# 設計原則：沙盒檔案寫在 mktemp 的暫存目錄裡，不碰 repo 內任何真實報告。
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PYTHON_BIN="${REPO_ROOT}/.venv/bin/python"
[ -x "${PYTHON_BIN}" ] || PYTHON_BIN=python3
VALIDATOR="${REPO_ROOT}/skills/scripts/validate-frontmatter.py"
SANDBOX="$(mktemp -d)"
pass=0
fail=0
skip=0
ok()  { echo "  ✅ $1"; pass=$((pass+1)); }
bad() { echo "  ❌ $1"; fail=$((fail+1)); }
skip_msg() { echo "  ⏭️ [SKIP] $1"; skip=$((skip+1)); }

cleanup() { rm -rf "${SANDBOX}"; return 0; }
trap cleanup EXIT

echo "== 準備 =="
# 分兩個目錄：uncontracted/ 只有未納入契約的 type（整個目錄應該 exit 0）；
# mixed/ 另有故意壞掉的 task-report（用來確認驗證沒有被放寬）。
mkdir -p "${SANDBOX}/uncontracted" "${SANDBOX}/mixed"

# 未納入契約的 type（2026-11-26 裁決：沒有產出者，不立 schema）
cat > "${SANDBOX}/uncontracted/深度分析.md" <<'EOF'
---
type: analysis-report
scope: 某專案
generated_at: 2026-11-25_1320
mode: 唯讀深度分析
---
EOF

# 契約內的 type，但缺必填欄位（task_id / id 都沒有）
cat > "${SANDBOX}/mixed/壞掉的任務報告.md" <<'EOF'
---
type: task-report
name: 缺 task_id
status: ✅ 完成
generated_at: 2026-11-26_1200
---
EOF

# 沒有 frontmatter
printf '# 只是一份說明文件\n' > "${SANDBOX}/mixed/無 frontmatter.md"

# 有 frontmatter 但沒有 type
cat > "${SANDBOX}/mixed/無 type.md" <<'EOF'
---
generated_at: 2026-11-26_1200
---
EOF

echo
echo "== FV-1：未納入契約的 type 被跳過、不算錯誤、且明確列出 =="
out="$("${PYTHON_BIN}" -B "${VALIDATOR}" --dir "${SANDBOX}/uncontracted" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ]; then
  ok "未納入契約的 type 不算錯誤（exit=0）"
else
  bad "未納入契約的 type 竟造成錯誤（exit=${rc}）"; echo "${out}"
fi
if printf '%s' "${out}" | grep -q "analysis-report"; then
  ok "輸出明確列出 analysis-report"
else
  bad "輸出未列出 analysis-report（靜默跳過）"; echo "${out}"
fi
if printf '%s' "${out}" | grep -q "未納入 frontmatter 契約"; then
  ok "輸出說明是「未納入契約」而非無法判斷"
else
  bad "輸出缺少「未納入 frontmatter 契約」的說明"; echo "${out}"
fi
if printf '%s' "${out}" | grep -q "沒有產出者"; then
  ok "輸出附帶不立契約的理由"
else
  bad "輸出未附帶不立契約的理由"; echo "${out}"
fi

echo
echo "== FV-2：契約內的 type 缺必填欄位仍報錯（防回歸）=="
out="$("${PYTHON_BIN}" -B "${VALIDATOR}" --dir "${SANDBOX}/mixed" 2>&1)"; rc=$?
if [ "${rc}" -eq 1 ]; then
  ok "缺 task_id 的 task-report 被判為錯誤（exit=1）"
else
  bad "缺 task_id 的 task-report 未被判為錯誤（exit=${rc}）——驗證被放寬了"; echo "${out}"
fi
if printf '%s' "${out}" | grep -q "task_id"; then
  ok "錯誤訊息指出缺少 task_id"
else
  bad "錯誤訊息未指出缺少 task_id"; echo "${out}"
fi

echo
echo "== FV-3：無法判斷的文件維持既有行為（不算錯誤、也不列入未契約清單）=="
out="$("${PYTHON_BIN}" -B "${VALIDATOR}" "${SANDBOX}/mixed/無 frontmatter.md" "${SANDBOX}/mixed/無 type.md" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ]; then
  ok "無 frontmatter／無 type 的文件不算錯誤（exit=0）"
else
  bad "無 frontmatter／無 type 的文件竟造成錯誤（exit=${rc}）"; echo "${out}"
fi
if printf '%s' "${out}" | grep -q "analysis-report"; then
  bad "未契約清單誤含不相干的 type"; echo "${out}"
else
  ok "未契約清單不含無法判斷的文件"
fi

echo
echo "== FV-4：--quiet 仍列出未契約摘要 =="
out="$("${PYTHON_BIN}" -B "${VALIDATOR}" --quiet --dir "${SANDBOX}/uncontracted" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && printf '%s' "${out}" | grep -q "analysis-report"; then
  ok "--quiet 仍列出 analysis-report 摘要"
else
  bad "--quiet 模式未列出未契約摘要（exit=${rc}）"; echo "${out}"
fi

echo
echo "== FV-5：repo 現況（--dir report/）=="
if [ ! -d "${REPO_ROOT}/report" ]; then
  skip_msg "report/ 目錄不存在，略過實庫掃描"
elif [ -z "$(find "${REPO_ROOT}/report" -type f -name '*.md' -print -quit 2>/dev/null)" ]; then
  skip_msg "report/ 無任何報告檔（*.md），略過實庫掃描"
else
  out="$("${PYTHON_BIN}" -B "${VALIDATOR}" --dir "${REPO_ROOT}/report" 2>&1)"; rc=$?
  if [ "${rc}" -eq 0 ]; then
    ok "report/ 驗證 exit=0"
  else
    bad "report/ 驗證 exit=${rc}"; echo "${out}"
  fi
  # 獨立依文件宣告及命名契約盤點，不借用 validator 的 detect_schema，
  # 避免新增合法報告後固定數字失效，也避免 validator 漏驗卻仍通過測試。
  expected="$("${PYTHON_BIN}" -B - "${REPO_ROOT}/report" <<'PY'
from pathlib import Path
import sys
import yaml

root = Path(sys.argv[1])
contracted = uncontracted = 0
for path in root.rglob('*.md'):
    lines = path.read_text(encoding='utf-8').splitlines()
    doc_type = None
    if lines and lines[0] == '---' and '---' in lines[1:]:
        end = lines.index('---', 1)
        metadata = yaml.safe_load('\n'.join(lines[1:end]))
        if isinstance(metadata, dict):
            doc_type = metadata.get('type')
    if (doc_type in ('task-report', 'phase-report', 'review')
            or path.name in ('SKILL.md', 'REFERENCE.md', 'QUICKSTART.md', 'CHANGELOG.md')
            or path.name.startswith('PROGRESS_REPORT_')
            or (path.parent.name == 'report' and path.name.startswith('T-'))):
        contracted += 1
    elif doc_type == 'analysis-report':
        uncontracted += 1
print(contracted, uncontracted)
PY
  )"; inventory_rc=$?
  read -r expected_passes expected_skips <<< "${expected}"
  plain="$(printf '%s\n' "${out}" | sed -E $'s/\033\\[[0-9;]*m//g')"
  if [ "${inventory_rc}" -eq 0 ] && [ "${expected_passes:-0}" -gt 0 ] \
     && printf '%s\n' "${plain}" | grep -qE "^[[:space:]]*通過: ${expected_passes}[[:space:]]+錯誤: 0[[:space:]]+錯誤訊息: 0[[:space:]]*$"; then
    ok "report/ 符合獨立盤點：${expected_passes} 通過 / 0 錯誤"
  else
    bad "report/ 的通過數或錯誤數與獨立盤點不符（預期：${expected_passes:-未知}）"; echo "${out}"
  fi
  if [ "${inventory_rc}" -ne 0 ]; then
    bad "report/ 未正確列出 analysis-report 實際份數（盤點失敗 exit=${inventory_rc}）"; echo "${out}"
  elif [ "${expected_skips:-0}" -eq 0 ]; then
    if printf '%s\n' "${plain}" | grep -Fq "analysis-report ×"; then
      bad "report/ 無 analysis-report，但輸出仍出現未契約清單"; echo "${out}"
    else
      ok "report/ 無 analysis-report，未列出未契約清單"
    fi
  elif printf '%s\n' "${plain}" | grep -Fq "analysis-report ×${expected_skips}："; then
    ok "report/ 明確列出 analysis-report ×${expected_skips}"
  else
    bad "report/ 未正確列出 analysis-report 實際份數"; echo "${out}"
  fi
fi

echo
echo "== 結果：通過 ${pass} / 失敗 ${fail} / 略過 ${skip} =="
[ "${fail}" -eq 0 ]
