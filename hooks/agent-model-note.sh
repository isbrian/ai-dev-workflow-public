#!/bin/bash
# agent-model-note.sh
#
# Claude Code SubagentStart hook（觀察模式）
# 記錄 subagent 派遣時是否指定 model，產生覆蓋率統計
#
# 觸發時機：SubagentStart event
# 行為：
#   - 有指定 model → log 一行「specified」
#   - 未指定 model → log 一行「unspecified」（不攔截，僅觀察）
#   - 永遠 exit 0（觀察模式不打擾）
#
# 附加功能：
#   --stats → 顯示最近 7 天覆蓋率
#   --clear → 清空 log（保留 header）
#
# 安裝：在 ~/.claude/settings.json 的 hooks.SubagentStart 註冊
#   {
#     "hooks": {
#       "SubagentStart": [
#         {
#           "hooks": [{"type": "command", "command": "~/.claude/scripts/agent-model-note.sh"}]
#         }
#       ]
#     }
#   }
#
# 相依：bash、python3、grep（macOS 內建）
#
# 版本：1.0.0（2026-08-23，T-076 初版）
# 背景：對齊 skills-hooks-guide.html 14 個 hook 之一的 agent-model-note
#       P2 觀察用——不攔截，僅累積資料供日後決策

set -u

LOG_DIR="${HOME}/.claude/logs"
LOG_FILE="${LOG_DIR}/agent-model-note.log"

# ────────────────────────────────────────
# 0. 子命令處理（--stats / --clear）
# ────────────────────────────────────────

if [ "${1:-}" = "--stats" ]; then
    if [ ! -f "${LOG_FILE}" ]; then
        echo "尚無記錄（${LOG_FILE} 不存在）"
        exit 0
    fi
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "📊 [agent-model-note] 最近統計（${LOG_FILE}）"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    TOTAL=$(wc -l < "${LOG_FILE}" | tr -d ' ')
    SPECIFIED=$(grep -c '|specified|' "${LOG_FILE}" 2>/dev/null | head -1 || echo "0")
    SPECIFIED=${SPECIFIED:-0}
    UNSPECIFIED=$(grep -c '|unspecified|' "${LOG_FILE}" 2>/dev/null | head -1 || echo "0")
    UNSPECIFIED=${UNSPECIFIED:-0}
    echo "  總派遣次數：${TOTAL}"
    echo "  有指定 model：${SPECIFIED}"
    echo "  未指定 model：${UNSPECIFIED}"
    if [ "${TOTAL}" -gt 0 ] && [ "${SPECIFIED}" -gt 0 ]; then
        PCT=$(awk -v s="${SPECIFIED}" -v t="${TOTAL}" 'BEGIN { printf "%.1f", (s / t) * 100 }')
        echo "  覆蓋率：${PCT}%"
    else
        echo "  覆蓋率：0%（尚未有 specified 紀錄）"
    fi
    echo ""
    echo "  最近 5 筆："
    tail -5 "${LOG_FILE}" | sed 's/^/    /'
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    exit 0
fi

if [ "${1:-}" = "--clear" ]; then
    mkdir -p "${LOG_DIR}"
    [ -f "${LOG_FILE}" ] && rm "${LOG_FILE}"
    echo "✓ 已清空 ${LOG_FILE}"
    exit 0
fi

# ────────────────────────────────────────
# 1. 讀取 hook 輸入（stdin JSON）
# ────────────────────────────────────────
INPUT="$(cat)"

# 解析 agent_type 和 model
RESULT="$(printf '%s' "${INPUT}" | python3 -c "
import json, sys, datetime
try:
    d = json.load(sys.stdin)
    agent_type = d.get('agent_type', d.get('type', 'unknown'))
    model = d.get('model', '')
    timestamp = datetime.datetime.now().strftime('%Y-%m-%dT%H:%M:%S')
    status = 'specified' if model else 'unspecified'
    print(f'{timestamp}|{agent_type}|{model}|{status}')
except Exception:
    import sys
    sys.exit(1)
" 2>/dev/null)"

# 解析失敗 → 靜默退出
if [ -z "${RESULT}" ]; then
    exit 0
fi

# ────────────────────────────────────────
# 2. 寫入 log（觀察模式）
# ────────────────────────────────────────
mkdir -p "${LOG_DIR}"

# append 一行（原子寫入）
printf '%s\n' "${RESULT}" >> "${LOG_FILE}"

# 觀察模式：不攔截，永遠 exit 0
exit 0