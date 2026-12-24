"""scope - Scope computation and merging.

模組職責：
  - compute_scope: 從派工單路徑 + git_root 推導 scope 結構
      - type: 'single-repo' | 'monorepo' | 'unknown'
      - service: service name（for monorepo）或 None
      - repo: repo 目錄名
  - merge_scope: 合併 path-derived 與 frontmatter scope（frontmatter 勝）
  - compute_report_dir: 從 scope 推導報告目錄

對應 SKILL.md §演算法規格 - Scope 推導規則表 + 設定值解析優先序。
"""

from pathlib import Path
from typing import Any, Optional


def compute_scope(
    dispatch_path: Path, git_root: Optional[Path]
) -> dict[str, Any]:
    """Compute the scope identifier for a resolved dispatch file.

    Returns dict with:
      - type: 'single-repo' | 'monorepo' | 'unknown'
      - service: service name (for monorepo) or None
      - repo: repo directory name

    Heuristics (v1.0.1):
      - Standard pattern `<path>/todo/todo.md`:
          * No parent dirs → single-repo
          * Has parent dirs → monorepo, service = deepest parent
      - Sub-dispatch pattern `<repo>/todo/<name>.md`:
          * Treat as single-repo category, service = file stem
      - Custom pattern `<path>/<file>.md` outside todo/:
          * Treat as single-repo, service = file stem
    """
    if git_root is None:
        return {"type": "unknown", "service": None, "repo": None}

    try:
        rel = dispatch_path.relative_to(git_root)
    except ValueError:
        return {"type": "unknown", "service": None, "repo": None}

    parts = list(rel.parts)
    if not parts:
        return {"type": "unknown", "service": None, "repo": git_root.name}

    # Extract service name from filename (strip .md extension)
    filename = parts[-1]
    service_name = filename[:-3] if filename.endswith(".md") else filename
    parts = parts[:-1]  # remove filename

    # Strip "todo" directory if present
    in_todo_dir = bool(parts) and parts[-1] == "todo"
    if in_todo_dir:
        parts = parts[:-1]

    # Standard pattern: filename is "todo.md" → service is parent dir
    if filename == "todo.md":
        if not parts:
            return {"type": "single-repo", "service": None, "repo": git_root.name}
        return {"type": "monorepo", "service": parts[-1], "repo": git_root.name}

    # Non-standard filename (e.g. todo/cms.md or dispatch.md):
    # treat as single-repo category, service is file stem
    return {
        "type": "single-repo",
        "service": service_name,
        "repo": git_root.name,
    }


def merge_scope(
    path_scope: dict[str, Any], fm_scope: Any
) -> tuple[dict[str, Any], str]:
    """Merge path-derived scope with frontmatter scope.

    Frontmatter wins for keys it provides; path-derived fills the rest.
    Returns (merged_scope, source) where source is 'frontmatter' or 'path-derived'.

    P2 rationale: single dispatch file may have both path-derived and
    frontmatter scope; previously both were returned which confused callers.
    Now `scope` is always authoritative, and `scope_source` indicates provenance.
    """
    if isinstance(fm_scope, dict) and fm_scope:
        merged = {
            "type": fm_scope.get("type", path_scope.get("type", "unknown")),
            "service": fm_scope.get("service", path_scope.get("service")),
            "repo": fm_scope.get("repo", path_scope.get("repo")),
        }
        return merged, "frontmatter"
    return path_scope, "path-derived"


def compute_report_dir(scope: dict[str, Any]) -> str:
    """Compute the report directory based on scope.

    Monorepo with service: ./report/{service}/
    Otherwise: ./report/
    """
    if scope.get("type") == "monorepo" and scope.get("service"):
        return f"./report/{scope['service']}/"
    return "./report/"
