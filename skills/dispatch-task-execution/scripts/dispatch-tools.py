#!/usr/bin/env python3
"""dispatch-tools.py - Thin CLI shim for dispatch_tools package (v1.3.1).

現行 CLI 介面：**7 個 subcommand**（resolve / parse / info / scope / test / ui / services），
對應 dispatch_tools/cli.py 的 7 處 add_parser 呼叫；下方各段提到的「5 個 subcommand」
是 v1.2.0 當時的歷史數字，該版本之後 `ui`（v1.8.0）與 `services`（v1.3.0）加入。

v1.3.0（2026-10-22）：落地 dispatch P3.1＋P3.4——workspace.yaml 解析與多 repo 工單介面。
  - 新增 `services` 子指令（列出 workspace 的 repo）
  - `ui` 新增 --workspace / --workspace-file（一次開啟所有 repo 的派工單）
  - `info` / `scope` 打通 workspace 資訊
  - 單檔模式行為不變

v1.2.0 內部 bump（2026-08-24）：配合 dispatch skill v1.4.0 升版。
  - CLI 介面（v1.2.0 當時 5 個 subcommand）不變
  - 退出碼契約（0/1/2）不變
  - 19 個 self-test 全通過
  - 行為 100% 與 v1.1.1 一致（純版本號對齊）

F. 模組化：原 1059 行單檔拆為 4 個業務模組（resolver/parser/scope/info）
+ tests + cli 共 7 個檔案；本檔僅負責 sys.path 設定 + 委派至 dispatch_tools.cli.main。

行為 100% 與原單檔版一致：
  - CLI 介面（模組化當時 5 個 subcommand）不變
  - 退出碼契約（0/1/2）不變
  - 19 個 self-test 全通過
  - 版本號仍為 1.1.1（內部重構，無行為變更；遵循 SemVer）

Usage:
  dispatch-tools.py resolve [--cwd DIR] [--json]
  dispatch-tools.py parse FILE [--json]
  dispatch-tools.py info [--cwd DIR]
  dispatch-tools.py scope [--cwd DIR] [--shell] [--verbose]
  dispatch-tools.py test
  dispatch-tools.py ui [--cwd DIR] [--file PATH] [--port N] [--no-browser]
                      [--workspace] [--workspace-file PATH]   # v1.3.0
  dispatch-tools.py services [--workspace-file PATH] [--json]  # v1.3.0
  dispatch-tools.py --version
"""

import sys
from pathlib import Path

# Add the directory containing this script to sys.path so we can import
# the dispatch_tools package that lives alongside this shim.
_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))

# Import after sys.path is set up
from dispatch_tools.cli import main  # noqa: E402


if __name__ == "__main__":
    sys.exit(main())
