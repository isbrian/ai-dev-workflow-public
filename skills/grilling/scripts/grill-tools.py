#!/usr/bin/env python3
"""
grill-tools.py - Helper utilities for grill-me/grilling skill

Provides CLI utilities for:
- parse-session: Parse requirement info from conversation text
- next-id: Calculate next T-XXX ID from todo.md
- append-task: Atomic write a new task to todo.md
- create-spec: Create spec file (full or troubleshooting template)
- detect-split: Detect potential task splits from conversation text

Usage:
    grill-tools.py parse-session "conversation text..."
    grill-tools.py next-id [--dispatch-file PATH]
    grill-tools.py append-task --id T-XXX --name "需求名稱" [--started-at YYYY-MM-DD_HHmm]
    grill-tools.py create-spec --name "需求名稱" --template full|troubleshooting [--background TEXT] [--direction TEXT] [--criteria TEXT]
    grill-tools.py detect-split "conversation text..."
"""

import argparse
import json
import os
import re
import shutil
import sys
import tempfile
from datetime import datetime
from pathlib import Path
from typing import Optional

# Version
VERSION = "1.0.0"


# ============================================================================
# parse-session: Parse requirement info from conversation text
# ============================================================================

def parse_session(text: str) -> dict:
    """
    Parse requirement information from conversation text.

    Returns:
        dict with keys: name, background, direction, criteria, confidence
    """
    if not text or not text.strip():
        return {
            "name": None,
            "background": None,
            "direction": None,
            "criteria": [],
            "confidence": 0.0,
            "raw": text
        }

    # Extract potential name (first meaningful phrase, usually the main topic)
    # Look for patterns like "要做XXX"、"需要XXX"、"建置XXX"
    # Fallback patterns handle cases without trailing comma
    name_patterns = [
        r'要做[的]?(.+?)[，,]',
        r'需要[的]?(.+?)[，,]',
        r'建置[的]?(.+?)[，,]',
        r'開發[的]?(.+?)[，,]',
        r'實作[的]?(.+?)[，,]',
        r'實驗[的]?(.+?)[，,]',
        # Fallback: match to end or until common delimiters
        r'要做[的]?(.+?)$',
        r'需要[的]?(.+?)$',
    ]

    name = None
    for pattern in name_patterns:
        match = re.search(pattern, text)
        if match:
            name = match.group(1).strip()
            # Clean up common trailing words
            name = re.sub(r'[的]$.', '', name)
            if len(name) >= 2:
                break

    # Extract background (reason/purpose)
    # Look for patterns like "因為..."、"為了..."、"目標是..."
    background_patterns = [
        r'因為[^\n。，,]+',
        r'為了[^\n。，,]+',
        r'目標是[^\n。，,]+',
        r'原因是[^\n。，,]+',
        r'目前遇到[^\n。，,]+',
    ]

    background_parts = []
    for pattern in background_patterns:
        matches = re.findall(pattern, text)
        background_parts.extend(matches)

    background = '，'.join(background_parts[:2]) if background_parts else None

    # Extract direction (implementation approach)
    # Look for patterns like "用XXX"、"透過..."、"採用..."
    direction_patterns = [
        r'用[於]?.+?[。，,]',
        r'透過[^\n。，,]+',
        r'採用[^\n。，,]+',
        r'使用[^\n。，,]+',
        r'串接[^\n。，,]+',
    ]

    direction_parts = []
    for pattern in direction_patterns:
        matches = re.findall(pattern, text)
        direction_parts.extend(matches)

    direction = '，'.join(direction_parts[:2]) if direction_parts else None

    # Extract criteria (acceptance criteria)
    # Look for patterns like "必須..."、"要能..."、"完成後..."
    criteria_patterns = [
        r'必須[^\n。，,]+',
        r'要能[^\n。，,]+',
        r'完成後要[^\n。，,]+',
        r'要有[^\n。，,]+功能',
        r'驗收標準[^\n。，,：:]+',
        r'符合[^\n。，,]+標準',
    ]

    criteria = []
    for pattern in criteria_patterns:
        matches = re.findall(pattern, text)
        for m in matches:
            # Clean and dedupe
            c = m.strip()
            if c and len(c) >= 4 and c not in criteria:
                criteria.append(c)

    # Calculate confidence based on what we found
    confidence = 0.0
    if name: confidence += 0.3
    if background: confidence += 0.25
    if direction: confidence += 0.25
    if criteria: confidence += 0.2

    return {
        "name": name,
        "background": background,
        "direction": direction,
        "criteria": criteria[:5],  # Max 5 criteria
        "confidence": round(confidence, 2),
        "raw": text
    }


