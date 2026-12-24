"""cli - CLI entry point for dispatch-tools.

模組職責：
  - 6 個 subcommand 處理器: cmd_resolve / cmd_parse / cmd_info / cmd_scope / cmd_test / cmd_ui
  - main(): argparse 設定 + dispatch
  - 退出碼契約（與 v1.1.1 單檔版 100% 一致）：
      0  Success
      1  Resolution or parsing error
      2  Missing dependency (e.g. PyYAML for parse)

F. 模組化：所有 cmd_* 函式與 argparse 設定完全不變，
僅 import 從 module-level 改為跨模組 import。
"""

import argparse
import json
import os
import sys
from pathlib import Path
from typing import Optional

from . import __version__, __codename__, __release_date__
from .resolver import resolve_dispatch_file
from .parser import parse_frontmatter
from .scope import compute_scope, merge_scope
from .info import gather_info
from .tests import run_all_tests
from . import workspace


# ──────────────────────────────────────────────────────────
# §7 CLI subcommands
# ──────────────────────────────────────────────────────────

def cmd_resolve(args: argparse.Namespace) -> int:
    try:
        cwd = Path(args.cwd) if args.cwd else None
        path = resolve_dispatch_file(cwd)
        if args.json:
            print(json.dumps({"dispatch_file": str(path)}, ensure_ascii=False))
        else:
            print(path)
        return 0
    except FileNotFoundError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1


def cmd_parse(args: argparse.Namespace) -> int:
    try:
        fm = parse_frontmatter(Path(args.file))
        if args.json:
            print(json.dumps(fm, ensure_ascii=False, indent=2))
        else:
            import yaml
            print(yaml.safe_dump(fm, allow_unicode=True, default_flow_style=False))
        return 0
    except FileNotFoundError as e:
        print(f"ERROR: file not found: {e}", file=sys.stderr)
        return 1
    except ValueError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1
    except RuntimeError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 2


def cmd_info(args: argparse.Namespace) -> int:
    try:
        cwd = Path(args.cwd) if args.cwd else None
        info = gather_info(cwd)
        print(json.dumps(info, ensure_ascii=False, indent=2))
        return 0
    except (FileNotFoundError, ValueError, RuntimeError) as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1


def cmd_scope(args: argparse.Namespace) -> int:
    """Lightweight scope check. Returns dispatch_file + scope + default_branch.

    Useful for shell scripts:
        eval $(dispatch-tools.py scope --shell)
        echo "Service: $SCOPE_SERVICE"
    """
    try:
        cwd = Path(args.cwd) if args.cwd else None
        path = resolve_dispatch_file(cwd)
        fm = parse_frontmatter(path)
        # v1.0.1 fix: use dispatch file's parent for git_root detection
        from .resolver import find_git_root
        git_root = find_git_root(path.parent)
        path_scope = compute_scope(path, git_root)
        fm_scope = fm.get("scope", {}) or {}
        scope, scope_source = merge_scope(path_scope, fm_scope)

        default_branch = (
            os.environ.get("DEFAULT_BRANCH")
            or fm.get("default_branch")
            or "develop"
        )

        if args.shell:
            # Shell-eval format: KEY=value
            print(f"DISPATCH_FILE={path}")
            print(f"SCOPE_TYPE={scope.get('type', 'unknown')}")
            print(f"SCOPE_SERVICE={scope.get('service') or ''}")
            print(f"SCOPE_REPO={scope.get('repo') or ''}")
            print(f"SCOPE_SOURCE={scope_source}")
            print(f"DEFAULT_BRANCH={default_branch}")
            ws = workspace.workspace_info(Path(args.cwd) if args.cwd else None)
            print(f"WORKSPACE_FILE={ws['file'] or ''}")
            print(f"WORKSPACE_REPOS={len(ws['repos'])}")
            if ws.get("error"):
                print(f"WORKSPACE_ERROR={ws['error']}")
        else:
            out = {
                "dispatch_file": str(path),
                "scope": scope,
                "scope_source": scope_source,
                "default_branch": default_branch,
            }
            if args.verbose:
                out["git_root"] = str(git_root) if git_root else None
                out["path_scope"] = path_scope
                out["frontmatter_scope"] = fm_scope
                out["workspace"] = workspace.workspace_info(Path(args.cwd) if args.cwd else None)
            print(json.dumps(out, ensure_ascii=False, indent=2))
        return 0
    except (FileNotFoundError, ValueError, RuntimeError) as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1


