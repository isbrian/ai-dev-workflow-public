"""tests - 36 個 self-test 與 test runner.

模組職責：
  - _test_* 函式（v1.0=9, v1.0.1=2, v1.1.0=3, v1.1.1=1, P2=4, ui=7, workspace=10）
  - TESTS list: 對外公開的 test 註冊表
  - run_all_tests(): 執行所有測試，回傳 (passed, failed)
  - cmd_test(): CLI 入口，印出結果

F. 模組化：所有 _test_* 函式內容完全不變（從原 dispatch-tools.py 搬過來），
僅 import 路徑從同檔 module-level 改為跨模組 import。
"""

import json
import os
import shutil
import sys
import tempfile
from pathlib import Path

from .resolver import find_git_root, resolve_dispatch_file
from .parser import parse_frontmatter
from .scope import compute_scope, merge_scope
from .info import gather_info
from . import todo_table, ui_server, workspace
# cli 裡面 import 了這個模組，模組層級再 import cli 會變成循環匯入；
# 需要 cli 的測試在函式裡面 import。


# ──────────────────────────────────────────────────────────
# Test scaffolding
# ──────────────────────────────────────────────────────────

def _setup_test_repo(structure: dict[str, str]) -> Path:
    """Create a temp repo with the given structure. Returns resolved tmpdir Path.

    structure: relative path -> file content

    Note: returns `.resolve()`-d path so comparisons work on macOS
    where /tmp is a symlink to /private/tmp.
    """
    tmpdir = Path(tempfile.mkdtemp(prefix="dispatch-test-")).resolve()
    (tmpdir / ".git").mkdir()
    for rel_path, content in structure.items():
        full = tmpdir / rel_path
        full.parent.mkdir(parents=True, exist_ok=True)
        full.write_text(content, encoding="utf-8")
    return tmpdir


# ──────────────────────────────────────────────────────────
# v1.0 tests (9)
# ──────────────────────────────────────────────────────────

def _test_single_repo() -> None:
    """Test: cwd=git_root, no env, expect git_root/todo/todo.md."""
    tmp = _setup_test_repo({"todo/todo.md": "# Root\n"})
    try:
        path = resolve_dispatch_file(tmp)
        assert path == tmp / "todo" / "todo.md", f"Got {path}"
        # Also test scope
        scope = compute_scope(path, tmp)
        assert scope["type"] == "single-repo", f"Got {scope}"
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_monorepo() -> None:
    """Test: monorepo with service, expect service/todo/todo.md (closest)."""
    tmp = _setup_test_repo({
        "todo/todo.md": "# Root\n",
        "services/auth/todo/todo.md": "# Auth\n",
        "services/payment/todo/todo.md": "# Payment\n",
    })
    try:
        # From auth service dir, should find auth/todo/todo.md
        auth_dir = tmp / "services" / "auth"
        path = resolve_dispatch_file(auth_dir)
        assert path == tmp / "services" / "auth" / "todo" / "todo.md", (
            f"Got {path}, expected auth/todo/todo.md"
        )
        scope = compute_scope(path, tmp)
        assert scope["type"] == "monorepo", f"Got {scope}"
        assert scope["service"] == "auth", f"Got {scope}"

        # From payment service dir, should find payment/todo/todo.md
        payment_dir = tmp / "services" / "payment"
        path = resolve_dispatch_file(payment_dir)
        assert path == tmp / "services" / "payment" / "todo" / "todo.md", (
            f"Got {path}, expected payment/todo/todo.md"
        )

        # From root, should find root/todo/todo.md (closest)
        path = resolve_dispatch_file(tmp)
        assert path == tmp / "todo" / "todo.md", (
            f"From root, got {path}, expected root/todo/todo.md"
        )
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_env_override() -> None:
    """Test: DISPATCH_FILE set, expect that file (regardless of cwd)."""
    tmp = _setup_test_repo({"custom-todo.md": "# Custom\n"})
    custom = tmp / "custom-todo.md"
    original = os.environ.get("DISPATCH_FILE")
    try:
        os.environ["DISPATCH_FILE"] = str(custom)
        # From a different dir, should still find the custom one
        other_dir = Path("/tmp") if Path("/tmp").exists() else Path.cwd()
        path = resolve_dispatch_file(other_dir)
        assert path == custom, f"Got {path}, expected {custom}"
    finally:
        if original is None:
            os.environ.pop("DISPATCH_FILE", None)
        else:
            os.environ["DISPATCH_FILE"] = original
        shutil.rmtree(tmp, ignore_errors=True)


def _test_env_override_missing() -> None:
    """Test: DISPATCH_FILE set to nonexistent file, expect FileNotFoundError."""
    original = os.environ.get("DISPATCH_FILE")
    try:
        os.environ["DISPATCH_FILE"] = "/tmp/definitely-does-not-exist-12345.md"
        try:
            resolve_dispatch_file()
            raise AssertionError("Expected FileNotFoundError")
        except FileNotFoundError as e:
            assert "DISPATCH_FILE" in str(e), f"Wrong error: {e}"
    finally:
        if original is None:
            os.environ.pop("DISPATCH_FILE", None)
        else:
            os.environ["DISPATCH_FILE"] = original


def _test_not_found() -> None:
    """Test: no todo/todo.md anywhere, expect FileNotFoundError."""
    tmp = _setup_test_repo({})  # .git only, no todo/
    original = os.environ.get("DISPATCH_FILE")
    try:
        os.environ.pop("DISPATCH_FILE", None)
        try:
            resolve_dispatch_file(tmp)
            raise AssertionError("Expected FileNotFoundError")
        except FileNotFoundError as e:
            assert "No todo/todo.md found" in str(e), f"Wrong error: {e}"
    finally:
        if original is not None:
            os.environ["DISPATCH_FILE"] = original
        shutil.rmtree(tmp, ignore_errors=True)