# ============================================================================
# next-id: Calculate next T-XXX ID
# ============================================================================

def find_dispatch_file(cwd: Optional[Path] = None) -> Path:
    """Find todo.md following same logic as dispatch-task-execution."""
    if cwd is None:
        cwd = Path.cwd()

    # Priority 1: DISPATCH_FILE env
    if env := os.environ.get("DISPATCH_FILE"):
        path = Path(env).expanduser().resolve()
        if path.exists():
            return path

    # Priority 2: DISPATCH_PATHS env (comma-separated)
    if paths := os.environ.get("DISPATCH_PATHS"):
        for entry in paths.split(","):
            entry = entry.strip()
            if not entry:
                continue
            p = Path(entry).expanduser()
            if not p.exists():
                continue
            if p.is_dir():
                p = p / "todo.md"
            if p.exists():
                return p.resolve()

    # Priority 3-4: Search upward from cwd
    git_root = _find_git_root(cwd)
    current = cwd.resolve()

    while True:
        candidate = current / "todo" / "todo.md"
        if candidate.exists():
            return candidate
        if git_root and current == git_root:
            break
        if current.parent == current:
            break
        current = current.parent

    raise FileNotFoundError("找不到派工單（F1 致命）")


def _find_git_root(start: Path) -> Optional[Path]:
    """Find git repo root."""
    try:
        import subprocess
        result = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            cwd=start, capture_output=True, text=True, check=True
        )
        return Path(result.stdout.strip()).resolve()
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass

    # Fallback: search upward for .git/
    current = start.resolve()
    while current != current.parent:
        if (current / ".git").is_dir():
            return current
        current = current.parent
    return None


def get_next_id(dispatch_file: Optional[Path] = None) -> str:
    """
    Get next T-XXX ID from dispatch file.

    Returns:
        str: Next ID like "T-001", "T-002", etc.
    """
    if dispatch_file is None:
        dispatch_file = find_dispatch_file()

    if not dispatch_file.exists():
        return "T-001"

    content = dispatch_file.read_text()

    # Find all T-XXX patterns
    ids = re.findall(r'T-(\d+)', content)
    if not ids:
        return "T-001"

    max_num = max(int(m) for m in ids)
    return f"T-{max_num + 1:03d}"


# ============================================================================
# append-task: Append a new task to todo.md
# ============================================================================

