"""workspace - workspace.yaml 解析與多 repo 派工單彙整（P3.1）。

模組職責：
  - default_workspace_file: 本機預設位置 ~/.claude/workspace.yaml
  - resolve_workspace_path: 依優先序找出 workspace 檔
      1. WORKSPACE_CONFIG 環境變數（指向檔案或目錄）
      2. ~/.claude/workspace.yaml
      3. cwd/workspace.yaml（向上搜尋至 git repo root）
      都沒有 → 回 None；env 指到不存在的檔 → FileNotFoundError（不靜默降級）
  - load_workspace: 解析 YAML + 驗證 schema
  - expand_repos: 展開路徑（~ / 相對路徑），算出各 repo 的派工單檔
  - workspace_snapshot: 給 UI 用的多 repo 資料結構
  - repo_summary: 工單數與狀態統計（給 `services` 子指令與 info 用）

schema（權威定義在 SKILL.md §workspace.yaml schema）：

    repos:
      - name: ai-dev-workflow                    # 必填，不 可重複
        path: ~/Documents/專案/ai-dev-workflow    # 必填，~ 與相對路徑都支援
        todo: todo/todo.md                       # 選填，預設 todo/todo.md

相對路徑以 workspace.yaml 所在目錄為基準，不是以 cwd 為基準——
這份檔案是給「在別的目錄也要找得到同一份 workspace」用的。
"""

import os
from pathlib import Path
from typing import Any, Optional

from . import todo_table
from .resolver import find_git_root

DEFAULT_TODO = "todo/todo.md"


def _path_exists(path: str) -> bool:
    """repo 的 path 是不是存在的目錄。

    workspace.yaml 每台主機各一份；從別台複製來的 path 在這台不存在時，
    要跟「repo 在、只是沒有派工單」分開標示，不然會往錯的方向查。
    """
    try:
        return Path(path).is_dir()
    except OSError:
        return False


def default_workspace_file(home: Optional[Path] = None) -> Path:
    """本機預設位置：~/.claude/workspace.yaml"""
    base = Path(home) if home is not None else Path.home()
    return base / ".claude" / "workspace.yaml"


def resolve_workspace_path(
    cwd: Optional[Path] = None, home: Optional[Path] = None
) -> Optional[Path]:
    """依優先序找出 workspace 檔；找不到回 None。"""
    env = os.environ.get("WORKSPACE_CONFIG")
    if env:
        path = Path(env).expanduser()
        if path.is_dir():
            path = path / "workspace.yaml"
        if not path.is_file():
            raise FileNotFoundError(
                f"WORKSPACE_CONFIG={env} (resolved to {path}) does not exist"
            )
        return path.resolve()

    home_ws = default_workspace_file(home)
    if home_ws.is_file():
        return home_ws.resolve()

    if cwd is None:
        cwd = Path.cwd()
    git_root = find_git_root(cwd)
    current = Path(cwd).resolve()
    while True:
        candidate = current / "workspace.yaml"
        if candidate.is_file():
            return candidate.resolve()
        if git_root and current == git_root:
            break
        if current.parent == current:
            break
        current = current.parent
    return None


def load_workspace(path: Path) -> dict[str, Any]:
    """解析 workspace.yaml，回傳 {"repos": [{"name", "path", "todo"?}]}。

    失敗語意：檔案不存在 → FileNotFoundError；YAML 語法錯或 schema 不符 → ValueError；
    缺 PyYAML → RuntimeError。
    """
    p = Path(path).expanduser()
    if not p.is_file():
        raise FileNotFoundError(f"workspace 檔不存在：{p}")
    try:
        import yaml
    except ImportError as e:
        raise RuntimeError(
            "解析 workspace.yaml 需要 PyYAML（pip install pyyaml）"
        ) from e
    try:
        data = yaml.safe_load(p.read_text(encoding="utf-8"))
    except yaml.YAMLError as e:
        raise ValueError(f"{p} YAML 語法錯：{e}") from e
    if not isinstance(data, dict):
        raise ValueError(f"{p} 必須是 mapping")
    repos = data.get("repos")
    if not isinstance(repos, list):
        raise ValueError(f"{p} 缺少 repos 清單")

    seen: set[str] = set()
    out: list[dict[str, Any]] = []
    for i, item in enumerate(repos):
        if not isinstance(item, dict):
            raise ValueError(f"{p} 的 repos[{i}] 必須是 mapping")
        name = str(item.get("name", "")).strip()
        raw_path = str(item.get("path", "")).strip()
        if not name:
            raise ValueError(f"{p} 的 repos[{i}] 缺少 name")
        if not raw_path:
            raise ValueError(f"{p} 的 repos[{i}] 缺少 path")
        if name in seen:
            raise ValueError(f"{p} 的 repos[{i}] name 重複：{name}")
        seen.add(name)
        entry: dict[str, Any] = {"name": name, "path": raw_path}
        todo = str(item.get("todo", "") or "").strip()
        if todo:
            entry["todo"] = todo
        out.append(entry)
    return {"repos": out}


def _expand_home(raw: str, home: Path) -> Path:
    if raw == "~":
        return home
    if raw.startswith("~/"):
        return home / raw[2:]
    return Path(raw).expanduser()