def _test_frontmatter() -> None:
    """Test: parse a known frontmatter."""
    content = """---
scope:
  type: monorepo
  service: auth
default_branch: main
report_dir: ./report/auth/
---

# Dispatch
"""
    tmp = _setup_test_repo({"todo/todo.md": content})
    try:
        fm = parse_frontmatter(tmp / "todo" / "todo.md")
        assert fm.get("default_branch") == "main", f"Got {fm.get('default_branch')}"
        assert fm.get("scope", {}).get("service") == "auth"
        assert fm.get("report_dir") == "./report/auth/"
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_frontmatter_missing() -> None:
    """Test: parse file with no frontmatter, expect empty dict."""
    content = "# No frontmatter here\n\nJust content.\n"
    tmp = _setup_test_repo({"todo/todo.md": content})
    try:
        fm = parse_frontmatter(tmp / "todo" / "todo.md")
        assert fm == {}, f"Expected empty dict, got {fm}"
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_frontmatter_invalid() -> None:
    """Test: invalid YAML in frontmatter, expect ValueError."""
    content = """---
scope: [unclosed
default_branch: main
---

# Broken
"""
    tmp = _setup_test_repo({"todo/todo.md": content})
    try:
        try:
            parse_frontmatter(tmp / "todo" / "todo.md")
            raise AssertionError("Expected ValueError")
        except ValueError as e:
            assert "frontmatter" in str(e).lower()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_info_aggregation() -> None:
    """Test: info command aggregates all values correctly."""
    content = """---
scope:
  type: monorepo
  service: billing
default_branch: release
---

# Dispatch
"""
    tmp = _setup_test_repo({
        "todo/todo.md": content,
        "services/billing/todo/todo.md": content,
    })
    try:
        # From billing service, with env override
        os.environ["DEFAULT_BRANCH"] = "env-branch"
        try:
            billing_dir = tmp / "services" / "billing"
            # 傳入假的 home：避免讀到本機真的 ~/.claude/workspace.yaml，測試才隔離
            info = gather_info(billing_dir, home=tmp / "no-home")
            assert info["default_branch"] == "env-branch", (
                f"env should win, got {info['default_branch']}"
            )
            assert info["scope"]["service"] == "billing"
            assert info["scope"]["type"] == "monorepo"
            assert info["report_dir"] == "./report/billing/", (
                f"Auto-computed report_dir, got {info['report_dir']}"
            )
        finally:
            os.environ.pop("DEFAULT_BRANCH", None)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


# ──────────────────────────────────────────────────────────
# P2 additions (4) - scope merge scenarios
# ──────────────────────────────────────────────────────────

def _test_scope_merge_with_frontmatter() -> None:
    """Test (P2): frontmatter scope wins over path-derived scope."""
    # Path would give: type=monorepo, service=billing, repo=<tmp-name>
    # Frontmatter gives: type=monorepo, service=custom-name, repo=custom-repo
    # Expected: frontmatter wins, scope_source=frontmatter
    content = """---
scope:
  type: monorepo
  service: custom-name
  repo: custom-repo
default_branch: main
---
"""
    tmp = _setup_test_repo({
        "services/billing/todo/todo.md": content,
    })
    try:
        billing = tmp / "services" / "billing"
        scope, source = merge_scope(
            compute_scope(billing / "todo" / "todo.md", tmp),
            {"type": "monorepo", "service": "custom-name", "repo": "custom-repo"},
        )
        assert scope["service"] == "custom-name", f"Got {scope}"
        assert scope["repo"] == "custom-repo", f"Got {scope}"
        assert source == "frontmatter", f"Got {source}"
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_scope_merge_without_frontmatter() -> None:
    """Test (P2): path-derived scope used when no frontmatter scope."""
    content = """---
default_branch: main
---
"""
    tmp = _setup_test_repo({
        "services/billing/todo/todo.md": content,
    })
    try:
        billing = tmp / "services" / "billing"
        path = billing / "todo" / "todo.md"
        scope, source = merge_scope(
            compute_scope(path, tmp),
            {},  # no frontmatter scope
        )
        assert scope["service"] == "billing", f"Got {scope}"
        assert source == "path-derived", f"Got {source}"
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_scope_merge_partial_frontmatter() -> None:
    """Test (P2): frontmatter provides partial scope, path fills the rest."""
    # Frontmatter has only 'type', path has 'service' and 'repo'
    tmp = _setup_test_repo({
        "services/billing/todo/todo.md": "# No frontmatter\n",
    })
    try:
        billing = tmp / "services" / "billing"
        path = billing / "todo" / "todo.md"
        scope, source = merge_scope(
            compute_scope(path, tmp),
            {"type": "single-repo"},  # frontmatter only has type
        )
        # service should still come from path (frontmatter didn't provide it)
        assert scope["type"] == "single-repo", f"Got {scope}"
        assert scope["service"] == "billing", f"Got {scope}"  # from path
        assert source == "frontmatter", f"Got {source}"
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_scope_subcommand() -> None:
    """Test (P2): `scope` subcommand returns minimal JSON."""
    content = """---
scope:
  type: monorepo
  service: auth
  repo: acme-platform
default_branch: main
---
"""
    tmp = _setup_test_repo({
        "services/auth/todo/todo.md": content,
    })
    try:
        auth = tmp / "services" / "auth"
        # Use gather_info path (which is what cmd_scope uses)
        info = gather_info(auth)
        # scope and scope_source should be present
        assert info["scope"]["service"] == "auth"
        assert info["scope_source"] == "frontmatter"
        # path_scope should also be present (for verbose mode)
        assert info["path_scope"]["service"] == "auth"
        assert info["path_scope"]["repo"] != "acme-platform", (
            f"path_scope should differ from frontmatter, got {info['path_scope']}"
        )
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


# ──────────────────────────────────────────────────────────
# v1.0.1 additions (2) - real upgrade test fixes
# ──────────────────────────────────────────────────────────

def _test_subdispatch_in_todo() -> None:
    """v1.0.1: sub-dispatch pattern <repo>/todo/<name>.md treated as single-repo
    category, service = file stem (no .md). Regression for real upgrade test."""
    tmp = _setup_test_repo({
        "todo/todo.md": "# Main\n",
        "todo/cms.md": "# CMS sub\n",
        "todo/svc-c.md": "# Svc C sub\n",
    })
    try:
        # Use DISPATCH_FILE to point to sub-dispatch
        original = os.environ.get("DISPATCH_FILE")
        os.environ["DISPATCH_FILE"] = str(tmp / "todo" / "cms.md")
        try:
            path = resolve_dispatch_file(tmp)
            assert path == tmp / "todo" / "cms.md", f"Got {path}"

            git_root = find_git_root(path.parent)
            scope = compute_scope(path, git_root)
            assert scope["type"] == "single-repo", f"Got {scope}"
            assert scope["service"] == "cms", f"Expected service=cms (no .md), got {scope}"
            assert scope["repo"] == tmp.name, f"Got {scope}"
        finally:
            if original is None:
                os.environ.pop("DISPATCH_FILE", None)
            else:
                os.environ["DISPATCH_FILE"] = original
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_git_root_from_path() -> None:
    """v1.0.1: gather_info / cmd_scope use path.parent for git_root detection,
    not cwd. Fixes cross-directory DISPATCH_FILE bug."""
    tmp = _setup_test_repo({
        "todo/todo.md": "# Main\n",
        "todo/sub.md": "# Sub\n",
    })
    try:
        # Simulate cwd being OUTSIDE the repo, but DISPATCH_FILE pointing in
        original = os.environ.get("DISPATCH_FILE")
        os.environ["DISPATCH_FILE"] = str(tmp / "todo" / "sub.md")
        try:
            # Use Path("/") as cwd (outside repo) - should still find correct git_root
            # via path.parent
            info = gather_info(Path("/"))
            # git_root should be the temp repo, not / or its parent
            assert Path(info["git_root"]).resolve() == tmp.resolve(), (
                f"git_root should be temp repo, got {info['git_root']}"
            )
            # scope.service should be 'sub' (no .md), type single-repo
            assert info["scope"]["service"] == "sub", f"Got {info['scope']}"
            assert info["scope"]["type"] == "single-repo", f"Got {info['scope']}"
        finally:
            if original is None:
                os.environ.pop("DISPATCH_FILE", None)
            else:
                os.environ["DISPATCH_FILE"] = original
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


