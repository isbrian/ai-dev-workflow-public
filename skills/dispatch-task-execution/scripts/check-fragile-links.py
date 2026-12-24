#!/usr/bin/env python3
"""Skills repo 脆弱 cross-link 預防性自動檢查

P3-009 新增（2026-06-16）：掃描 skills repo 內所有 .md 檔，
找出未加 [🏠 本地路徑] 標記的脆弱路徑（../../Volumes/<任意磁碟名>/... 或 /Volumes/<任意磁碟名>/...），
提供 CI 友善的退出碼（0 = 通過，1 = 失敗）。

子指令：
  check [--ci] [--dir PATH]   掃描並報告
  self-test                    執行 6 個自我測試
"""
import argparse
import re
import sys
from pathlib import Path

# 預設掃描目錄（可被 --dir 覆寫）
DEFAULT_SKILLS_DIR = Path.home() / ".claude" / "skills"

# === 模式 1: markdown cross-link ===
# 沿用 P3-008 已驗證的 (?:\.\./)+ 模式（涵蓋 1 層與多層 ../）
# 結構: ]( [../]+ Volumes/<任意磁碟名>/ ... )
MARKDOWN_LINK_PATTERN = r"""\]
                              \(
                              (?:\.\./)+
                              Volumes/[^/)\s]+/
                              [^)]+
                              \)"""
MARKDOWN_LINK_RE = re.compile(MARKDOWN_LINK_PATTERN, re.VERBOSE)

# === 模式 2: bare path（程式碼區內的 /Volumes/<任意磁碟名>/...）===
# 不含 ../ 前綴（因為這是絕對路徑），行首或空白後接 /Volumes/<任意磁碟名>/...md
BARE_PATH_PATTERN = r"""(?:^|(?<=\s)|(?<=\`))
                         /Volumes/[^/\s`]+/
                         [\w/.\-]+
                         \.md"""
BARE_PATH_RE = re.compile(BARE_PATH_PATTERN, re.VERBOSE)

# 已加標記的識別字串
MARKER_TEXT = "🏠 本地路徑"
BASH_MARKER = "# [🏠 本地路徑]"


def _scan_lines(content: str) -> dict:
    """掃描全文，回傳 {fragile, marked, issues}"""
    issues = []
    fragile = 0
    marked = 0

    for i, line in enumerate(content.splitlines(), 1):
        # === 模式 1: markdown cross-link ===
        md_matches = list(MARKDOWN_LINK_RE.finditer(line))
        if md_matches:
            if MARKER_TEXT in line:
                marked += len(md_matches)
            else:
                fragile += len(md_matches)
                issues.append((i, "markdown-link", line.strip()))

        # === 模式 2: bare path ===
        # 先抓所有 markdown link 範圍，bare path 排除這些範圍
        link_spans = [(m.start(), m.end()) for m in MARKDOWN_LINK_RE.finditer(line)]
        for m in BARE_PATH_RE.finditer(line):
            in_link = any(s <= m.start() < e for s, e in link_spans)
            if in_link:
                continue
            # 已是 bash 註解形式，視為已標記
            if BASH_MARKER in line or MARKER_TEXT in line:
                marked += 1
            else:
                fragile += 1
                issues.append((i, "bare-path", line.strip()))

    return {"fragile": fragile, "marked": marked, "issues": issues}


def scan_file(path: Path) -> dict:
    """掃描單一檔案"""
    try:
        content = path.read_text(encoding="utf-8")
    except (UnicodeDecodeError, OSError) as e:
        return {"fragile": 0, "marked": 0, "issues": [(0, "read-error", str(e))]}
    return _scan_lines(content)