def expand_repos(
    workspace_file: Path, workspace: dict[str, Any], home: Optional[Path] = None
) -> list[dict[str, Any]]:
    """展開各 repo 的路徑與派工單檔位置。

    回傳每筆：{key, name, path, file, exists}
    key 是給 API 用的穩定識別（workspace 裡就是 name；單檔模式用 "default"）。

    `todo` 必須留在 repo 目錄內：絕對路徑或 `..` 走脫都拒絕。
    `path` 本身不限制——repo 本來就散落各處，那是這份檔案的用途。
    """
    base = Path(workspace_file).expanduser().resolve().parent
    home_dir = Path(home) if home is not None else Path.home()
    out: list[dict[str, Any]] = []
    for i, entry in enumerate(workspace.get("repos", [])):
        repo_path = _expand_home(entry["path"], home_dir)
        if not repo_path.is_absolute():
            repo_path = base / repo_path
        repo_path = Path(os.path.normpath(str(repo_path)))

        todo_raw = entry.get("todo", DEFAULT_TODO)
        todo_rel = Path(todo_raw)
        if todo_rel.is_absolute():
            raise ValueError(
                f"repos[{i}]（{entry['name']}）的 todo 不可為絕對路徑（要相對於 path）：{todo_raw}"
            )
        repo_root = repo_path.resolve()
        todo_file = Path(os.path.normpath(str(repo_root / todo_rel)))
        if not todo_file.is_relative_to(repo_root):
            raise ValueError(
                f"repos[{i}]（{entry['name']}）的 todo 不可走出 repo 目錄：{todo_raw}"
            )

        out.append({
            "key": entry["name"],
            "name": entry["name"],
            "path": str(repo_path),
            "file": str(todo_file),
            "exists": todo_file.is_file(),
        })
    return out


def workspace_snapshot(repos: list[dict[str, Any]]) -> dict[str, Any]:
    """給 UI 用的多 repo 資料結構：{"repos": [{key, name, path, path_exists, file, exists, tables, error}]}。

    單檔模式就是只有一筆的 repos；兩種模式走同一個形狀，前端不用分叉。

    **逐 repo 容錯**：某個 repo 的檔案讀不到（權限、非 UTF-8）時只在那一筆標 error，
    其他 repo 照常回資料——一個壞掉的 repo 不該讓整個 workspace 開不起來。
    """
    out: list[dict[str, Any]] = []
    for repo in repos:
        file_path = Path(repo["file"])
        repo_path = repo.get("path", str(file_path.parent))
        exists = False
        tables: list[dict[str, Any]] = []
        error: Optional[str] = None
        try:
            exists = file_path.is_file()
        except OSError as e:
            error = f"無法檢查派工單檔：{e}"
        if exists and error is None:
            try:
                tables = todo_table.parse_tables(todo_table.load_lines(file_path))
            except (OSError, UnicodeDecodeError) as e:
                error = f"無法讀取派工單：{e}"
        out.append({
            "key": repo.get("key", repo.get("name", "default")),
            "name": repo.get("name", repo.get("key", "default")),
            "path": repo_path,
            "path_exists": _path_exists(repo_path),
            "file": str(file_path),
            "exists": exists,
            "tables": tables,
            "error": error,
        })
    return {"repos": out}


def repo_summary(repos: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """每個 repo 的工單數與狀態統計（給 `services` 子指令與 info 用）。逐 repo 容錯。"""
    out: list[dict[str, Any]] = []
    for repo in repos:
        file_path = Path(repo["file"])
        repo_path = repo.get("path", str(file_path.parent))
        counts: dict[str, int] = {}
        total = 0
        exists = False
        error: Optional[str] = None
        try:
            exists = file_path.is_file()
        except OSError as e:
            error = f"無法檢查派工單檔：{e}"
        if exists and error is None:
            try:
                tables = todo_table.parse_tables(todo_table.load_lines(file_path))
            except (OSError, UnicodeDecodeError) as e:
                error = f"無法讀取派工單：{e}"
                tables = []
            for table in tables:
                if "狀態" not in table["header"]:
                    continue
                col = table["header"].index("狀態")
                for row in table["rows"]:
                    if not row["ok"]:
                        continue
                    total += 1
                    status = (row["cells"][col] if col < len(row["cells"]) else "").strip()
                    counts[status or "（空白＝待執行）"] = counts.get(status or "（空白＝待執行）", 0) + 1
        out.append({
            "key": repo.get("key", repo.get("name", "default")),
            "name": repo.get("name", repo.get("key", "default")),
            "path": repo_path,
            "path_exists": _path_exists(repo_path),
            "file": str(file_path),
            "exists": exists,
            "task_count": total,
            "status_counts": counts,
            "error": error,
        })
    return out


def workspace_info(cwd: Optional[Path] = None, home: Optional[Path] = None) -> dict[str, Any]:
    """給 info / scope 用：找到 workspace 就回 {file, repos, error}；找不到回空。

    壞掉的 workspace 不該讓 `info` 整個失敗——那是附帶資訊，不是主要輸出；
    但要把原因帶出來，否則使用者會以為「這個 workspace 本來就沒有 repo」。

    `home` 只給測試用（隔離本機的 ~/.claude/workspace.yaml）；正式呼叫走 None。
    """
    try:
        path = resolve_workspace_path(Path(cwd) if cwd else None, home)
    except (FileNotFoundError, OSError) as e:
        return {"file": None, "repos": [], "error": str(e)}
    if path is None:
        return {"file": None, "repos": [], "error": None}
    try:
        repos = expand_repos(path, load_workspace(path))
    except (ValueError, RuntimeError, OSError) as e:
        return {"file": str(path), "repos": [], "error": str(e)}
    return {"file": str(path), "repos": repo_summary(repos), "error": None}