# ──────────────────────────────────────────────────────────
# v1.1.0 additions (3) - P3.2 DISPATCH_PATHS
# ──────────────────────────────────────────────────────────

def _test_dispatch_paths_first_match() -> None:
    """Test: DISPATCH_PATHS with multiple entries, first existing wins (v1.1.0)."""
    # Create two candidate files in separate tmpdirs
    tmp_a = _setup_test_repo({".gitkeep": ""})
    tmp_b = _setup_test_repo({".gitkeep": ""})
    first = tmp_a / "alt-dispatch.md"
    second = tmp_b / "alt-dispatch.md"
    first.write_text("# A\n", encoding="utf-8")
    second.write_text("# B\n", encoding="utf-8")

    original_dispatch = os.environ.get("DISPATCH_FILE")
    original_paths = os.environ.get("DISPATCH_PATHS")
    try:
        os.environ.pop("DISPATCH_FILE", None)
        # Set DISPATCH_PATHS to two comma-separated entries
        os.environ["DISPATCH_PATHS"] = f"{first},{second}"
        # From any cwd, should resolve to the first existing entry
        path = resolve_dispatch_file(Path("/tmp") if Path("/tmp").exists() else Path.cwd())
        assert path == first.resolve(), f"Got {path}, expected {first.resolve()}"
    finally:
        if original_dispatch is None:
            os.environ.pop("DISPATCH_FILE", None)
        else:
            os.environ["DISPATCH_FILE"] = original_dispatch
        if original_paths is None:
            os.environ.pop("DISPATCH_PATHS", None)
        else:
            os.environ["DISPATCH_PATHS"] = original_paths
        shutil.rmtree(tmp_a, ignore_errors=True)
        shutil.rmtree(tmp_b, ignore_errors=True)


def _test_dispatch_paths_dir_entry() -> None:
    """Test: DISPATCH_PATHS accepts directory entries, appends todo.md (v1.1.0)."""
    # Create a directory with todo.md inside
    tmp = _setup_test_repo({})
    dispatch_dir = tmp / "dispatch"
    dispatch_dir.mkdir()
    target = dispatch_dir / "todo.md"
    target.write_text("# In subdir\n", encoding="utf-8")

    # And a second directory without todo.md (should be skipped)
    empty_dir = tmp / "empty"
    empty_dir.mkdir()

    original_dispatch = os.environ.get("DISPATCH_FILE")
    original_paths = os.environ.get("DISPATCH_PATHS")
    try:
        os.environ.pop("DISPATCH_FILE", None)
        # Comma list: empty dir (skip), then dir with todo.md
        os.environ["DISPATCH_PATHS"] = f"{empty_dir},{dispatch_dir}"
        path = resolve_dispatch_file(
            Path("/tmp") if Path("/tmp").exists() else Path.cwd()
        )
        assert path == target.resolve(), f"Got {path}, expected {target.resolve()}"
    finally:
        if original_dispatch is None:
            os.environ.pop("DISPATCH_FILE", None)
        else:
            os.environ["DISPATCH_FILE"] = original_dispatch
        if original_paths is None:
            os.environ.pop("DISPATCH_PATHS", None)
        else:
            os.environ["DISPATCH_PATHS"] = original_paths
        shutil.rmtree(tmp, ignore_errors=True)


def _test_dispatch_paths_all_missing_falls_through() -> None:
    """Test: DISPATCH_PATHS all missing → fall through to cwd/upward (v1.1.0)."""
    # Set up repo with a normal todo/todo.md that should be found
    tmp = _setup_test_repo({"todo/todo.md": "# Root\n"})
    original_dispatch = os.environ.get("DISPATCH_FILE")
    original_paths = os.environ.get("DISPATCH_PATHS")
    try:
        os.environ.pop("DISPATCH_FILE", None)
        # All entries missing - should still find todo/todo.md via auto-search
        os.environ["DISPATCH_PATHS"] = "/tmp/does-not-exist-1.md,/tmp/does-not-exist-2.md"
        path = resolve_dispatch_file(tmp)
        assert path == tmp / "todo" / "todo.md", f"Got {path}"
    finally:
        if original_dispatch is None:
            os.environ.pop("DISPATCH_FILE", None)
        else:
            os.environ["DISPATCH_FILE"] = original_dispatch
        if original_paths is None:
            os.environ.pop("DISPATCH_PATHS", None)
        else:
            os.environ["DISPATCH_PATHS"] = original_paths
        shutil.rmtree(tmp, ignore_errors=True)


# ──────────────────────────────────────────────────────────
# v1.1.1 additions (1) - P3.3 find_git_root strict
# ──────────────────────────────────────────────────────────

def _test_find_git_root_strict() -> None:
    """v1.1.1: find_git_root fallback must reject .git files (only accept .git/ dirs).

    Creates a temp dir with a `.git` file (not directory) and confirms the
    function does NOT return that path. This prevents accidental false positives
    when a user mistakenly creates a `.git` file (e.g. `touch .git`).
    """
    tmpdir = Path(tempfile.mkdtemp(prefix="dispatch-test-strict-")).resolve()
    fake_git = tmpdir / ".git"
    fake_git.write_text("", encoding="utf-8")  # .git as FILE (not dir)
    try:
        # v1.1.0: would return tmpdir (since .exists() is True)
        # v1.1.1: must return None (is_dir() is False; no real .git/ above in /tmp)
        result = find_git_root(tmpdir)
        assert result is None, (
            f"find_git_root should return None for .git FILE, got {result}"
        )
        # Also verify is_dir() check on the fake .git
        assert not fake_git.is_dir(), "Test setup error: .git should be a file"
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)


# ──────────────────────────────────────────────────────────
# v1.2.0 additions - `ui` subcommand (todo_table + ui_server)
# ──────────────────────────────────────────────────────────

