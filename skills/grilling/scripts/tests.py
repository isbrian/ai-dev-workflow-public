"""tests - grill-tools.py 自我測試

測試函式：
- parse_session: 解析對話文字
- get_next_id: 取得下一個 ID
- append_task: 寫入派工單
- create_spec: 建立規格書
- detect_split: 偵測任務拆分
"""

import importlib.util
import os
import shutil
import sys
import tempfile
from pathlib import Path


# Load grill_tools dynamically (hyphenated filename)
def _load_grill_tools():
    module_path = Path(__file__).parent / "grill-tools.py"
    spec = importlib.util.spec_from_file_location("grill_tools", module_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


grill_tools = _load_grill_tools()
parse_session = grill_tools.parse_session
get_next_id = grill_tools.get_next_id
append_task = grill_tools.append_task
create_spec = grill_tools.create_spec
detect_split = grill_tools.detect_split


# ──────────────────────────────────────────────────────────
# Test scaffolding
# ──────────────────────────────────────────────────────────

def _setup_test_env(structure: dict[str, str]) -> Path:
    """Create a temp dir with the given structure. Returns resolved tmpdir Path."""
    tmpdir = Path(tempfile.mkdtemp(prefix="grill-test-")).resolve()
    for rel_path, content in structure.items():
        full = tmpdir / rel_path
        full.parent.mkdir(parents=True, exist_ok=True)
        full.write_text(content, encoding="utf-8")
    return tmpdir


def _teardown_test_env(tmpdir: Path) -> None:
    """Remove temp dir."""
    shutil.rmtree(tmpdir, ignore_errors=True)


def _run_with_tmpdir(test_func, tmpdir: Path):
    """Run a test that needs tmpdir, with proper cwd isolation."""
    original_cwd = os.getcwd()
    try:
        os.chdir(tmpdir)
        test_func(tmpdir)
    finally:
        os.chdir(original_cwd)


# ──────────────────────────────────────────────────────────
# Tests: parse_session
# ──────────────────────────────────────────────────────────

def _test_parse_session_basic():
    """基本解析：從對話文字正確取出 name, direction, criteria"""
    result = parse_session("要做電子報系統，需要多語言支援，用Node.js實作，必須能定時發送")
    assert result["name"] == "電子報系統", f"Expected '電子報系統', got {result['name']}"
    assert "Node.js" in result["direction"], f"Expected direction to contain 'Node.js', got {result['direction']}"
    assert any("定時發送" in c for c in result["criteria"]), f"Expected criteria to contain '定時發送', got {result['criteria']}"
    print("  ✅ parse_session: 基本解析")


def _test_parse_session_empty():
    """空輸入回傳正確結構"""
    result = parse_session("")
    assert result["name"] is None
    assert result["background"] is None
    assert result["direction"] is None
    assert result["criteria"] == []
    assert result["confidence"] == 0.0
    print("  ✅ parse_session: 空輸入")


def _test_parse_session_confidence():
    """信心指數計算"""
    result = parse_session("要做登入系統")
    # name 會抓到「登入系統」，confidence 會有 name → 0.3
    assert result["name"] == "登入系統", f"Expected '登入系統', got {result['name']}"
    assert result["confidence"] == 0.3, f"Expected 0.3, got {result['confidence']}"

    result2 = parse_session("要做登入系統，因為忘了密碼，用JWT實作，必須能记住登入狀態")
    assert result2["name"] == "登入系統"
    assert result2["confidence"] > 0.3, f"Expected > 0.3, got {result2['confidence']}"
    print("  ✅ parse_session: 信心指數")


# ──────────────────────────────────────────────────────────
# Tests: get_next_id
# ──────────────────────────────────────────────────────────

def _test_get_next_id_new_file(tmpdir: Path):
    """新檔案應該回傳 T-001"""
    dispatch_file = tmpdir / "todo" / "todo.md"
    dispatch_file.parent.mkdir(parents=True)
    dispatch_file.write_text("# 派工單\n\n| ID | 狀態 | 需求 |\n|---|---|---|\n", encoding="utf-8")
    _run_with_tmpdir(lambda d: _assert_get_next_id("T-001"), tmpdir)


def _test_get_next_id_existing(tmpdir: Path):
    """現有 T-003 應該回傳 T-004"""
    dispatch_file = tmpdir / "todo" / "todo.md"
    dispatch_file.parent.mkdir(parents=True)
    dispatch_file.write_text(
        "# 派工單\n\n| ID | 狀態 | 需求 |\n|---|---|---|\n| T-001 | 完成 | 任務A |\n| T-002 | 完成 | 任務B |\n| T-003 | 待執行 | 任務C |\n",
        encoding="utf-8"
    )
    _run_with_tmpdir(lambda d: _assert_get_next_id("T-004"), tmpdir)


def _assert_get_next_id(expected: str):
    # Assumes cwd is already set to tmpdir by _run_with_tmpdir
    result = get_next_id()
    assert result == expected, f"Expected '{expected}', got {result}"
    print(f"  ✅ get_next_id: {expected}")


# ──────────────────────────────────────────────────────────
# Tests: append_task
# ──────────────────────────────────────────────────────────

def _test_append_task_basic(tmpdir: Path):
    """基本寫入"""
    dispatch_file = tmpdir / "todo" / "todo.md"
    dispatch_file.parent.mkdir(parents=True)
    dispatch_file.write_text("# 派工單\n\n| ID | 狀態 | 需求 |\n|---|---|---|\n", encoding="utf-8")

    original_cwd = os.getcwd()
    try:
        os.chdir(tmpdir)
        result = append_task(task_id="T-001", name="電子報系統")
        assert result["success"] is True, f"Expected success, got {result}"
        assert "T-001" in result["line"]
        assert "電子報系統" in result["line"]
        print("  ✅ append_task: 基本寫入")
    finally:
        os.chdir(original_cwd)


def _test_append_task_with_started_at(tmpdir: Path):
    """寫入含 started_at"""
    dispatch_file = tmpdir / "todo" / "todo.md"
    dispatch_file.parent.mkdir(parents=True)
    dispatch_file.write_text("# 派工單\n\n| ID | 狀態 | 需求 |\n|---|---|---|\n", encoding="utf-8")

    original_cwd = os.getcwd()
    try:
        os.chdir(tmpdir)
        result = append_task(task_id="T-001", name="電子報系統", started_at="2026-08-21_1430")
        assert result["success"] is True, f"Expected success, got {result}"
        assert "2026-08-21_1430" in result["line"]
        print("  ✅ append_task: 含 started_at")
    finally:
        os.chdir(original_cwd)


def _test_append_task_started_at_invalid():
    """started_at 格式錯誤應被拒絕"""
    # This test doesn't need tmpdir
    result = append_task(task_id="T-001", name="電子報系統", started_at="wrong-format")
    assert result["success"] is False, "Expected failure for invalid format"
    assert "格式錯誤" in result["message"]
    print("  ✅ append_task: started_at 格式錯誤被拒絕")


# ──────────────────────────────────────────────────────────
# Tests: create_spec
# ──────────────────────────────────────────────────────────

def _test_create_spec_full(tmpdir: Path):
    """建立完整模板"""
    # 先建立 todo.md（find_dispatch_file 需要）
    dispatch_file = tmpdir / "todo" / "todo.md"
    dispatch_file.parent.mkdir(parents=True)
    dispatch_file.write_text("# 派工單\n\n| ID | 狀態 | 需求 |\n|---|---|---|\n", encoding="utf-8")

    original_cwd = os.getcwd()
    try:
        os.chdir(tmpdir)
        result = create_spec(
            name="電子報系統",
            template="full",
            background="需要定時發送電子報",
            direction="用Node.js + Express",
            criteria="必須能定時發送,必須能追蹤開信率"
        )
        assert result["success"] is True, f"Expected success, got {result}"
        assert Path(result["path"]).exists(), f"File should exist: {result['path']}"
        content = Path(result["path"]).read_text(encoding="utf-8")
        assert "# 電子報系統" in content
        assert "背景與目的" in content
        assert "驗收標準" in content
        print("  ✅ create_spec: 完整模板")
    finally:
        os.chdir(original_cwd)


def _test_create_spec_troubleshooting(tmpdir: Path):
    """建立排查模板"""
    dispatch_file = tmpdir / "todo" / "todo.md"
    dispatch_file.parent.mkdir(parents=True)
    dispatch_file.write_text("# 派工單\n\n| ID | 狀態 | 需求 |\n|---|---|---|\n", encoding="utf-8")

    original_cwd = os.getcwd()
    try:
        os.chdir(tmpdir)
        result = create_spec(
            name="電子報系統",
            template="troubleshooting"
        )
        assert result["success"] is True, f"Expected success, got {result}"
        content = Path(result["path"]).read_text(encoding="utf-8")
        assert "待執行（資訊不足）" in content
        assert "排查問題" in content
        print("  ✅ create_spec: 排查模板")
    finally:
        os.chdir(original_cwd)


# ──────────────────────────────────────────────────────────
# Tests: detect_split
# ──────────────────────────────────────────────────────────

def _test_detect_split_has_split():
    """偵測到拆分"""
    result = detect_split("要做電子報系統，另外還有會員系統需要獨立的API")
    assert result["has_split"] is True, f"Expected True, got {result['has_split']}"
    assert len(result["reasons"]) > 0, "Should have reasons"
    print("  ✅ detect_split: 偵測到拆分")


def _test_detect_split_no_split():
    """無拆分"""
    result = detect_split("要做電子報系統，用Node.js實作")
    assert result["has_split"] is False, f"Expected False, got {result['has_split']}"
    print("  ✅ detect_split: 無拆分")


def _test_detect_split_priority():
    """優先權差異"""
    result = detect_split("要做電子報系統，P0，先做P0再做P2的儀表板")
    assert result["has_split"] is True
    assert "優先權差異" in result["reasons"]
    print("  ✅ detect_split: 優先權差異")


# ──────────────────────────────────────────────────────────
# Test registry and runner
# ──────────────────────────────────────────────────────────

# Each test is a tuple: (test_function, needs_tmpdir)
TEST_CASES = [
    # parse_session tests (no tmpdir needed)
    (_test_parse_session_basic, False, None),
    (_test_parse_session_empty, False, None),
    (_test_parse_session_confidence, False, None),
    # get_next_id tests
    (_test_get_next_id_new_file, True, None),
    (_test_get_next_id_existing, True, None),
    # append_task tests
    (_test_append_task_basic, True, None),
    (_test_append_task_with_started_at, True, None),
    (_test_append_task_started_at_invalid, False, None),
    # create_spec tests
    (_test_create_spec_full, True, None),
    (_test_create_spec_troubleshooting, True, None),
    # detect_split tests
    (_test_detect_split_has_split, False, None),
    (_test_detect_split_no_split, False, None),
    (_test_detect_split_priority, False, None),
]


def run_all_tests() -> tuple[int, int]:
    """執行所有測試，回傳 (passed, failed)"""
    passed = 0
    failed = 0

    print("\n" + "=" * 50)
    print("grill-tools.py 自我測試")
    print("=" * 50)

    for test_func, needs_tmpdir, _ in TEST_CASES:
        try:
            if needs_tmpdir:
                tmpdir = _setup_test_env({})
                try:
                    _run_with_tmpdir(test_func, tmpdir)
                finally:
                    _teardown_test_env(tmpdir)
            else:
                test_func()
            passed += 1
        except AssertionError as e:
            print(f"  ❌ {test_func.__name__}: {e}")
            failed += 1
        except Exception as e:
            print(f"  ❌ {test_func.__name__}: {e}")
            failed += 1

    print("\n" + "=" * 50)
    print(f"結果：{passed} passed, {failed} failed")
    print("=" * 50 + "\n")

    return passed, failed


if __name__ == "__main__":
    passed, failed = run_all_tests()
    sys.exit(0 if failed == 0 else 1)
