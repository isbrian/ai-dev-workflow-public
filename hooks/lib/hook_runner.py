#!/usr/bin/env python3
"""
hook_runner.py — Claude Code hook 統一 Python 框架

用途：所有 hook（PostToolUse、Stop、SessionStart 等）的統一 Python 入口。
     把「讀 stdin → 解析 → 業務邏輯 → 輸出 → 退出碼」標準化。

設計原則（T-086，2026-08-24）：
  - 一個 BaseHook 類別，讓子類別只需實作 handle()
  - 統一 stdin JSON 解析（內部用 stdin_parser）
  - 統一退出碼語意（0=放行、2=攔截、其他=警告）
  - 統一錯誤處理（永不 crash，錯誤一律記錄後 exit 0）
  - 不引入外部依賴（只用標準庫）

用法範例：

```python
# my_hook.py
import sys
sys.path.insert(0, "~/.claude/scripts/lib")
from hook_runner import BaseHook

class MyHook(BaseHook):
    def handle(self, payload: dict) -> tuple[int, str]:
        tool_name = payload.get("tool_name", "")
        if tool_name == "Bash":
            return 0, "Bash tool detected"
        return 0, ""

if __name__ == "__main__":
    sys.exit(MyHook().run())
```

對應 shell 薄殼：

```bash
#!/bin/bash
exec python3 "$(dirname "$0")/my_hook.py" "$@"
```

退出碼語意（與 Claude Code hook 規範對齊）：
  0  = 放行（靜默或警告）
  2  = 攔截（需使用者介入）
  其他 = 同 0（向後相容）
"""
from __future__ import annotations

import sys
from typing import Optional, Tuple

# 重用 stdin_parser 提供的能力
from stdin_parser import read_stdin_json  # type: ignore


# 退出碼常數
EXIT_PASS = 0       # 放行
EXIT_BLOCK = 2      # 攔截（Claude Code 規範：exit 2 = 阻止工具執行）
EXIT_WARN = 1       # 警告（罕用，多數情境用 0 + stderr）

# 日誌前綴
LOG_PREFIX = "[hook-runner]"


class BaseHook:
    """所有 hook 的基底類別。

    子類別覆寫 handle()，可選擇性覆寫 on_error() 與 log()。
    """

    # 子類別可覆寫：hook 名稱（用於 log）
    name: str = "unnamed-hook"

    # 子類別可覆寫：是否在 stderr 輸出偵錯訊息
    debug: bool = False

    def run(self) -> int:
        """主流程：讀 stdin → 解析 → 處理 → 退出。"""
        try:
            payload = read_stdin_json()
        except Exception as e:  # noqa: BLE001
            self.log(f"stdin 解析失敗（已 fallback 空 dict）: {e}", level="error")
            payload = {}

        try:
            exit_code, message = self.handle(payload)
        except Exception as e:  # noqa: BLE001
            self.log(f"handle() 拋例外（已 fallback 放行）: {e}", level="error")
            return EXIT_PASS

        # 輸出訊息到 stderr（exit 0 不影響）
        if message and exit_code == EXIT_PASS:
            print(message, file=sys.stderr)
        elif message and exit_code == EXIT_BLOCK:
            # exit 2 時訊息會被 Claude Code 顯示
            print(message, file=sys.stderr)

        return exit_code

    def handle(self, payload: dict) -> Tuple[int, str]:
        """業務邏輯主體。

        Args:
            payload: 從 stdin 解析出的 JSON dict

        Returns:
            (exit_code, message) tuple
            - exit_code: 0=放行, 2=攔截
            - message: 顯示給使用者的訊息（空字串=靜默）
        """
        raise NotImplementedError("子類別必須實作 handle()")

    def log(self, msg: str, level: str = "info") -> None:
        """輸出偵錯訊息到 stderr。"""
        if level == "error" or self.debug:
            print(f"{LOG_PREFIX} {self.name} [{level}] {msg}", file=sys.stderr)

    # ────────────────────────────────────────
    # 共用 helper：給子類別用
    # ────────────────────────────────────────

    def get_field(self, payload: dict, key: str, default: str = "") -> str:
        """從 payload 取字串欄位。"""
        v = payload.get(key, default)
        return str(v) if v is not None else default

    def get_tool_response_output(self, payload: dict) -> str:
        """取得 PostToolUse 的 tool_response 合併輸出。"""
        out = payload.get("tool_response", "")
        if isinstance(out, dict):
            return (out.get("output", "") or "") + "\n" + (out.get("stderr", "") or "")
        return str(out) if out else ""

    def get_tool_command(self, payload: dict) -> str:
        """取得 PostToolUse Bash 的指令字串。"""
        tool_input = payload.get("tool_input", {})
        if isinstance(tool_input, dict):
            return str(tool_input.get("command", "") or "")
        return ""


if __name__ == "__main__":
    # CLI 模式：python3 hook_runner.py <hook-class>
    # 動態載入並執行（給未來 hot-reload 用，目前保留介面）
    print("hook_runner.py 是框架模組，請用子類別呼叫", file=sys.stderr)
    sys.exit(0)
