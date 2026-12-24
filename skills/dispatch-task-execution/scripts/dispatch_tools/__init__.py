"""dispatch_tools - Helper utilities for dispatch-task-execution skill.

Public API:
  - find_git_root, resolve_dispatch_file (resolver)
  - parse_frontmatter (parser)
  - compute_scope, merge_scope, compute_report_dir (scope)
  - gather_info (info)
  - load_workspace, resolve_workspace_path, expand_repos (workspace)

Version: 1.3.1 (stable)
Codename: workspace-multi-repo-ui
Release date: 2026-10-22

v1.3.1：repo 的 path 不存在時（workspace.yaml 從別台主機複製來）跟「無派工單」分開標示。
  - `repo_summary` / `workspace_snapshot` 每筆多 `path_exists`
  - `services` 標示「（不存在）」並在最後提示；介面頁籤標示「（路徑不存在）」

v1.3.0：新增 workspace.yaml 解析與多 repo 工單介面（落地 dispatch P3.1＋P3.4）。
  - `ui --workspace` / `ui --workspace-file`：一次開啟 workspace 裡所有 repo 的派工單
  - `services`：列出 workspace 的 repo（名稱、路徑、工單數、狀態統計）
  - `info` / `scope` 打通 workspace 資訊
  - 單檔模式行為不變；`/api/todo` 回傳形狀改為 {repos:[...]}（內部契約）

v1.2.0：新增 `ui` 子指令（todo_table + ui_server + ui.html），其餘行為不變。

F. 模組化：1059 行單檔拆為 4 個業務模組 + tests + cli。
行為 100% 與 v1.1.1 單檔版一致（19/19 測試全通過）。

Internal layout (F. 模組化重構後):
  resolver.py  - find_git_root, resolve_dispatch_file
  parser.py    - parse_frontmatter
  scope.py     - compute_scope, merge_scope, compute_report_dir
  info.py      - gather_info
  todo_table.py - 派工表格解析與手術式寫入（ui 用）
  ui_server.py - ui 子指令的本機 HTTP 伺服器
  ui.html      - ui 子指令的前端（單檔，無外部依賴）
  workspace.py - workspace.yaml 解析與多 repo 彙整（v1.3.0）
  tests.py     - 36 個 self-test + run_all_tests()
  cli.py       - 7 個 subcommand + main()
"""

__version__ = "1.3.1"
__status__ = "stable"
__codename__ = "workspace-multi-repo-ui"
__release_date__ = "2026-10-22"

# Re-export public API for convenient `from dispatch_tools import X` usage
from .resolver import find_git_root, resolve_dispatch_file
from .parser import parse_frontmatter
from .scope import compute_scope, merge_scope, compute_report_dir
from .info import gather_info
from .workspace import (
    load_workspace,
    resolve_workspace_path,
    expand_repos,
    workspace_snapshot,
)

__all__ = [
    # version metadata
    "__version__",
    "__status__",
    "__codename__",
    "__release_date__",
    # resolver
    "find_git_root",
    "resolve_dispatch_file",
    # parser
    "parse_frontmatter",
    # scope
    "compute_scope",
    "merge_scope",
    "compute_report_dir",
    # info
    "gather_info",
    # workspace
    "load_workspace",
    "resolve_workspace_path",
    "expand_repos",
    "workspace_snapshot",
]
