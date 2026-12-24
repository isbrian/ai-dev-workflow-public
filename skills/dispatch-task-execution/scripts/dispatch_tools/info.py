"""info - Info aggregation (resolve + parse + compute derived values).

模組職責：
  - gather_info: 一站式聚合所有派工單相關資訊
      - dispatch_file
      - git_root
      - scope (with scope_source)
      - default_branch (env > frontmatter > develop)
      - report_dir (env > frontmatter > compute_report_dir)
      - spec_dir, branch_prefix, workspace_config, retry_limit

對應 SKILL.md §演算法規格 - 設定值解析優先序表。
"""

import os
from pathlib import Path
from typing import Any, Optional

from .resolver import find_git_root, resolve_dispatch_file
from .parser import parse_frontmatter
from .scope import compute_scope, merge_scope, compute_report_dir
from . import workspace


def gather_info(cwd: Optional[Path] = None, home: Optional[Path] = None) -> dict[str, Any]:
    """Resolve + parse + compute all derived values.

    `home` 只給測試用（隔離本機的 ~/.claude/workspace.yaml）；正式呼叫走 None。
    """
    path = resolve_dispatch_file(cwd)
    fm = parse_frontmatter(path)
    # v1.0.1 fix: use dispatch file's parent for git_root detection,
    # not cwd, so DISPATCH_FILE pointing outside cwd still works correctly.
    git_root = find_git_root(path.parent)
    path_scope = compute_scope(path, git_root)

    # Frontmatter values (optional, may be missing)
    fm_scope = fm.get("scope", {}) or {}
    fm_default_branch = fm.get("default_branch")
    fm_report_dir = fm.get("report_dir")

    # Merge scope (P2): frontmatter wins, path-derived fills the rest
    scope, scope_source = merge_scope(path_scope, fm_scope)

    # Resolution priority: env > frontmatter > computed default
    default_branch = (
        os.environ.get("DEFAULT_BRANCH")
        or fm_default_branch
        or "develop"
    )
    report_dir = (
        os.environ.get("REPORT_DIR")
        or fm_report_dir
        or compute_report_dir(scope)
    )

    return {
        "dispatch_file": str(path),
        "git_root": str(git_root) if git_root else None,
        "scope": scope,
        "scope_source": scope_source,
        "path_scope": path_scope,
        "frontmatter_scope": fm_scope,
        "default_branch": default_branch,
        "report_dir": report_dir,
        "spec_dir": os.environ.get("SPEC_DIR", "todo/spec/"),
        "branch_prefix": os.environ.get("BRANCH_PREFIX", "feature/"),
        "workspace_config": os.environ.get("WORKSPACE_CONFIG", "workspace.yaml"),
        "workspace": workspace.workspace_info(cwd, home),
        "retry_limit": int(os.environ.get("RETRY_LIMIT", "3")),
    }