def append_task(
    task_id: str,
    name: str,
    dispatch_file: Optional[Path] = None,
    started_at: Optional[str] = None,
    dry_run: bool = False
) -> dict:
    """
    Append a new task to todo.md using atomic write.

    Args:
        task_id: T-XXX ID
        name: Task name
        dispatch_file: Path to todo.md
        started_at: Start time in YYYY-MM-DD_HHmm format
        dry_run: If True, don't actually write

    Returns:
        dict with keys: success, message, line
    """
    # Validate started_at format
    if started_at and not re.match(r'^\d{4}-\d{2}-\d{2}_\d{4}$', started_at):
        return {
            "success": False,
            "message": f"started_at 格式錯誤：{started_at}，正確格式為 YYYY-MM-DD_HHmm（如 2026-08-21_1430）",
            "task_id": None,
            "line": None
        }

    if dispatch_file is None:
        dispatch_file = find_dispatch_file()

    # Check if dispatch file exists
    if not dispatch_file.exists():
        return {
            "success": False,
            "message": f"派工單不存在：{dispatch_file}",
            "task_id": None,
            "line": None
        }

    # Read current content
    content = dispatch_file.read_text()
    lines = content.splitlines()

    # Find the table header (first line with |)
    header_idx = None
    for i, line in enumerate(lines):
        if line.strip().startswith('|'):
            header_idx = i
            break

    if header_idx is None:
        return {
            "success": False,
            "message": "派工單格式錯誤：找不到表格標題行",
            "task_id": None,
            "line": None
        }

    # Check if started_at column exists
    has_started_at = '開始時間' in lines[header_idx] or 'started_at' in lines[header_idx].lower()

    # Determine what columns to write
    # Format: | ID | 狀態 | 需求 | 說明 | 重試次數 | 暫停原因 | 開始時間 |
    if has_started_at:
        if started_at:
            new_line = f"| {task_id} | 待執行 | {name} | 詳見規格書 | 0 | - | {started_at} |"
        else:
            new_line = f"| {task_id} | 待執行 | {name} | 詳見規格書 | 0 | - | - |"
    else:
        # No started_at column yet - need to add it
        if started_at:
            # Update header to include 開始時間
            header = lines[header_idx].rstrip()
            if header.endswith('|'):
                new_header = f"{header} 開始時間 |"
            else:
                new_header = f"{header} | 開始時間 |"
            lines[header_idx] = new_header
            new_line = f"| {task_id} | 待執行 | {name} | 詳見規格書 | 0 | - | {started_at} |"
        else:
            new_line = f"| {task_id} | 待執行 | {name} | 詳見規格書 | 0 | - |"

    new_content = '\n'.join(lines + [new_line])

    if dry_run:
        return {
            "success": True,
            "message": "Dry run - 未實際寫入",
            "task_id": task_id,
            "line": new_line,
            "content": new_content
        }

    # Atomic write: write to temp file, then rename
    try:
        with tempfile.NamedTemporaryFile(
            mode='w',
            suffix='.md',
            delete=False,
            dir=dispatch_file.parent
        ) as f:
            f.write(new_content)
            temp_path = f.name

        shutil.move(temp_path, dispatch_file)

        return {
            "success": True,
            "message": f"已寫入派工單：{dispatch_file}",
            "task_id": task_id,
            "line": new_line
        }
    except Exception as e:
        # Clean up temp file if exists
        try:
            Path(temp_path).unlink()
        except:
            pass
        return {
            "success": False,
            "message": f"寫入失敗：{str(e)}",
            "task_id": None,
            "line": None
        }


# ============================================================================
# create-spec: Create spec file
# ============================================================================

