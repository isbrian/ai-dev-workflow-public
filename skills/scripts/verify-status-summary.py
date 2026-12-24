#!/usr/bin/env python3
"""
verify-status-summary.py — 從 task-report 彙整視覺驗收 (verify_status) 分布

對應 T-009 / 設計文件 §3.5「結果彙總進 phase-report」

從 ./report/*.md 讀取 task-report frontmatter，計算：
  - 視覺驗收啟用數（verify_status 存在）
  - 4 種 verify_status 分布（✅ 通過 / ❌ 失敗 / ⏳ 人工 / ⏭️ 跳過）
  - 失敗案例清單（含截圖路徑）
  - Mermaid pie chart

使用方式：
  verify-status-summary.py                    # 當前目錄
  verify-status-summary.py --dir /path/to/proj
  verify-status-summary.py --format markdown  # 預設
  verify-status-summary.py --format json

退出碼：0=成功，1=錯誤
"""

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional

try:
    import yaml
    HAS_YAML = True
except ImportError:
    HAS_YAML = False


# 4 種 verify_status 值（與 task-report.schema.json 一致）
VERIFY_STATUSES = ["✅ 通過", "❌ 失敗", "⏳ 人工", "⏭️ 跳過"]


def parse_frontmatter(content: str) -> Optional[Dict[str, Any]]:
    """解析 YAML frontmatter（不依賴 PyYAML 時的 fallback）"""
    m = re.match(r"^---\s*\n(.*?)\n---\s*\n", content, re.DOTALL)
    if not m:
        return None
    fm_text = m.group(1)
    if HAS_YAML:
        try:
            return yaml.safe_load(fm_text) or {}
        except yaml.YAMLError:
            return None
    # 簡單 fallback：key: value
    out: Dict[str, Any] = {}
    for line in fm_text.splitlines():
        if ":" in line and not line.startswith(" "):
            k, _, v = line.partition(":")
            out[k.strip()] = v.strip().strip('"').strip("'")
    return out


def collect_task_reports(report_dir: Path) -> List[Dict[str, Any]]:
    """掃描 ./report/*.md 收集所有 task-report"""
    if not report_dir.exists():
        return []
    out = []
    for md in report_dir.glob("*.md"):
        if md.name.startswith("T-000"):
            continue  # 排除 T-000 開頭的整合分析報告
        fm = parse_frontmatter(md.read_text(encoding="utf-8"))
        if not fm or fm.get("type") != "task-report":
            continue
        fm["_path"] = str(md)
        out.append(fm)
    return out


def compute_distribution(reports: List[Dict[str, Any]]) -> Dict[str, Any]:
    """計算視覺驗收分布"""
    total = len(reports)
    enabled = [r for r in reports if "verify_status" in r]
    skipped = [r for r in reports if "verify_status" not in r]

    by_status: Dict[str, List[Dict[str, Any]]] = {s: [] for s in VERIFY_STATUSES}
    for r in enabled:
        status = r.get("verify_status", "⏭️ 跳過")
        if status in by_status:
            by_status[status].append(r)
        else:
            # 未知值，歸到 ⏭️ 跳過
            by_status["⏭️ 跳過"].append(r)

    failed = by_status["❌ 失敗"]
    return {
        "total_tasks": total,
        "enabled_count": len(enabled),
        "skipped_count": len(skipped),
        "by_status": {s: len(by_status[s]) for s in VERIFY_STATUSES},
        "failed_cases": [
            {
                "id": r.get("task_id") or r.get("id", "?"),
                "name": r.get("name", "?"),
                "screenshots": r.get("verify_screenshots", []),
                "path": r.get("_path", ""),
            }
            for r in failed
        ],
    }


def render_markdown(data: Dict[str, Any]) -> str:
    """產出 Markdown 章節（含 Mermaid pie chart）"""
    by = data["by_status"]
    enabled = data["enabled_count"]
    total = data["total_tasks"]
    pct = lambda n: f"({n}/{enabled}%)" if enabled else "(0/0%)"

    lines: List[str] = []
    lines.append("### 視覺驗收分布（T-009 新增，2026-06-16）")
    lines.append("")
    lines.append("> 自動掃描 `../report/*.md` 的 task-report frontmatter，彙整 `verify_status` 分布。")
    lines.append("")

    # 整體統計表
    lines.append("#### 整體統計")
    lines.append("")
    lines.append("| 指標 | 值 |")
    lines.append("|------|---|")
    lines.append(f"| 總任務數 | {total} |")
    lines.append(f"| 視覺驗收啟用數 | {enabled} |")
    lines.append(f"| ✅ 通過 | {by['✅ 通過']} {pct(by['✅ 通過'])} |")
    lines.append(f"| ❌ 失敗 | {by['❌ 失敗']} {pct(by['❌ 失敗'])} |")
    lines.append(f"| ⏳ 人工（待驗收）| {by['⏳ 人工']} {pct(by['⏳ 人工'])} |")
    lines.append(f"| ⏭️ 跳過（驗收方式=none）| {by['⏭️ 跳過']} {pct(by['⏭️ 跳過'])} |")
    lines.append("")

    # Mermaid pie chart
    if enabled:
        lines.append("#### 分布圖")
        lines.append("")
        lines.append("```mermaid")
        lines.append("pie title 視覺驗收結果分布")
        for s in VERIFY_STATUSES:
            if by[s] > 0:
                lines.append(f'    "{s}" : {by[s]}')
        lines.append("```")
        lines.append("")

    # 失敗案例
    if data["failed_cases"]:
        lines.append("#### 失敗案例")
        lines.append("")
        lines.append("| Task ID | 名稱 | 截圖 | 報告 |")
        lines.append("|---------|------|------|------|")
        for c in data["failed_cases"]:
            shots = "<br>".join(c["screenshots"]) if c["screenshots"] else "—"
            lines.append(f"| {c['id']} | {c['name']} | {shots} | [報告]({c['path']}) |")
        lines.append("")

    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="verify_status distribution from task reports")
    parser.add_argument("--dir", default=".", help="專案根目錄（內含 report/）")
    parser.add_argument("--report-dir", default="report", help="report 目錄（相對 --dir）")
    parser.add_argument("--format", choices=["markdown", "json"], default="markdown")
    args = parser.parse_args()

    base = Path(args.dir)
    report_dir = base / args.report_dir

    reports = collect_task_reports(report_dir)
    data = compute_distribution(reports)

    if args.format == "json":
        print(json.dumps(data, ensure_ascii=False, indent=2))
    else:
        print(render_markdown(data))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(1)
