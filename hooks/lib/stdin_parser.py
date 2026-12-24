#!/usr/bin/env python3
"""
stdin_parser.py — Claude Code hook 共用 stdin JSON 解析器

用途：所有 hook（PostToolUse、Stop、SessionStart 等）從 stdin 讀 JSON，
     抽出指定欄位後回傳字串。可在 bash heredoc 或 python3 -c 中呼叫。

設計原則（T-083，2026-08-24）：
  - 一個函式一個用途（讀 / 取欄位）
  - 錯誤一律回預設值，不 raise（hook 不能因解析失敗 crash）
  - 不引入外部依賴（只用標準庫）

v1.1.0（2026-10-25，修復 measurement-guard 靜默失效）
  get_tool_response_output() 舊版只認 "output" / "stderr" 兩個鍵，但
  Claude Code 的 Bash 結果實際只送 "stdout"（2026-10-25 實測本機
  transcript 確認：tool_response 鍵為 stdout / stderr / interrupted /
  isImage / noOutputExpected）。取不到輸出 → 呼叫端
  （measurement-guard.sh）「沒輸出就提前放行」→ 量測陷阱偵測形同關閉。
  改為依序取 output / stdout / stderr / content。
"""
import json
import sys
from typing import Any

# tool_response 內可能承載輸出的欄位，依序取用（2026-10-25 實測 transcript）
OUTPUT_KEYS = ("output", "stdout", "stderr", "content")


def read_stdin_json() -> dict:
    """從 stdin 讀 JSON。失敗回空 dict，不 raise。"""
    try:
        raw = sys.stdin.read()
        if not raw:
            return {}
        return json.loads(raw)
    except (json.JSONDecodeError, ValueError):
        return {}


def read_stdin_str(field: str, default: str = "") -> str:
    """從 stdin 讀 JSON，取指定欄位（字串）。失敗回 default。"""
    d = read_stdin_json()
    value = d.get(field, default)
    return str(value) if value is not None else default


def get_tool_response_output() -> str:
    """取得 PostToolUse 的 tool_response 內容（合併所有輸出欄位）。

    Claude Code 實際送出的 tool_response 形狀（2026-10-25 實測本機 transcript）：
      - Bash: {"stdout": "...", "stderr": "...", "interrupted": bool, "isImage": bool}
      - Write/Edit: {"type": "create", "filePath": "...", "content": "..."}

    實作：依序取 output / stdout / stderr / content；content 為 block 陣列時
    取各 block 的 text。純字串或 dict 以外的值退回 str()。
    """
    d = read_stdin_json()
    out = d.get("tool_response", "")
    if isinstance(out, dict):
        parts = []
        for key in OUTPUT_KEYS:
            value = out.get(key)
            if isinstance(value, str):
                if value:
                    parts.append(value)
            elif isinstance(value, list):
                texts = [
                    block.get("text", "")
                    for block in value
                    if isinstance(block, dict) and isinstance(block.get("text"), str)
                ]
                if texts:
                    parts.append("\n".join(texts))
        return "\n".join(parts)
    return str(out) if out else ""


if __name__ == "__main__":
    # CLI 模式：python3 stdin_parser.py <field>
    # 把 stdin 視為 JSON，取指定欄位印出
    if len(sys.argv) > 1:
        field = sys.argv[1]
        default = sys.argv[2] if len(sys.argv) > 2 else ""
        print(read_stdin_str(field, default))
    else:
        # 沒給欄位 → 印整包 JSON（debug 用）
        print(json.dumps(read_stdin_json(), ensure_ascii=False, indent=2))
