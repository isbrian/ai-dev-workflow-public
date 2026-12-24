#!/bin/bash
# onboarding-auto-detect.sh
#
# Claude Code SessionStart hook
# 自動偵測 plans/session-handoff-*.md，抽出 continuation_task_id 並指引繼續
#
# 觸發時機：新對話開始（每個 session 一次）
# 行為：
#   - 無 handoff → 靜默退出（不打擾正常 onboarding）
#   - 有 handoff 但 task 不在 todo.md → 警告
#   - 有 handoff 且 task 有效 → 輸出繼續指引
#   - handoff > 7 天 → 加註「內容可能過時」
#   - handoff > 14 天 → 提示可以跳過
#   - 存在 plans/.handoff-skip-<TASK_ID> → 視為用戶主動跳過，靜默退出
#
# 進階：frontmatter 含 `primary: true` 的 handoff 優先於其他同類檔案
#
# 安裝：在 ~/.claude/settings.json 的 hooks.SessionStart 註冊
#   {
#     "hooks": {
#       "SessionStart": [
#         {
#           "matcher": "startup|resume|clear",
#           "hooks": [{"type": "command", "command": "~/.claude/scripts/onboarding-auto-detect.sh"}]
#         }
#       ]
#     }
#   }
#
# 相依：bash、grep、sed、awk、find（皆 macOS 內建）
#
# 版本：1.1.0（2026-08-22，dispatch-task-execution v1.3.3 配套 + T-036 強化）
#   - 1.0.0（2026-08-22，初版）
#   - 1.1.0 新增：primary handoff 優先、>7 天警告、>14 天提示可跳過、用戶 .handoff-skip 機制

set -u

# 設定檔位置
PLANS_DIR="${HOME}/.claude/plans"
FALLBACK_TODO_PATHS=(
    "./todo/todo.md"
    "./openspec/todo.md"
)

# 0. 找 handoff 候選
HANDOFF_FILES=()
if [ -d "${PLANS_DIR}" ]; then
    while IFS= read -r f; do
        [ -n "$f" ] && HANDOFF_FILES+=("$f")
    done < <(ls -t "${PLANS_DIR}"/session-handoff-*.md 2>/dev/null)
fi

# 沒有 handoff → 靜默退出
if [ ${#HANDOFF_FILES[@]} -eq 0 ]; then
    exit 0
fi

# 1. primary handoff 優先（frontmatter 含 `primary: true`）
HANDOFF_FILE=""
for f in "${HANDOFF_FILES[@]}"; do
    PRIMARY_FLAG=$(awk '
        /^---$/ { c++; next }
        c==1 && /^primary:[[:space:]]*(true|yes|1)/ { print "yes"; exit }
    ' "$f" 2>/dev/null)
    if [ "${PRIMARY_FLAG}" = "yes" ]; then
        HANDOFF_FILE="$f"
        break
    fi
done

# 2. 沒 primary → 取最新
if [ -z "${HANDOFF_FILE}" ]; then
    HANDOFF_FILE="${HANDOFF_FILES[0]}"
fi

# 3. 從 frontmatter 抽出 continuation_task_id
TASK_ID=$(awk '
    /^---$/ { in_fm = !in_fm; next }
    in_fm && /^continuation_task_id:/ {
        sub(/^continuation_task_id:[[:space:]]*/, "")
        print
        exit
    }
' "${HANDOFF_FILE}")

# 沒有 task ID → 靜默退出
if [ -z "${TASK_ID}" ]; then
    exit 0
fi

# 4. 用戶跳過機制：plans/.handoff-skip-<TASK_ID> 存在就靜默退出
SKIP_FILE="${PLANS_DIR}/.handoff-skip-${TASK_ID}"
if [ -f "${SKIP_FILE}" ]; then
    exit 0
fi

# 5. 找 todo/todo.md
TODO_FILE=""
for candidate in "${FALLBACK_TODO_PATHS[@]}"; do
    if [ -f "${candidate}" ]; then
        TODO_FILE="${candidate}"
        break
    fi
done

# 6. 驗證 task 是否仍在 todo.md 內
TASK_LINE=""
if [ -n "${TODO_FILE}" ]; then
    TASK_LINE=$(grep -E "^\|[[:space:]]*${TASK_ID}[[:space:]]*\||^${TASK_ID}[[:space:]]" "${TODO_FILE}" 2>/dev/null | head -1)
fi

# 7. 計算 handoff 年齡
HANDOFF_AGE_DAYS=0
if [[ "${HANDOFF_FILE}" =~ session-handoff-([0-9]{4}-[0-9]{2}-[0-9]{2})_([0-9]{4})\.md ]]; then
    HANDOFF_DATE="${BASH_REMATCH[1]}"
    TODAY=$(date "+%Y-%m-%d")
    HANDOFF_AGE_DAYS=$(( ( $(date -j -f "%Y-%m-%d" "${TODAY}" "+%s" 2>/dev/null || date -d "${TODAY}" "+%s") - $(date -j -f "%Y-%m-%d" "${HANDOFF_DATE}" "+%s" 2>/dev/null || date -d "${HANDOFF_DATE}" "+%s") ) / 86400 ))
fi

# 8. 標籤判斷
PRIMARY_BADGE=""
if [ "${HANDOFF_FILE}" != "${HANDOFF_FILES[0]}" ]; then
    PRIMARY_BADGE="（primary 指定）"
fi

if [ "${HANDOFF_AGE_DAYS}" -gt 14 ]; then
    AGE_BADGE="⚠️ 超過 14 天——"
    SKIP_HINT="  ⏭ 跳過此 handoff：touch ${SKIP_FILE}（再 rm 即可恢復）"
elif [ "${HANDOFF_AGE_DAYS}" -gt 7 ]; then
    AGE_BADGE="⚠ 超過 7 天——"
    SKIP_HINT="  ⏭ 跳過此 handoff：touch ${SKIP_FILE}"
else
    AGE_BADGE=""
    SKIP_HINT=""
fi

# 9. 輸出指引
cat <<EOF

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
🔄 [onboarding-auto-detect] 偵測到上次交接${PRIMARY_BADGE}
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  📋 接手文件：${HANDOFF_FILE}
  🎯 待執行任務：${TASK_ID}
  ⏰ 交接時間：${HANDOFF_AGE_DAYS} 天前
${AGE_BADGE:+  $(printf '%s\n' "${AGE_BADGE}")內容可能過時，請先確認工作內容是否還適用}
${SKIP_HINT:+${SKIP_HINT}
}
EOF

if [ -z "${TASK_LINE}" ]; then
    cat <<EOF
  ⚠️  ${TASK_ID} 不在 todo/todo.md 內
      可能原因：任務已被移除、刪除、或 todo.md 路徑不同
      建議：手動確認要走哪條路

EOF
elif echo "${TASK_LINE}" | grep -qE "✅ 完成|❌ 失敗"; then
    cat <<EOF
  ⚠️  ${TASK_ID} 已完成（或失敗），無需繼續
      接手文件仍存在，可作為歷史紀錄
      建議：若要新工作，直接說「接著做新任務」

EOF
else
    cat <<EOF
  ✅ ${TASK_ID} 仍在 todo.md 內，狀態正常
      直接說「繼續 ${TASK_ID}」或描述你想做什麼
      /onboarding 會自動接手復原

EOF
fi

cat <<EOF
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

EOF

exit 0