_UI_FIXTURE = (
    "---\nscope:\n  type: single-repo\n---\n\n"
    "# 派工單\n\n"
    "## 第一波\n\n"
    "| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |\n"
    "|----|------|------|------|------|----------|----------|\n"
    "| T-001 | ✅ 完成 | 文件 | 任務 A | 含 `a \\| b` 跳脫 | 0 | - |\n"
    "| T-002 | 待執行 | 實作 | 任務 B | 第一行<br>第二行 | 0 | - |\n"
    "| T-003 | 待執行 | 實作 | 任務 C | 反引號內 `x|y` 沒跳脫 | 0 | - |\n"
    "\n"
    "## 依賴表\n\n"
    "| 工單 | 依賴 |\n"
    "|------|------|\n"
    "| T-001 | — |\n"
    "\n"
    "```markdown\n"
    "| ID | 狀態 | 需求 | 說明 |\n"
    "|----|------|------|------|\n"
    "| T-999 | 待執行 | 範例 | 範例 |\n"
    "```\n"
    "\n"
    "## 第二波\n\n"
    "| ID | 狀態 | 需求 | 說明 | 類型 | 重試次數 | 暫停原因 | verify_method | verify_status | qa_status |\n"
    "|----|------|------|------|------|----------|----------|---------------|---------------|-----------|\n"
    "| MV-PROTO-011 | ⏸️ 暫停 | 任務 D | 說明 D | 實作 | 3 | 重試達上限 | manual | - | - |\n"
)


def _ui_row(lines: list, row_id: str) -> dict:
    for t in todo_table.parse_tables(lines):
        for r in t["rows"]:
            if r["id"] == row_id:
                return r
    raise AssertionError(f"row {row_id} not found")


def _test_ui_parse_tables() -> None:
    """Only dispatch tables are parsed; escapes, <br>, broken rows, suggestions."""
    tables = todo_table.parse_tables(todo_table.split_lines(_UI_FIXTURE))
    assert [t["heading"] for t in tables] == ["第一波", "第二波"], tables
    assert [len(t["header"]) for t in tables] == [7, 10]
    rows = {r["id"]: r for t in tables for r in t["rows"]}
    assert set(rows) == {"T-001", "T-002", "T-003", "MV-PROTO-011"}, set(rows)
    assert rows["T-001"]["cells"][4] == "含 `a | b` 跳脫", rows["T-001"]["cells"]
    assert rows["T-002"]["cells"][4] == "第一行\n第二行"
    assert rows["T-003"]["ok"] is False and len(rows["T-003"]["cells"]) == 8
    assert rows["T-002"]["suggest_id"] == "T-004", rows["T-002"]["suggest_id"]
    assert rows["MV-PROTO-011"]["suggest_id"] == "MV-PROTO-012"
    assert tables[0]["suggest_id"] == "T-004"


def _test_ui_requirement_alias() -> None:
    """「需求／規格」表格可顯示、編輯與新增，且原檔其他列不變。"""
    source = (
        "## 後續規劃工單\n\n"
        "| ID | 狀態 | 優先 | 需求／規格 | 依賴 | 工程人日 |\n"
        "|---|---|---|---|---|---|\n"
        "| T-010 | ✅ 完成 | P0 | [研究口徑](spec/T-010.md) | 無 | 1–2 |\n"
    )
    lines = todo_table.split_lines(source)
    tables = todo_table.parse_tables(lines)
    assert len(tables) == 1 and tables[0]["rows"][0]["id"] == "T-010"
    row = tables[0]["rows"][0]
    assert todo_table.edit_cell(lines, row["line"], row["raw"], "需求／規格", "新規格")
    assert "| 新規格 |" in lines[row["line"]]
    table = todo_table.parse_tables(lines)[0]
    idx = todo_table.insert_row(lines, table["sep_line"], table["sep_raw"],
                                {"ID": "T-011", "需求": "新增規格"})
    assert lines[idx] == "| T-011 | 待執行 | - | 新增規格 | - | - |\n"
    assert lines[-1].startswith("| T-010 |")


def _test_ui_edit_cell_surgical() -> None:
    """edit_cell touches only the target cell; round-trip restores exact bytes; CRLF kept."""
    for newline in ("\n", "\r\n"):
        original = _UI_FIXTURE.replace("\n", newline)
        lines = todo_table.split_lines(original)
        row = _ui_row(lines, "T-002")
        before = list(lines)
        assert todo_table.edit_cell(lines, row["line"], row["raw"], "需求", "新需求") is True
        changed = [k for k in range(len(lines)) if lines[k] != before[k]]
        assert changed == [row["line"]], changed
        assert lines[row["line"]] == f"| T-002 | 待執行 | 實作 | 新需求 | 第一行<br>第二行 | 0 | - |{newline}"

        row = _ui_row(lines, "T-001")
        assert todo_table.edit_cell(lines, row["line"], row["raw"], "說明", "x | y\nz") is True
        assert "| x \\| y<br>z |" in lines[row["line"]], lines[row["line"]]
        assert _ui_row(lines, "T-001")["cells"][4] == "x | y\nz"

        # 改回原值 → 逐位元組相同；值沒變 → 回傳 False
        row = _ui_row(lines, "T-001")
        todo_table.edit_cell(lines, row["line"], row["raw"], "說明", "含 `a | b` 跳脫")
        row = _ui_row(lines, "T-002")
        todo_table.edit_cell(lines, row["line"], row["raw"], "需求", "任務 B")
        assert "".join(lines) == original
        row = _ui_row(lines, "T-002")
        assert todo_table.edit_cell(lines, row["line"], row["raw"], "說明", "第一行\r\n第二行 ") is False


def _test_ui_edit_cell_rules() -> None:
    """Only 需求/說明 are editable; broken rows are read-only; 需求 cannot be blank."""
    lines = todo_table.split_lines(_UI_FIXTURE)
    cases = [("T-002", "狀態", "✅ 完成"), ("T-003", "需求", "x"), ("T-002", "需求", "  ")]
    for row_id, column, value in cases:
        row = _ui_row(lines, row_id)
        try:
            todo_table.edit_cell(lines, row["line"], row["raw"], column, value)
        except ValueError:
            continue
        raise AssertionError(f"{row_id}/{column} should be rejected")


def _test_ui_anchor_conflict() -> None:
    """Shifted rows are relocated by content; a row changed meanwhile raises ConflictError."""
    lines = todo_table.split_lines(_UI_FIXTURE)
    row = _ui_row(lines, "T-002")
    lines.insert(0, "<!-- 其他程式在上方加了一行 -->\n")
    assert todo_table.edit_cell(lines, row["line"], row["raw"], "需求", "位移後仍可改") is True
    assert "位移後仍可改" in lines[row["line"] + 1]

    stale = _ui_row(lines, "T-002")
    lines[stale["line"]] = lines[stale["line"]].replace("待執行", "✅ 完成")
    try:
        todo_table.edit_cell(lines, stale["line"], stale["raw"], "說明", "衝突")
    except todo_table.ConflictError:
        return
    raise AssertionError("expected ConflictError")


