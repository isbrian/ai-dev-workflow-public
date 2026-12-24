#!/bin/bash
# paths.sh — Claude Code hook 共用路徑常數
# 用法：source "$(dirname "${BASH_SOURCE[0]}")/lib/paths.sh"
#
# 提供：
#   $SCRIPT_DIR     — ~/.claude/scripts
#   $LOG_DIR        — ~/.claude/logs
#   $STATE_DIR      — ~/.claude/state
#   $PLAN_DIR       — ~/.claude/plans
#   $LIB_DIR        — ~/.claude/scripts/lib
#   $PYTHON_BIN     — python3（可被 $PYTHON_BIN_OVERRIDE 覆寫）
#   $HOOK_STDIN     — stdin 內容（讀一次後快取）
#
# 函式：
#   ensure_dir <path>   — mkdir -p <path>
#   ensure_log_dir      — mkdir -p $LOG_DIR
#   ensure_state_dir    — mkdir -p $STATE_DIR
#   read_stdin_cached   — 讀 stdin（重複呼叫回傳快取）
#   parse_stdin_field <field> [default]  — 用 stdin_parser.py 取欄位
#
# 版本：1.0.0（T-083，2026-08-24 初版）

# 防止重複 source
[[ -n "${_HOOK_PATHS_LOADED:-}" ]] && return 0
_HOOK_PATHS_LOADED=1

# ────────────────────────────────────────
# 路徑常數
# ────────────────────────────────────────
_HOOK_HOME="${HOME}/.claude"
SCRIPT_DIR="${_HOOK_HOME}/scripts"
LOG_DIR="${_HOOK_HOME}/logs"
STATE_DIR="${_HOOK_HOME}/state"
PLAN_DIR="${_HOOK_HOME}/plans"
LIB_DIR="${SCRIPT_DIR}/lib"
PYTHON_BIN="${PYTHON_BIN_OVERRIDE:-python3}"

# ────────────────────────────────────────
# 函式
# ────────────────────────────────────────
ensure_dir() {
  local path="$1"
  [[ -z "${path}" ]] && return 1
  mkdir -p "${path}"
}

ensure_log_dir()   { ensure_dir "${LOG_DIR}"; }
ensure_state_dir() { ensure_dir "${STATE_DIR}"; }

# 讀 stdin（重複呼叫回傳快取）
_STDIN_CACHE=""
read_stdin_cached() {
  if [[ -z "${_STDIN_CACHE}" ]]; then
    _STDIN_CACHE="$(cat 2>/dev/null || true)"
  fi
  printf '%s' "${_STDIN_CACHE}"
}

# 用 stdin_parser.py 取欄位
# 用法：field=$(parse_stdin_field "tool_name" "default")
parse_stdin_field() {
  local field="$1"
  local default="${2:-}"
  read_stdin_cached | "${PYTHON_BIN}" -c "
import sys
sys.path.insert(0, '${LIB_DIR}')
from stdin_parser import read_stdin_json
d = read_stdin_json()
v = d.get('${field}', '${default}')
print(v if v is not None else '${default}')
" 2>/dev/null
}

# 自動確保常用目錄存在
ensure_log_dir
ensure_state_dir
