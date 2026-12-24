"""resolver - Dispatch file path resolution.

模組職責：
  - find_git_root: 偵測 git repo root（v1.1.1 嚴格化：只接受 .git/ 目錄）
  - resolve_dispatch_file: 依優先序解析派工單路徑
      1. DISPATCH_FILE 環境變數
      2. DISPATCH_PATHS 環境變數（v1.1.0 逗號分隔搜尋清單）
      3. cwd/todo/todo.md
      4. 向上搜尋至 git repo root
      5. 找不到 → FileNotFoundError（F1 致命）

對應 SKILL.md §演算法規格 - 派工單解析虛擬碼 + Git Root 偵測策略。
"""

import os
import subprocess
from pathlib import Path
from typing import Optional


def find_git_root(start: Path) -> Optional[Path]:
    """Find the git repository root by walking up the tree.

    Strategy:
      1. Try `git rev-parse --show-toplevel` (handles worktrees, submodules)
      2. Fallback: walk up looking for `.git/` directory (must be dir, not file)

    v1.1.1: Fallback is strict — only accepts `.git/` as a directory. A `.git`
    file (e.g. accidental empty file) is treated as "not a git root" and
    walking continues. Real `.git` is always a directory. Submodules and
    worktrees are handled by the primary `git rev-parse` path.
    """
    try:
        result = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            cwd=str(start),
            capture_output=True,
            text=True,
            check=True,
            timeout=5,
        )
        return Path(result.stdout.strip()).resolve()
    except (subprocess.CalledProcessError, FileNotFoundError, subprocess.TimeoutExpired):
        # Fallback: walk up looking for .git/ (directory only)
        current = start.resolve()
        while current != current.parent:
            if (current / ".git").is_dir():   # v1.1.1: was (current / ".git").exists()
                return current
            current = current.parent
        return None


def resolve_dispatch_file(cwd: Optional[Path] = None) -> Path:
    """Resolve the dispatch file path using the documented priority.

    Priority (highest to lowest):
      1. DISPATCH_FILE env var (must exist; raises if missing)
      2. DISPATCH_PATHS env var (comma-separated; first existing wins)
      3. cwd/todo/todo.md
      4. Upward search to git repo root
      5. Raises FileNotFoundError (F1 fatal)
    """
    if cwd is None:
        cwd = Path.cwd()

    # Priority 1: Environment variable
    env_dispatch = os.environ.get("DISPATCH_FILE")
    if env_dispatch:
        path = Path(env_dispatch).expanduser().resolve()
        if not path.exists():
            raise FileNotFoundError(
                f"DISPATCH_FILE={env_dispatch} "
                f"(resolved to {path}) does not exist"
            )
        return path

    # Priority 1.5 (v1.1.0): DISPATCH_PATHS - comma-separated search list
    # Each entry can be:
    #   - Path to a .md file (absolute or relative)
    #   - Path to a directory (will append todo.md)
    # First existing entry wins; if none exist, fall through to Priority 2.
    env_paths = os.environ.get("DISPATCH_PATHS")
    if env_paths:
        for raw in env_paths.split(","):
            entry = raw.strip()
            if not entry:
                continue
            candidate = Path(entry).expanduser()
            if not candidate.is_absolute():
                candidate = (cwd / candidate).resolve()
            # If entry is a directory, look for todo.md inside
            if candidate.is_dir():
                candidate = candidate / "todo.md"
            if candidate.exists() and candidate.is_file():
                return candidate.resolve()

    # Priority 2-3: Auto-search (cwd first, then upward)
    git_root = find_git_root(cwd)
    current = cwd.resolve()
    searched: list[str] = []

    while True:
        candidate = current / "todo" / "todo.md"
        searched.append(str(candidate))
        if candidate.exists():
            return candidate

        # Stop at git root
        if git_root and current == git_root:
            break
        # Stop at filesystem root
        if current.parent == current:
            break
        current = current.parent

    searched_str = "\n  - ".join(searched)
    raise FileNotFoundError(
        f"No todo/todo.md found in {cwd} or any parent directory "
        f"up to {'git root ' + str(git_root) if git_root else 'filesystem root'}.\n"
        f"Searched:\n  - {searched_str}\n"
        f"Set DISPATCH_FILE env var to specify explicitly, "
        f"or use DISPATCH_PATHS for a search list."
    )