def check(skills_dir: Path = DEFAULT_SKILLS_DIR, ci_mode: bool = False) -> int:
    """主檢查函式；回傳退出碼（0 = 通過，1 = 失敗）"""
    if not skills_dir.exists():
        print(f"❌ 目錄不存在: {skills_dir}")
        return 1

    md_files = sorted(skills_dir.rglob("*.md"))
    total_fragile = 0
    total_marked = 0
    any_fragile = False

    for f in md_files:
        if ".git" in f.parts:
            continue
        result = scan_file(f)
        rel = f.relative_to(skills_dir)
        total_marked += result["marked"]

        if result["fragile"] > 0:
            any_fragile = True
            total_fragile += result["fragile"]
            if not ci_mode:
                print(f"❌ {rel} ({result['fragile']} 處脆弱)")
                for line_no, issue_type, line_content in result["issues"]:
                    print(f"   L{line_no}: [{issue_type}] {line_content[:80]}")
        else:
            if not ci_mode and result["marked"] > 0:
                print(f"✅ {rel} ({result['marked']} 處已加 [🏠 本地路徑])")

    if not ci_mode:
        print(f"\nSummary: {total_fragile} fragile, {total_marked} marked")

    return 1 if any_fragile else 0


def self_test() -> int:
    """6 個自我測試"""
    tests = []

    # Test 1: 已加標記的 markdown link（任意磁碟名）
    r1 = _scan_lines("[file.md](../../Volumes/ExternalSSD/file.md) [🏠 本地路徑]")
    tests.append(("Test 1: 已加標記的 markdown link",
                  r1["fragile"] == 0 and r1["marked"] == 1))

    # Test 2: 未加標記的 markdown link（雙層點，任意磁碟名）
    r2 = _scan_lines("[file.md](../../Volumes/WorkDrive_01/file.md)")
    tests.append(("Test 2: 未加標記的 markdown link (../../)",
                  r2["fragile"] == 1 and r2["marked"] == 0))

    # Test 3: bash 程式碼區 bare path with 標記
    r3 = _scan_lines("/Volumes/ExternalSSD/test/todo.md  # [🏠 本地路徑]")
    tests.append(("Test 3: bare path 已加 bash 註解",
                  r3["fragile"] == 0 and r3["marked"] == 1))

    # Test 4: bash 程式碼區 bare path without 標記（另一磁碟名）
    r4 = _scan_lines("/Volumes/Backup-Disk/test/todo.md")
    tests.append(("Test 4: bare path 未加標記",
                  r4["fragile"] == 1))

    # Test 5: 跨行混合（不同磁碟名的 markdown link + bare path 同時出現）
    content5 = """前文 [file.md](../../Volumes/DiskA/file.md) [🏠 本地路徑] 後文
/Volumes/DiskB/another/todo.md  # [🏠 本地路徑]"""
    r5 = _scan_lines(content5)
    tests.append(("Test 5: 跨行混合（已標記）",
                  r5["fragile"] == 0 and r5["marked"] == 2))

    # Test 6: 預設掃描目錄使用 Path.home()，不寫死特定使用者路徑
    tests.append(("Test 6: DEFAULT_SKILLS_DIR 使用 Path.home()",
                  DEFAULT_SKILLS_DIR == Path.home() / ".claude" / "skills"))

    passed = sum(1 for _, ok in tests if ok)
    for name, ok in tests:
        status = "✅" if ok else "❌"
        print(f"  {status} {name}")
    print(f"\nResults: {passed} passed, {len(tests) - passed} failed")
    return 0 if passed == len(tests) else 1


def main():
    parser = argparse.ArgumentParser(
        description="Skills repo 脆弱 cross-link 檢查器 (P3-009)")
    subparsers = parser.add_subparsers(dest="command", required=True)

    p_check = subparsers.add_parser("check", help="掃描並報告")
    p_check.add_argument("--ci", action="store_true",
                         help="CI 模式（簡化輸出，僅顯示 Summary）")
    p_check.add_argument("--dir", type=Path, default=DEFAULT_SKILLS_DIR,
                         help=f"掃描目錄（預設: {DEFAULT_SKILLS_DIR}）")

    p_test = subparsers.add_parser("self-test", help="執行 6 個自我測試")

    args = parser.parse_args()

    if args.command == "check":
        sys.exit(check(args.dir, args.ci))
    elif args.command == "self-test":
        sys.exit(self_test())


if __name__ == "__main__":
    main()
