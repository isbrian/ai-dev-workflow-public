#!/bin/bash
# context-monitor.sh
#
# Claude Code PostToolUse hook (Write|Edit, Bash, Read)
# 累計 tool_response 大小，估算 context 剩餘 → 警告 / 攔截（含交接寫檔豁免）
#
# 觸發時機：每次 PostToolUse
# 行為：
#   - 單次 python3 讀 stdin JSON（清洗 session_id、取 tool_name、判定交接豁免路徑、算 tool_response 位元組）
#   - 新 session 首次寫入時順手清理 > 14 天的過期 context-usage-*.txt 與 context-monitor-bypass*
#   - 累加到 session 專屬狀態檔
#   - 累計 >= 50% budget → 警告（exit 0，不擋）
#   - 累計 >= 70% budget → 攔截（exit 2；可用 session 專屬 bypass 或交接寫檔豁免放行）
#   - 累計 >= 90% budget → 強制攔截（exit 2，無法 bypass；但寫入交接檔與派工單豁免 exit 0 以免 Pre-flight 死鎖）
#   - 子命令：--reset（清狀態與 bypass）、--stats（顯示統計）
#
# 相依：bash、python3（macOS 內建）
#
# 版本：1.2.0（2026-11-30，T-064：單次 python3 解析、session 專屬 bypass、交接寫檔豁免、>14 天狀態清理）
# 版本：1.1.0（2026-10-25：新增 log 輪替）
# 版本：1.0.0（2026-08-24，T-081 初版）

set -u

# ────────────────────────────────────────
# 0. 設定常數
# ────────────────────────────────────────
BUDGET_BYTES=31457280          # 30 MB tool response budget
WARN_RATIO=0.50                # 50% → 警告
BLOCK_RATIO=0.70               # 70% → 攔截（context 剩餘 < 30%）
FORCE_BLOCK_RATIO=0.90         # 90% → 強制攔截（無法 bypass）
STATE_DIR="${HOME}/.claude/state"
LOG_FILE="${STATE_DIR}/context-monitor.log"
BYPASS_PREFIX="${STATE_DIR}/context-monitor-bypass"
MAX_LOG_BYTES=5242880          # 5 MB → 輪替（保留一代 .1）
STALE_DAYS=14                  # 超過 14 天的狀態檔與 bypass 自動清理

mkdir -p "${STATE_DIR}"

# ────────────────────────────────────────
# 1. 子命令處理
# ────────────────────────────────────────

# --reset：清空所有 session 狀態與 bypass
if [ "${1:-}" = "--reset" ]; then
    rm -f "${STATE_DIR}"/context-usage-*.txt 2>/dev/null
    rm -f "${BYPASS_PREFIX}" "${BYPASS_PREFIX}"-* 2>/dev/null
    echo "✅ context-monitor: state and bypass cleared (all sessions)"
    exit 0
fi

# --stats：顯示每個 session 統計
if [ "${1:-}" = "--stats" ]; then
    echo "Context monitor stats (budget: $((BUDGET_BYTES / 1048576)) MB):"
    found=0
    for f in "${STATE_DIR}"/context-usage-*.txt; do
        [ -f "$f" ] || continue
        found=1
        session=$(basename "$f" | sed 's/context-usage-//; s/.txt//')
        bytes=$(cat "$f" 2>/dev/null || echo 0)
        if ! [[ "${bytes}" =~ ^[0-9]+$ ]]; then
            bytes=0
        fi
        ratio=$(awk "BEGIN {printf \"%.1f\", ${bytes} * 100 / ${BUDGET_BYTES}}")
        status="🟢"
        awk_result=$(awk "BEGIN {print (${bytes} >= ${BUDGET_BYTES} * ${FORCE_BLOCK_RATIO}) ? 1 : 0}")
        if [ "${awk_result}" = "1" ]; then status="🔴"; fi
        awk_result=$(awk "BEGIN {print (${bytes} >= ${BUDGET_BYTES} * ${BLOCK_RATIO}) ? 1 : 0}")
        if [ "${awk_result}" = "1" ] && [ "${status}" = "🟢" ]; then status="🟠"; fi
        awk_result=$(awk "BEGIN {print (${bytes} >= ${BUDGET_BYTES} * ${WARN_RATIO}) ? 1 : 0}")
        if [ "${awk_result}" = "1" ] && [ "${status}" = "🟢" ]; then status="🟡"; fi
        bypass_tag=""
        if [ -f "${BYPASS_PREFIX}-${session}" ]; then
            bypass_tag=" [bypassed]"
        fi
        printf "  %s session %s: %d bytes (%s%%)%s\n" "${status}" "${session:0:12}" "${bytes}" "${ratio}" "${bypass_tag}"
    done
    if [ "${found}" = "0" ]; then
        echo "  (no session data)"
    fi
    exit 0
fi

# --help：說明
if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
    cat <<EOF
context-monitor.sh v1.2.0

Subcommands:
  (none)        Run as hook (read stdin JSON)
  --reset       Clear all session state and bypass files
  --stats       Show per-session statistics
  --help, -h    Show this help