def create_spec(
    name: str,
    template: str = "full",
    background: Optional[str] = None,
    direction: Optional[str] = None,
    criteria: Optional[str] = None,
    spec_dir: Optional[Path] = None,
    dry_run: bool = False
) -> dict:
    """
    Create a spec file.

    Args:
        name: Requirement name
        template: "full" or "troubleshooting"
        background: Background/purpose
        direction: Implementation direction
        criteria: Acceptance criteria (comma or newline separated)
        spec_dir: Directory to create spec in
        dry_run: If True, don't actually write

    Returns:
        dict with keys: success, message, path
    """
    # Find spec directory
    if spec_dir is None:
        dispatch_file = find_dispatch_file()
        spec_dir = dispatch_file.parent / "spec"

    spec_dir = Path(spec_dir)
    spec_dir.mkdir(parents=True, exist_ok=True)

    # Sanitize name for filename
    safe_name = re.sub(r'[【】\[\]（）()\s]+', '-', name)
    safe_name = re.sub(r'[^\w\-]', '', safe_name)
    safe_name = safe_name.strip('-')

    spec_path = spec_dir / f"{safe_name}.md"

    # Parse criteria if string
    criteria_list = []
    if criteria:
        criteria_list = [c.strip() for c in re.split(r'[,，\n]', criteria) if c.strip()]

    today = datetime.now().strftime('%Y-%m-%d')

    if template == "full":
        content = f"""# {name}

更新時間：{today}

## 基本資訊

| 項目 | 內容 |
|------|------|
| 分支 | feature/{name} |
| 優先權 | |
| 狀態 | 待執行 |

## 背景與目的

{background or '-'}

## 實作內容

### 修改檔案

-

### 具體變更

{direction or '-'}

## 驗收標準

{chr(10).join(f"- [ ] {c}" for c in criteria_list) if criteria_list else "- [ ] "}

## 備註

來源：grill-me 訪談 ({today})
"""
    else:  # troubleshooting
        content = f"""# {name}

更新時間：{today}

## 基本資訊

| 項目 | 內容 |
|------|------|
| 分支 | feature/{name} |
| 優先權 | |
| 狀態 | 待執行（資訊不足） |

## 背景與目的

{background or '-'}

## 排查問題

### 待確認
-

### 可能原因
-

### 驗證方向
-

## 備註

來源：grill-me 訪談 ({today})
"""

    if dry_run:
        return {
            "success": True,
            "message": "Dry run - 未實際寫入",
            "path": str(spec_path),
            "content": content
        }

    try:
        spec_path.write_text(content)
        return {
            "success": True,
            "message": f"已建立規格書：{spec_path}",
            "path": str(spec_path)
        }
    except Exception as e:
        return {
            "success": False,
            "message": f"建立規格書失敗：{str(e)}",
            "path": None
        }


# ============================================================================
# detect-split: Detect potential task splits
# ============================================================================

def detect_split(text: str) -> dict:
    """
    Detect potential task splits from conversation text.

    Returns:
        dict with keys: has_split, reasons, suggestions
    """
    if not text:
        return {
            "has_split": False,
            "reasons": [],
            "suggestions": [],
            "confidence": 0.0
        }

    split_patterns = [
        (r'獨立的(.+?)[，,]', '明確提及「獨立的」'),
        (r'獨立的(.+?)$', '明確提及「獨立的」'),
        (r'另外[,，](.+?[,，])', '明確提及「另外」'),
        (r'但也要(.+?)[，,]', '明確提及「但也要」'),
        (r'先做(.+?)[，，再做]', '分階段執行'),
        (r'分兩階段', '分兩階段執行'),
        (r'獨立的模組', '獨立模組'),
        (r'獨立的系統', '獨立系統'),
        (r'獨立的API', '獨立 API'),
    ]

    # Module detection patterns
    module_patterns = [
        (r'API[^\n。，,]+', 'API'),
        (r'前端[^\n。，,]+', '前端'),
        (r'後端[^\n。，,]+', '後端'),
        (r'資料庫[^\n。，,]+', '資料庫'),
        (r'登入[^\n。，,]+', '登入'),
        (r'權限[^\n。，,]+', '權限'),
        (r'通知[^\n。，,]+', '通知'),
        (r'寄送[^\n。，,]+', '寄送'),
        (r'報表[^\n。，,]+', '報表'),
    ]

    reasons = []
    suggestions = []
    modules = set()

    for pattern, desc in split_patterns:
        matches = re.findall(pattern, text)
        if matches:
            reasons.append(desc)
            for m in matches:
                suggestions.append(m.strip()[:30])  # First 30 chars

    for pattern, module in module_patterns:
        if re.search(pattern, text):
            modules.add(module)

    # Priority detection
    priority_patterns = [
        r'P0|P1|P2|P3',
        r'高優先|中優先|低優先',
        r'緊急|重要',
    ]
    has_priority = any(re.search(p, text) for p in priority_patterns)

    if has_priority:
        reasons.append('優先權差異')

    # Confidence calculation
    confidence = min(len(reasons) * 0.25 + len(modules) * 0.1, 1.0)

    if modules:
        suggestions.append(f"建議拆分模組：{'、'.join(modules)}")

    return {
        "has_split": len(reasons) >= 1 or len(modules) >= 2,
        "reasons": reasons,
        "suggestions": suggestions[:5],  # Max 5
        "confidence": round(confidence, 2),
        "modules_detected": list(modules)
    }


