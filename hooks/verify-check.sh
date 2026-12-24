#!/bin/bash
# verify-check.sh — 薄殼，呼叫 verify-check.py
# 改用 Python csv 模組解析（T-085，2026-08-24）
# 解決 SESSION_REPORT 踩雷 2：原 IFS='|' 解析受內含 pipe 干擾

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/verify-check.py" "$@"