Bypass block (session-scoped): touch ${BYPASS_PREFIX}-<session_id>
Remove bypass:                 rm -f ${BYPASS_PREFIX}-<session_id>
EOF
    exit 0
fi

# ────────────────────────────────────────
# 2. 單次 python3 解析 stdin JSON
#    輸出單行 4 欄位：<session_id> <tool_name> <tool_response_bytes> <is_handoff_exempt>
# ────────────────────────────────────────
INPUT="$(cat)"

# ponytail: stdlib: 單次 python3 解析 JSON、清洗 session_id 並判定交接路徑豁免 | upgrade if: 改用常駐 daemon 或 jq
PARSED="$(printf '%s' "${INPUT}" | python3 -c '
import json, os, posixpath, re, sys

try:
    d = json.load(sys.stdin)
    if not isinstance(d, dict):
        print("default unknown 0 0")
        sys.exit(0)
except Exception:
    print("default unknown 0 0")
    sys.exit(0)

raw_sid = d.get("session_id", "")
sid = raw_sid if isinstance(raw_sid, str) and re.fullmatch(r"[A-Za-z0-9._-]{1,128}", raw_sid) else "default"

raw_tool = d.get("tool_name", "")
tool = raw_tool if isinstance(raw_tool, str) and re.fullmatch(r"[A-Za-z0-9_.:-]{1,64}", raw_tool) else "unknown"

ti = d.get("tool_input")
if not isinstance(ti, dict):
    ti = {}
raw_fp = ti.get("file_path") if isinstance(ti.get("file_path"), str) else (
    ti.get("filePath") if isinstance(ti.get("filePath"), str) else ""
)

exempt = "0"
if tool in ("Write", "Edit") and raw_fp and "\n" not in raw_fp and "\r" not in raw_fp:
    cleaned = raw_fp.replace("\\", "/")
    if cleaned.startswith("~/"):
        cleaned = os.path.expanduser("~").replace("\\", "/") + cleaned[1:]
    norm = posixpath.normpath(cleaned)
    parts = [p for p in norm.split("/") if p and p != "."]
    if ".." not in parts and len(parts) >= 2:
        parent, base = parts[-2], parts[-1]
        if (parent == "plans" and re.fullmatch(r"session-handoff-[A-Za-z0-9_.-]+\.md", base)) or (
            parent in ("todo", "openspec") and base == "todo.md"
        ):
            exempt = "1"

try:
    s = json.dumps(d.get("tool_response", ""), ensure_ascii=False)
    resp_bytes = len(s.encode("utf-8"))
except Exception:
    resp_bytes = 0

print(f"{sid} {tool} {resp_bytes} {exempt}")
' 2>/dev/null)"

SESSION_ID=""
TOOL_NAME=""
TOOL_RESPONSE_SIZE=""
IS_HANDOFF_EXEMPT="0"
read -r SESSION_ID TOOL_NAME TOOL_RESPONSE_SIZE IS_HANDOFF_EXEMPT <<< "${PARSED}"

# 防呆：解析失敗或無效值
if [ -z "${SESSION_ID}" ] || ! [[ "${SESSION_ID}" =~ ^[A-Za-z0-9._-]+$ ]]; then
    SESSION_ID="default"
fi
if [ -z "${TOOL_RESPONSE_SIZE}" ] || ! [[ "${TOOL_RESPONSE_SIZE}" =~ ^[0-9]+$ ]] || [ "${TOOL_RESPONSE_SIZE}" = "0" ]; then
    exit 0
fi

# ────────────────────────────────────────
# 3. 過期狀態清理（新 session 首次寫入時執行）與累加 session 狀態
# ────────────────────────────────────────
STATE_FILE="${STATE_DIR}/context-usage-${SESSION_ID}.txt"
SESSION_BYPASS_FILE="${BYPASS_PREFIX}-${SESSION_ID}"

if [ ! -f "${STATE_FILE}" ]; then
    find "${STATE_DIR}" -maxdepth 1 -type f \
        \( -name 'context-usage-*.txt' -o -name 'context-monitor-bypass*' \) \
        -mtime +"${STALE_DAYS}" -delete 2>/dev/null || true
fi

CURRENT=0
if [ -f "${STATE_FILE}" ]; then
    CURRENT=$(cat "${STATE_FILE}" 2>/dev/null || echo 0)
    if ! [[ "${CURRENT}" =~ ^[0-9]+$ ]]; then
        CURRENT=0
    fi
fi

NEW_TOTAL=$((CURRENT + TOOL_RESPONSE_SIZE))

echo "${NEW_TOTAL}" > "${STATE_FILE}"