# ============================================================================
# CLI
# ============================================================================

def main():
    parser = argparse.ArgumentParser(
        description="grill-tools.py - Helper utilities for grill-me/grilling skill"
    )
    parser.add_argument('--version', action='version', version=f'grill-tools.py {VERSION}')

    subparsers = parser.add_subparsers(dest='command', help='Available commands')

    # parse-session
    ps_parser = subparsers.add_parser('parse-session', help='Parse requirement from text')
    ps_parser.add_argument('text', help='Conversation text to parse')

    # next-id
    ni_parser = subparsers.add_parser('next-id', help='Get next T-XXX ID')
    ni_parser.add_argument('--dispatch-file', type=Path, help='Path to todo.md')

    # append-task
    at_parser = subparsers.add_parser('append-task', help='Append task to todo.md')
    at_parser.add_argument('--id', required=True, help='Task ID (e.g., T-001)')
    at_parser.add_argument('--name', required=True, help='Task name')
    at_parser.add_argument('--dispatch-file', type=Path, help='Path to todo.md')
    at_parser.add_argument('--started-at', help='Start time (YYYY-MM-DD_HHmm)')
    at_parser.add_argument('--dry-run', action='store_true', help='Dry run')

    # create-spec
    cs_parser = subparsers.add_parser('create-spec', help='Create spec file')
    cs_parser.add_argument('--name', required=True, help='Requirement name')
    cs_parser.add_argument('--template', choices=['full', 'troubleshooting'], default='full')
    cs_parser.add_argument('--background', help='Background/purpose')
    cs_parser.add_argument('--direction', help='Implementation direction')
    cs_parser.add_argument('--criteria', help='Acceptance criteria (comma or newline separated)')
    cs_parser.add_argument('--spec-dir', type=Path, help='Spec directory')
    cs_parser.add_argument('--dry-run', action='store_true', help='Dry run')

    # detect-split
    ds_parser = subparsers.add_parser('detect-split', help='Detect potential task splits')
    ds_parser.add_argument('text', help='Conversation text to analyze')

    args = parser.parse_args()

    if args.command == 'parse-session':
        result = parse_session(args.text)
        print(json.dumps(result, ensure_ascii=False, indent=2))

    elif args.command == 'next-id':
        try:
            result = get_next_id(args.dispatch_file)
            print(json.dumps({"next_id": result}, ensure_ascii=False))
        except FileNotFoundError as e:
            print(json.dumps({"error": str(e)}, ensure_ascii=False), file=sys.stderr)
            sys.exit(1)

    elif args.command == 'append-task':
        result = append_task(
            task_id=args.id,
            name=args.name,
            dispatch_file=args.dispatch_file,
            started_at=args.started_at,
            dry_run=args.dry_run
        )
        print(json.dumps(result, ensure_ascii=False, indent=2))
        if not result["success"]:
            sys.exit(1)

    elif args.command == 'create-spec':
        result = create_spec(
            name=args.name,
            template=args.template,
            background=args.background,
            direction=args.direction,
            criteria=args.criteria,
            spec_dir=args.spec_dir,
            dry_run=args.dry_run
        )
        print(json.dumps(result, ensure_ascii=False, indent=2))
        if not result["success"]:
            sys.exit(1)

    elif args.command == 'detect-split':
        result = detect_split(args.text)
        print(json.dumps(result, ensure_ascii=False, indent=2))

    else:
        parser.print_help()
        sys.exit(1)


if __name__ == '__main__':
    main()