def _test_ui_insert_row() -> None:
    """insert_row: position, defaults per header, top-of-table, validation, no trailing newline."""
    lines = todo_table.split_lines(_UI_FIXTURE)
    row = _ui_row(lines, "T-002")
    idx = todo_table.insert_row(lines, row["line"], row["raw"],
                                {"ID": "T-004", "類型": "文件", "需求": "新任務", "說明": ""})
    assert idx == row["line"] + 1
    assert lines[idx] == "| T-004 | 待執行 | 文件 | 新任務 | - | 0 | - |\n", lines[idx]

    second = todo_table.parse_tables(lines)[1]
    idx = todo_table.insert_row(lines, second["sep_line"], second["sep_raw"],
                                {"ID": "MV-PROTO-012", "需求": "多行\n需求"})
    assert idx == second["sep_line"] + 1
    assert lines[idx] == "| MV-PROTO-012 | 待執行 | 多行<br>需求 | - | 實作 | 0 | - | - | - | - |\n", lines[idx]

    for fields in ({"ID": "T-001", "需求": "x"}, {"ID": "T-003", "需求": "x"},
                   {"ID": "T-0|9", "需求": "x"}, {"ID": "T-010", "需求": " "}, {"需求": "x"}):
        try:
            todo_table.insert_row(lines, row["line"], row["raw"], fields)
        except ValueError:
            continue
        raise AssertionError(f"should reject {fields}")

    lines = todo_table.split_lines(_UI_FIXTURE.rstrip("\n"))
    last = _ui_row(lines, "MV-PROTO-011")
    idx = todo_table.insert_row(lines, last["line"], last["raw"], {"ID": "MV-PROTO-012", "需求": "x"})
    assert lines[idx - 1].endswith("|\n") and lines[idx].endswith("|"), lines[idx - 1:]


def _test_ui_save_keeps_symlink() -> None:
    """save_lines writes through a symlinked todo.md instead of replacing the link."""
    tmp = _setup_test_repo({"real/todo.md": _UI_FIXTURE})
    link = tmp / "todo" / "todo.md"
    link.parent.mkdir(parents=True)
    link.symlink_to(tmp / "real" / "todo.md")
    try:
        lines = todo_table.load_lines(link)
        row = _ui_row(lines, "T-002")
        todo_table.edit_cell(lines, row["line"], row["raw"], "需求", "經由 symlink")
        todo_table.save_lines(link, lines)
        assert link.is_symlink(), "symlink was replaced by a regular file"
        assert "| 經由 symlink |" in (tmp / "real" / "todo.md").read_text(encoding="utf-8")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_ui_server() -> None:
    """ui_server: token + Host check, GET page/data, POST cell/insert, 409 conflict, 400."""
    import http.client
    import json
    import threading

    tmp = _setup_test_repo({"todo/todo.md": _UI_FIXTURE})
    path = tmp / "todo" / "todo.md"
    server = ui_server.make_server({"default": path})
    threading.Thread(target=server.serve_forever, daemon=True).start()
    port = server.server_address[1]
    token = server.token

    def call(method, url, body=None, headers=None):
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        hdrs = {"X-Token": token, "Content-Type": "application/json"}
        hdrs.update(headers or {})
        conn.request(method, url, json.dumps(body) if body is not None else None, hdrs)
        res = conn.getresponse()
        data = res.read()
        conn.close()
        return res.status, data

    try:
        assert call("GET", "/api/todo", headers={"X-Token": "wrong"})[0] == 403
        assert call("GET", "/api/todo", headers={"Host": f"evil.example:{port}"})[0] == 403
        assert call("POST", "/api/cell", {}, headers={"X-Token": ""})[0] == 403
        status, page = call("GET", f"/?t={token}")
        assert status == 200 and b"<html" in page
        status, data = call("GET", "/api/todo")
        assert status == 200
        row = json.loads(data)["repos"][0]["tables"][0]["rows"][1]
        assert row["id"] == "T-002"

        status, _ = call("POST", "/api/cell", {"line": row["line"], "raw": row["raw"], "column": "需求", "value": "伺服器改的"})
        assert status == 200
        assert "| T-002 | 待執行 | 實作 | 伺服器改的 |" in path.read_text(encoding="utf-8")

        status, _ = call("POST", "/api/cell", {"line": row["line"], "raw": row["raw"], "column": "說明", "value": "舊錨點"})
        assert status == 409, status
        status, _ = call("POST", "/api/cell", {"line": row["line"], "raw": "x", "column": "狀態", "value": "x"})
        assert status in (400, 409), status
        status, _ = call("POST", "/api/cell", {"line": "not-a-number"})
        assert status == 400, status

        tables = json.loads(call("GET", "/api/todo")[1])["repos"][0]["tables"]
        top = tables[0]
        status, data = call("POST", "/api/insert", {"line": top["sep_line"], "raw": top["sep_raw"], "fields": {"ID": "T-000", "需求": "最上方"}})
        assert status == 200
        assert json.loads(data)["repos"][0]["tables"][0]["rows"][0]["id"] == "T-000"

        # 寫檔失敗要回 500 + 訊息，不能直接斷線（前端會誤報成連不到伺服器）
        row = json.loads(call("GET", "/api/todo")[1])["repos"][0]["tables"][0]["rows"][1]
        path.parent.chmod(0o555)
        try:
            status, data = call("POST", "/api/cell", {"line": row["line"], "raw": row["raw"], "column": "需求", "value": "寫不進去"})
        finally:
            path.parent.chmod(0o755)
        assert status == 500 and "失敗" in json.loads(data)["error"], (status, data)
    finally:
        server.shutdown()
        server.server_close()
        shutil.rmtree(tmp, ignore_errors=True)


# ──────────────────────────────────────────────────────────
# v1.3.0 tests (workspace.yaml / multi-repo ui)
# ──────────────────────────────────────────────────────────

_WS_YAML = """repos:
  - name: alpha
    path: alpha
  - name: beta
    path: ./beta
    todo: todo/tasks.md
"""