# ────────────────────────────────────────
# 4. 計算比率與決定
# ────────────────────────────────────────
RATIO_PCT=$(awk "BEGIN {printf \"%.1f\", ${NEW_TOTAL} * 100 / ${BUDGET_BYTES}}")
WARN_BYTES=$(awk "BEGIN {printf \"%.0f\", ${BUDGET_BYTES} * ${WARN_RATIO}}")
BLOCK_BYTES=$(awk "BEGIN {printf \"%.0f\", ${BUDGET_BYTES} * ${BLOCK_RATIO}}")
FORCE_BLOCK_BYTES=$(awk "BEGIN {printf \"%.0f\", ${BUDGET_BYTES} * ${FORCE_BLOCK_RATIO}}")

# Log（永遠寫）；超過 MAX_LOG_BYTES 就輪替到 .1（只留一代）
rotate_log_if_needed() {
    local size
    [ -f "${LOG_FILE}" ] || return 0
    size="$(wc -c < "${LOG_FILE}" 2>/dev/null | tr -d ' ')"
    [ -n "${size}" ] || return 0
    if [ "${size}" -gt "${MAX_LOG_BYTES}" ]; then
        mv -f "${LOG_FILE}" "${LOG_FILE}.1" 2>/dev/null || true
    fi
}
rotate_log_if_needed
echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) ${SESSION_ID:0:12} tool=${TOOL_NAME} size=${TOOL_RESPONSE_SIZE} cum=${NEW_TOTAL} ratio=${RATIO_PCT}% exempt=${IS_HANDOFF_EXEMPT}" >> "${LOG_FILE}"

# 4a. 強制攔截（>= 90%）→ 無法 bypass；但允許寫入交接檔與派工單完成收尾
if [ "${NEW_TOTAL}" -ge "${FORCE_BLOCK_BYTES}" ]; then
    if [ "${IS_HANDOFF_EXEMPT}" = "1" ]; then
        cat >&2 <<EOF
⚠️  [context-monitor] 交接豁免放行（累計 ${RATIO_PCT}%）：允許寫入交接檔／派工單以完成暫停收尾，寫完後請立即停止對話。
EOF
        exit 0
    fi
    cat >&2 <<EOF
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
🚨 [context-monitor] 強制攔截：估算 context 剩餘 < 10%
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Session: ${SESSION_ID:0:16}
  Tool: ${TOOL_NAME}
  累積 tool_response: ${NEW_TOTAL} bytes (${RATIO_PCT}%)

  ⛔ 強制攔截（無法 bypass）：
     累計已達 budget 90% 以上，估算剩餘 < 10%。
     必須立即寫入交接文件並標記派工單暫停（plans/session-handoff-*.md 與 todo/todo.md 享有寫入豁免）。

  ✅ 處置：
     1. 直接寫入 plans/session-handoff-*.md 並更新 todo/todo.md 標記暫停
     2. 停止當前對話，開啟新 session 繼續

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
EOF
    exit 2
fi

# 4b. 攔截（>= 70%）→ 可用 session 專屬 bypass，或交接寫檔豁免
if [ "${NEW_TOTAL}" -ge "${BLOCK_BYTES}" ]; then
    if [ "${IS_HANDOFF_EXEMPT}" = "1" ]; then
        cat >&2 <<EOF
⚠️  [context-monitor] 交接豁免放行（累計 ${RATIO_PCT}%）：允許寫入交接檔／派工單以完成暫停收尾。
EOF
        exit 0
    fi
    if [ -f "${SESSION_BYPASS_FILE}" ]; then
        cat >&2 <<EOF
⚠️  [context-monitor] 已 bypass 本 session（累計 ${RATIO_PCT}%，接近上限）
EOF
        exit 0
    fi
    cat >&2 <<EOF
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
🟠 [context-monitor] 攔截：估算 context 剩餘 < 30%
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  Session: ${SESSION_ID:0:16}
  Tool: ${TOOL_NAME}
  本次 tool_response: ${TOOL_RESPONSE_SIZE} bytes
  累積 tool_response: ${NEW_TOTAL} bytes (${RATIO_PCT}%)

  ⛔ 為什麼攔截：
     累計 tool_response 已 >= 70% budget。
     估算剩餘 < 30%，符合 dispatch v1.3.3 觸 E 規則。

  ✅ 處置選項：
     1. 直接寫入 plans/session-handoff-*.md 交接檔（frontmatter 依 dispatch-task-execution SKILL.md 規範）並更新 todo/todo.md 標記暫停，開啟新 session 繼續（該兩類路徑享有寫入豁免）
     2. 明確繼續本 session（使用者同意）
        touch ${SESSION_BYPASS_FILE}
        然後重試剛才的指令
     3. 完全重置
        ~/.claude/scripts/context-monitor.sh --reset

  💡 觀察：
     ~/.claude/scripts/context-monitor.sh --stats

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
EOF
    exit 2
fi

# 4c. 警告（>= 50%）→ 不擋，僅 stderr
if [ "${NEW_TOTAL}" -ge "${WARN_BYTES}" ]; then
    cat >&2 <<EOF
⚠️  [context-monitor] 警告：估算 context 剩餘 < 50%（${RATIO_PCT}%）
EOF
    exit 0
fi

# 4d. 充足 → 靜默放行
exit 0