def cmd_test(args: argparse.Namespace) -> int:
    """Run self-tests for dispatch-tools.py."""
    passed, failed = run_all_tests()
    return 0 if failed == 0 else 1


def _workspace_repos(workspace_file: Optional[str] = None) -> tuple[list[dict], Path]:
    """載入 workspace.yaml，回傳 (repos, workspace 檔路徑)。"""
    if workspace_file:
        path = Path(workspace_file).expanduser()
        if path.is_dir():
            path = path / "workspace.yaml"
        if not path.is_file():
            raise FileNotFoundError(f"--workspace-file {workspace_file} 不存在")
        path = path.resolve()
    else:
        path = workspace.resolve_workspace_path()
        if path is None:
            raise FileNotFoundError(
                "找不到 workspace.yaml：設定 WORKSPACE_CONFIG 環境變數、"
                "或建立 ~/.claude/workspace.yaml"
            )
    repos = workspace.expand_repos(path, workspace.load_workspace(path))
    if not repos:
        raise ValueError(f"{path} 的 repos 清單是空的")
    return repos, path


def _single_repo(path: Path) -> dict:
    """單檔模式的 repo 描述（key 固定 default，介面不顯示頁籤）。"""
    parent = path.parent
    name = parent.parent.name if parent.name == "todo" else parent.name
    return {"key": "default", "name": name, "path": str(parent), "file": str(path)}


def cmd_ui(args: argparse.Namespace) -> int:
    """Open the dispatch file in a local browser editor (todo.md stays the source of truth)."""
    try:
        if args.workspace or args.workspace_file:
            if args.file:
                raise ValueError("--file 與 --workspace / --workspace-file 不可同時使用")
            if args.cwd:
                print("NOTE: --cwd 在 workspace 模式下不影響結果（workspace 檔由 WORKSPACE_CONFIG／"
                      "~/.claude/workspace.yaml／cwd 三層優先序決定）", file=sys.stderr)
            repos, _ = _workspace_repos(args.workspace_file)
        else:
            if args.file:
                path = Path(args.file).expanduser().resolve()
                if not path.is_file():
                    raise FileNotFoundError(f"{args.file} (resolved to {path}) does not exist")
            else:
                path = resolve_dispatch_file(Path(args.cwd) if args.cwd else None)
            repos = [_single_repo(path)]
    except (FileNotFoundError, ValueError, RuntimeError, OSError) as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1
    from .ui_server import serve
    try:
        return serve(repos, port=args.port, open_browser=not args.no_browser)
    except OSError as e:  # e.g. --port already in use
        print(f"ERROR: {e}", file=sys.stderr)
        return 1


def cmd_services(args: argparse.Namespace) -> int:
    """List the repos of the workspace (P3.4): name / path / dispatch file / task counts."""
    try:
        repos, ws_path = _workspace_repos(args.workspace_file)
        summary = workspace.repo_summary(repos)
    except (FileNotFoundError, ValueError, RuntimeError, OSError) as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1
    if args.json:
        print(json.dumps({"workspace": str(ws_path), "repos": summary},
                         ensure_ascii=False, indent=2))
        return 0
    print(f"工作區：{ws_path}")
    print()
    for repo in summary:
        print(f"  {repo['name']}")
        if not repo["path_exists"]:
            print(f"    路徑：{repo['path']}（不存在）")
            continue
        print(f"    路徑：{repo['path']}")
        print(f"    派工單：{repo['file']}（{'有' if repo['exists'] else '無'}）")
        if repo["exists"]:
            print(f"    工單數：{repo['task_count']}")
            for status, count in sorted(repo["status_counts"].items()):
                print(f"      {status}：{count}")
    # 路徑不存在不算錯誤（外接硬碟沒掛載是正常狀態），退出碼維持 0；健康檢查交給 verify-environment.sh
    missing = sum(1 for repo in summary if not repo["path_exists"])
    if missing:
        print()
        print(f"⚠️ {missing} 個 repo 的路徑在這台主機上不存在：workspace.yaml 若是從別台主機複製來的，"
              "要把 path 改成本機路徑；也可能是外接硬碟沒掛載。")
    return 0