def _test_workspace_parse() -> None:
    """workspace.yaml: schema、~ 展開、相對路徑以檔案所在目錄為基準、預設 todo 路徑。"""
    tmp = _setup_test_repo({})
    try:
        ws_file = tmp / "workspace.yaml"
        ws_file.write_text(_WS_YAML, encoding="utf-8")
        ws = workspace.load_workspace(ws_file)
        assert [r["name"] for r in ws["repos"]] == ["alpha", "beta"], ws

        home = tmp / "home"
        home.mkdir()
        ws2_file = tmp / "home-ws.yaml"
        ws2_file.write_text("repos:\n  - name: tilde\n    path: ~/proj\n", encoding="utf-8")
        ws2 = workspace.load_workspace(ws2_file)
        repos = workspace.expand_repos(ws2_file, ws2, home=home)
        assert repos[0]["path"] == str(home / "proj"), repos[0]

        repos = workspace.expand_repos(ws_file, ws)
        assert repos[0]["path"] == str(tmp / "alpha"), repos[0]
        assert repos[0]["file"] == str(tmp / "alpha" / "todo" / "todo.md"), repos[0]
        assert repos[1]["file"] == str(tmp / "beta" / "todo" / "tasks.md"), repos[1]
        assert repos[0]["exists"] is False
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_workspace_invalid() -> None:
    """workspace.yaml: 缺檔、YAML 語法錯、缺 repos、缺 name/path、name 重複都要明確失敗。"""
    tmp = _setup_test_repo({})
    try:
        try:
            workspace.load_workspace(tmp / "nope.yaml")
            raise AssertionError("missing file should raise")
        except FileNotFoundError:
            pass

        cases = [
            "repos: [\n",                                    # YAML 語法錯
            "other: 1\n",                                    # 缺 repos
            "repos: {}\n",                                   # repos 不是 list
            "repos:\n  - path: a\n",                         # 缺 name
            "repos:\n  - name: a\n",                         # 缺 path
            "repos:\n  - name: a\n    path: x\n  - name: a\n    path: y\n",  # name 重複
        ]
        for i, content in enumerate(cases):
            f = tmp / f"bad{i}.yaml"
            f.write_text(content, encoding="utf-8")
            try:
                workspace.load_workspace(f)
            except ValueError:
                continue
            raise AssertionError(f"should reject: {content!r}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_workspace_resolve_priority() -> None:
    """workspace 檔優先序：WORKSPACE_CONFIG > ~/.claude/workspace.yaml > cwd。"""
    tmp = _setup_test_repo({"workspace.yaml": "repos: []\n"})
    home = tmp / "home"
    (home / ".claude").mkdir(parents=True)
    home_ws = home / ".claude" / "workspace.yaml"
    home_ws.write_text("repos: []\n", encoding="utf-8")
    env_ws = tmp / "env-workspace.yaml"
    env_ws.write_text("repos: []\n", encoding="utf-8")

    original = os.environ.get("WORKSPACE_CONFIG")
    try:
        os.environ["WORKSPACE_CONFIG"] = str(env_ws)
        assert workspace.resolve_workspace_path(tmp, home) == env_ws

        # env 指到不存在的檔 → 明確失敗，不靜默往下降
        os.environ["WORKSPACE_CONFIG"] = str(tmp / "nope.yaml")
        try:
            workspace.resolve_workspace_path(tmp, home)
            raise AssertionError("missing WORKSPACE_CONFIG should raise")
        except FileNotFoundError:
            pass

        os.environ.pop("WORKSPACE_CONFIG", None)
        assert workspace.resolve_workspace_path(tmp, home) == home_ws

        # home 沒有、cwd 有 → 用 cwd 的
        empty_home = tmp / "empty-home"
        empty_home.mkdir()
        assert workspace.resolve_workspace_path(tmp, empty_home) == tmp / "workspace.yaml"

        # 都沒有 → None
        os.environ.pop("WORKSPACE_CONFIG", None)
        no_ws = _setup_test_repo({})
        try:
            empty2 = no_ws / "home"
            empty2.mkdir()
            assert workspace.resolve_workspace_path(no_ws, empty2) is None
        finally:
            shutil.rmtree(no_ws, ignore_errors=True)
    finally:
        if original is None:
            os.environ.pop("WORKSPACE_CONFIG", None)
        else:
            os.environ["WORKSPACE_CONFIG"] = original
        shutil.rmtree(tmp, ignore_errors=True)


def _test_workspace_snapshot_multi_repo() -> None:
    """多 repo snapshot：每個 repo 各自的表格；沒有派工單檔的 repo exists=False。"""
    tmp = _setup_test_repo({
        "alpha/todo/todo.md": _UI_FIXTURE,
        "beta/.gitkeep": "",
    })
    try:
        ws_file = tmp / "workspace.yaml"
        ws_file.write_text(
            "repos:\n  - name: alpha\n    path: alpha\n  - name: beta\n    path: beta\n",
            encoding="utf-8",
        )
        ws = workspace.load_workspace(ws_file)
        repos = workspace.expand_repos(ws_file, ws)
        snap = workspace.workspace_snapshot(repos)
        assert [r["name"] for r in snap["repos"]] == ["alpha", "beta"], snap
        assert snap["repos"][0]["exists"] is True
        assert snap["repos"][1]["exists"] is False
        assert snap["repos"][0]["tables"][0]["rows"][1]["id"] == "T-002"
        assert snap["repos"][1]["tables"] == []
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_ui_server_multi_repo() -> None:
    """多 repo 伺服器：寫入只影響指定的 repo；缺 repo 或未知 repo 回 400。"""
    import http.client
    import json
    import threading

    tmp = _setup_test_repo({
        "alpha/todo/todo.md": _UI_FIXTURE,
        "beta/todo/todo.md": _UI_FIXTURE,
    })
    a = tmp / "alpha" / "todo" / "todo.md"
    b = tmp / "beta" / "todo" / "todo.md"
    server = ui_server.make_server({"alpha": a, "beta": b})
    threading.Thread(target=server.serve_forever, daemon=True).start()
    port = server.server_address[1]
    token = server.token

    def call(method, url, body=None, headers=None):
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        hdrs = {"X-Token": token, "Content-Type": "application/json"}
        hdrs.update(headers or {})
        conn.request(method, url, json.dumps(body) if body is not None else None, hdrs)
        res = conn.getresponse()
        data = res.read()
        conn.close()
        return res.status, data

    try:
        status, data = call("GET", "/api/todo")
        assert status == 200
        snap = json.loads(data)
        assert [r["name"] for r in snap["repos"]] == ["alpha", "beta"], snap
        alpha = snap["repos"][0]
        row = alpha["tables"][0]["rows"][1]
        assert row["id"] == "T-002"

        # 寫 alpha → beta 檔案零變動
        status, _ = call("POST", "/api/cell", {
            "repo": "alpha", "line": row["line"], "raw": row["raw"],
            "column": "需求", "value": "只改 alpha",
        })
        assert status == 200, status
        assert "| 只改 alpha |" in a.read_text(encoding="utf-8")
        assert b.read_text(encoding="utf-8") == _UI_FIXTURE, "beta 檔案不該被動到"

        # 缺 repo（多檔時）→ 400；未知 repo → 400
        assert call("POST", "/api/cell", {
            "line": row["line"], "raw": row["raw"], "column": "需求", "value": "x",
        })[0] == 400
        assert call("POST", "/api/cell", {
            "repo": "gamma", "line": row["line"], "raw": row["raw"],
            "column": "需求", "value": "x",
        })[0] == 400

        # 插入工單到 beta → 只動 beta
        snap = json.loads(call("GET", "/api/todo")[1])
        beta = snap["repos"][1]
        top = beta["tables"][0]
        status, data = call("POST", "/api/insert", {
            "repo": "beta", "line": top["sep_line"], "raw": top["sep_raw"],
            "fields": {"ID": "B-001", "需求": "beta 的新工單"},
        })
        assert status == 200, status
        assert "| B-001 |" in b.read_text(encoding="utf-8")
        assert "B-001" not in a.read_text(encoding="utf-8")
    finally:
        server.shutdown()
        server.server_close()
        shutil.rmtree(tmp, ignore_errors=True)


def _test_services_output() -> None:
    """services 子指令：一般格式、--json、缺 workspace 時的錯誤訊息與退出碼。"""
    import argparse
    import contextlib
    import io

    from . import cli
    tmp = _setup_test_repo({
        "alpha/todo/todo.md": _UI_FIXTURE,
        "beta/.gitkeep": "",
    })
    try:
        ws_file = tmp / "workspace.yaml"
        ws_file.write_text(
            "repos:\n  - name: alpha\n    path: alpha\n  - name: beta\n    path: beta\n",
            encoding="utf-8",
        )
        args = argparse.Namespace(workspace_file=str(ws_file), json=False)
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = cli.cmd_services(args)
        text = out.getvalue()
        assert code == 0, (code, err.getvalue())
        assert "工作區：" in text and str(ws_file) in text, text
        assert "alpha" in text and "beta" in text, text
        assert "工單數：3" in text, text          # T-001 / T-002 / MV-PROTO-011（T-003 欄位數不符不算）
        assert "（無）" in text, text              # beta 沒有派工單檔

        args.json = True
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = cli.cmd_services(args)
        data = json.loads(out.getvalue())
        assert code == 0
        assert [r["name"] for r in data["repos"]] == ["alpha", "beta"], data
        assert data["repos"][0]["task_count"] == 3, data
        assert data["repos"][1]["exists"] is False, data
        assert data["repos"][0]["status_counts"].get("待執行") == 1, data

        # 缺 workspace 檔 → 明確錯誤訊息 + 退出碼 1
        args = argparse.Namespace(workspace_file=str(tmp / "nope.yaml"), json=False)
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = cli.cmd_services(args)
        assert code == 1, code
        assert "不存在" in err.getvalue(), err.getvalue()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_info_workspace() -> None:
    """info 的 workspace 欄位與 scope --shell 的 WORKSPACE_* 輸出。"""
    import argparse
    import contextlib
    import io

    from . import cli
    tmp = _setup_test_repo({
        "todo/todo.md": _UI_FIXTURE,
        "alpha/todo/todo.md": _UI_FIXTURE,
    })
    home = tmp / "home"
    (home / ".claude").mkdir(parents=True)
    (home / ".claude" / "workspace.yaml").write_text(
        f"repos:\n  - name: alpha\n    path: {tmp / 'alpha'}\n", encoding="utf-8",
    )
    try:
        info = gather_info(tmp, home=home)
        ws = info["workspace"]
        assert ws["file"] == str(home / ".claude" / "workspace.yaml"), ws
        assert len(ws["repos"]) == 1, ws
        assert ws["repos"][0]["name"] == "alpha", ws
        assert ws["repos"][0]["task_count"] == 3, ws
        assert ws["error"] is None, ws

        # 空 home → 沒有 workspace，但 info 不該因此失敗
        empty_home = tmp / "empty-home"
        empty_home.mkdir()
        info2 = gather_info(tmp, home=empty_home)
        assert info2["workspace"]["file"] is None, info2["workspace"]
        assert info2["workspace"]["repos"] == [], info2["workspace"]

        # scope --shell 也要帶出 workspace 資訊
        args = argparse.Namespace(cwd=str(tmp), shell=True, verbose=False)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = cli.cmd_scope(args)
        shell_out = out.getvalue()
        assert code == 0, shell_out
        assert "WORKSPACE_FILE=" in shell_out, shell_out
        assert "WORKSPACE_REPOS=" in shell_out, shell_out
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_workspace_bad_repo_isolated() -> None:
    """某個 repo 的檔案壞掉時：其他 repo 照常可用，寫入成功不該回 500。"""
    import http.client
    import threading

    tmp = _setup_test_repo({"alpha/todo/todo.md": _UI_FIXTURE})
    beta_dir = tmp / "beta" / "todo"
    beta_dir.mkdir(parents=True)
    beta_file = beta_dir / "todo.md"
    beta_file.write_bytes(b"| ID | \xff\xfe bad utf8 |\n")   # 非法 UTF-8
    alpha_file = tmp / "alpha" / "todo" / "todo.md"
    try:
        server = ui_server.make_server({"alpha": alpha_file, "beta": beta_file})
        threading.Thread(target=server.serve_forever, daemon=True).start()
        port = server.server_address[1]
        token = server.token

        def call(method, url, body=None):
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
            hdrs = {"X-Token": token, "Content-Type": "application/json"}
            conn.request(method, url, json.dumps(body) if body is not None else None, hdrs)
            res = conn.getresponse()
            data = res.read()
            conn.close()
            return res.status, data

        # 整個 workspace 不該被一個壞 repo 拖垮
        status, data = call("GET", "/api/todo")
        assert status == 200, (status, data)
        snap = json.loads(data)
        assert snap["repos"][0]["tables"], snap          # alpha 正常
        assert snap["repos"][1]["error"], snap           # beta 標記錯誤
        assert snap["repos"][1]["tables"] == [], snap

        # 寫 alpha 成功 → 200（不是 500），且檔案真的改了
        row = snap["repos"][0]["tables"][0]["rows"][1]
        status, data = call("POST", "/api/cell", {
            "repo": "alpha", "line": row["line"], "raw": row["raw"],
            "column": "需求", "value": "壞 repo 不影響我",
        })
        assert status == 200, (status, data)
        assert "| 壞 repo 不影響我 |" in alpha_file.read_text(encoding="utf-8")
    finally:
        server.shutdown()
        server.server_close()
        shutil.rmtree(tmp, ignore_errors=True)


def _test_workspace_todo_containment() -> None:
    """todo 欄不可為絕對路徑、不可走出 repo 目錄。"""
    tmp = _setup_test_repo({})
    try:
        for bad in ("/etc/passwd", "../../etc/hosts", "../outside.md"):
            f = tmp / "ws.yaml"
            f.write_text(
                f"repos:\n  - name: a\n    path: alpha\n    todo: {bad}\n", encoding="utf-8",
            )
            ws = workspace.load_workspace(f)
            try:
                workspace.expand_repos(f, ws)
            except ValueError:
                continue
            raise AssertionError(f"should reject todo={bad}")
        # 正常的相對路徑要過
        f = tmp / "ok.yaml"
        f.write_text("repos:\n  - name: a\n    path: alpha\n    todo: todo/todo.md\n",
                     encoding="utf-8")
        repos = workspace.expand_repos(f, workspace.load_workspace(f))
        assert repos[0]["file"].endswith("alpha/todo/todo.md"), repos[0]
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _test_workspace_path_missing() -> None:
    """repo 的 path 不存在（例如從別台主機複製來）要跟「無派工單」分開標示。"""
    import argparse
    import contextlib
    import io

    from . import cli
    tmp = _setup_test_repo({
        "alpha/todo/todo.md": _UI_FIXTURE,
        "beta/.gitkeep": "",
    })
    try:
        ws_file = tmp / "workspace.yaml"
        ws_file.write_text(
            "repos:\n  - name: alpha\n    path: alpha\n  - name: beta\n    path: beta\n"
            "  - name: gamma\n    path: /nonexistent/other-host/gamma\n",
            encoding="utf-8",
        )
        repos = workspace.expand_repos(ws_file, workspace.load_workspace(ws_file))

        summary = workspace.repo_summary(repos)
        assert [r["path_exists"] for r in summary] == [True, True, False], summary
        assert [r["exists"] for r in summary] == [True, False, False], summary

        snap = workspace.workspace_snapshot(repos)
        assert [r["path_exists"] for r in snap["repos"]] == [True, True, False], snap

        args = argparse.Namespace(workspace_file=str(ws_file), json=False)
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = cli.cmd_services(args)
        text = out.getvalue()
        assert code == 0, (code, err.getvalue())    # 外接硬碟沒掛載是正常狀態，列表不該失敗
        assert "/nonexistent/other-host/gamma（不存在）" in text, text
        assert "gamma/todo/todo.md" not in text, text  # 路徑不存在就不印派工單那一行
        assert "beta/todo/todo.md（無）" in text, text  # 路徑在、沒派工單的照舊
        assert "1 個 repo 的路徑在這台主機上不存在" in text, text

        args.json = True
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            cli.cmd_services(args)
        data = json.loads(out.getvalue())
        assert [r["path_exists"] for r in data["repos"]] == [True, True, False], data

        # 全部路徑都在時不印提示
        ok_file = tmp / "ok.yaml"
        ok_file.write_text("repos:\n  - name: alpha\n    path: alpha\n", encoding="utf-8")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            cli.cmd_services(argparse.Namespace(workspace_file=str(ok_file), json=False))
        assert "不存在" not in out.getvalue(), out.getvalue()
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


# ──────────────────────────────────────────────────────────
# Test registry & runner
# ──────────────────────────────────────────────────────────

TESTS = [
    # (name, test_fn)
    ("Single repo (backward compat)", _test_single_repo),
    ("Monorepo multi-service", _test_monorepo),
    ("Env var override", _test_env_override),
    ("Env var points to missing file", _test_env_override_missing),
    ("No dispatch file anywhere", _test_not_found),
    ("Frontmatter parsing (valid)", _test_frontmatter),
    ("Frontmatter missing (empty dict)", _test_frontmatter_missing),
    ("Frontmatter invalid (ValueError)", _test_frontmatter_invalid),
    ("Info aggregation with env+frontmatter", _test_info_aggregation),
    # P2 additions
    ("Scope merge: frontmatter wins (P2)", _test_scope_merge_with_frontmatter),
    ("Scope merge: path fallback (P2)", _test_scope_merge_without_frontmatter),
    ("Scope merge: partial frontmatter (P2)", _test_scope_merge_partial_frontmatter),
    ("Scope subcommand output (P2)", _test_scope_subcommand),
    # v1.0.1 additions (real upgrade test fixes)
    ("Sub-dispatch in todo/ (v1.0.1)", _test_subdispatch_in_todo),
    ("git_root from path.parent (v1.0.1)", _test_git_root_from_path),
    # v1.1.0 additions (P3.2 DISPATCH_PATHS)
    ("DISPATCH_PATHS first match wins (v1.1.0)", _test_dispatch_paths_first_match),
    ("DISPATCH_PATHS accepts dir entries (v1.1.0)", _test_dispatch_paths_dir_entry),
    ("DISPATCH_PATHS all missing → fallback (v1.1.0)", _test_dispatch_paths_all_missing_falls_through),
    # v1.1.1 additions (P3.3 find_git_root strict)
    ("find_git_root strict (rejects .git file) (v1.1.1)", _test_find_git_root_strict),
    # v1.2.0 additions (ui subcommand)
    ("ui: parse dispatch tables only (v1.2.0)", _test_ui_parse_tables),
    ("ui: requirement alias table", _test_ui_requirement_alias),
    ("ui: edit_cell is surgical, CRLF kept (v1.2.0)", _test_ui_edit_cell_surgical),
    ("ui: edit_cell rejects non-editable (v1.2.0)", _test_ui_edit_cell_rules),
    ("ui: anchor relocate / conflict (v1.2.0)", _test_ui_anchor_conflict),
    ("ui: insert_row format & validation (v1.2.0)", _test_ui_insert_row),
    ("ui: save keeps symlinked todo.md (v1.2.0)", _test_ui_save_keeps_symlink),
    ("ui: server token/Host/API/409/500 (v1.2.0)", _test_ui_server),
    # v1.3.0 additions (workspace.yaml / multi-repo)
    ("workspace: yaml parse + path expansion (v1.3.0)", _test_workspace_parse),
    ("workspace: invalid yaml rejected (v1.3.0)", _test_workspace_invalid),
    ("workspace: resolve priority (v1.3.0)", _test_workspace_resolve_priority),
    ("workspace: multi-repo snapshot (v1.3.0)", _test_workspace_snapshot_multi_repo),
    ("ui: server multi-repo write isolation (v1.3.0)", _test_ui_server_multi_repo),
    ("services: output format / --json / error (v1.3.0)", _test_services_output),
    ("info: workspace field + scope --shell (v1.3.0)", _test_info_workspace),
    ("workspace: broken repo does not break others (v1.3.0)", _test_workspace_bad_repo_isolated),
    ("workspace: todo stays inside repo dir (v1.3.0)", _test_workspace_todo_containment),
    # v1.3.1 additions (workspace path diagnostics)
    ("workspace: missing repo path flagged (v1.3.1)", _test_workspace_path_missing),
]


def run_all_tests() -> tuple[int, int]:
    """Run all registered tests. Returns (passed, failed)."""
    print("Running dispatch-tools.py self-tests...\n")
    passed = 0
    failed = 0
    for name, test_fn in TESTS:
        try:
            test_fn()
            print(f"  ✅ {name}")
            passed += 1
        except AssertionError as e:
            print(f"  ❌ {name}: {e}")
            failed += 1
        except Exception as e:
            print(f"  💥 {name}: {type(e).__name__}: {e}")
            failed += 1

    print(f"\nResults: {passed} passed, {failed} failed")
    return passed, failed
