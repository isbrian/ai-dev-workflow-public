#!/bin/bash
# claims-gate.sh — 薄殼，呼叫 claims-gate.py
# T-086 重構（2026-08-24）：改用 hook_runner 框架（純 python 實作）

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$SCRIPT_DIR/claims-gate.py" "$@"