# ──────────────────────────────────────────────────────────
# §9 Main
# ──────────────────────────────────────────────────────────

def main() -> int:
    parser = argparse.ArgumentParser(
        description=f"Helper utilities for dispatch-task-execution skill v{__version__}"
    )
    parser.add_argument(
        "--version", action="version",
        version=f"dispatch-tools.py {__version__} ({__codename__}, {__release_date__})",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    # resolve
    p_resolve = subparsers.add_parser(
        "resolve", help="Resolve the dispatch file path"
    )
    p_resolve.add_argument("--cwd", help="Working directory (default: current)")
    p_resolve.add_argument("--json", action="store_true", help="Output as JSON")
    p_resolve.set_defaults(func=cmd_resolve)

    # parse
    p_parse = subparsers.add_parser(
        "parse", help="Parse frontmatter from a dispatch file"
    )
    p_parse.add_argument("file", help="Path to dispatch file")
    p_parse.add_argument("--json", action="store_true", help="Output as JSON")
    p_parse.set_defaults(func=cmd_parse)

    # info
    p_info = subparsers.add_parser(
        "info",
        help="Combined: resolve + parse + derived values, output as JSON",
    )
    p_info.add_argument("--cwd", help="Working directory (default: current)")
    p_info.set_defaults(func=cmd_info)

    # scope
    p_scope = subparsers.add_parser(
        "scope",
        help="Lightweight scope check (dispatch_file + scope + default_branch)",
    )
    p_scope.add_argument("--cwd", help="Working directory (default: current)")
    p_scope.add_argument(
        "--shell", action="store_true",
        help="Output as KEY=value for `eval $(...)`",
    )
    p_scope.add_argument(
        "--verbose", action="store_true",
        help="Include git_root and raw path/frontmatter scopes",
    )
    p_scope.set_defaults(func=cmd_scope)

    # test
    p_test = subparsers.add_parser(
        "test", help="Run self-tests"
    )
    p_test.set_defaults(func=cmd_test)

    # ui
    p_ui = subparsers.add_parser(
        "ui", help="Edit the dispatch file in a local browser UI"
    )
    p_ui.add_argument("--cwd", help="Working directory (default: current)")
    p_ui.add_argument("--file", help="Dispatch file path (skips auto-resolve)")
    p_ui.add_argument("--port", type=int, default=0, help="Port (default: auto)")
    p_ui.add_argument("--no-browser", action="store_true", help="Do not open a browser")
    p_ui.add_argument(
        "--workspace", action="store_true",
        help="開啟全區介面：一次載入 workspace.yaml 裡所有 repo 的派工單",
    )
    p_ui.add_argument(
        "--workspace-file", help="workspace.yaml 路徑（優先於 WORKSPACE_CONFIG）"
    )
    p_ui.set_defaults(func=cmd_ui)

    # services
    p_services = subparsers.add_parser(
        "services", help="List the repos in the workspace (P3.4)"
    )
    p_services.add_argument(
        "--workspace-file", help="workspace.yaml 路徑（優先於 WORKSPACE_CONFIG）"
    )
    p_services.add_argument("--json", action="store_true", help="Output as JSON")
    p_services.set_defaults(func=cmd_services)

    args = parser.parse_args()
    return args.func(args)
