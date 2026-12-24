#!/usr/bin/env python3
"""
cycle-time.py — 從 task-report 計算 Cycle Time 統計

從 ./report/*.md 讀取 task-report frontmatter，計算：
  - 已完成任務數
  - 平均 / 中位數 / p95 / 最長 / 最短 cycle time
  - 個別任務清單（排序）

使用方式：
  cycle-time.py                      # 當前目錄
  cycle-time.py --dir /path/to/proj  # 指定目錄
  cycle-time.py --format markdown   # 輸出 markdown 表格
  cycle-time.py --format json       # 輸出 JSON

結束代碼：0=成功
"""

import argparse
import json
import sys
from datetime import datetime
from pathlib import Path
from typing import Optional

# 顏色
RED = "\033[0;31m"
GREEN = "\033[0;32m"
YELLOW = "\033[1;33m"
BLUE = "\033[0;34m"
NC = "\033[0m"

try:
    import yaml
    HAS_YAML = True
except ImportError:
    HAS_YAML = False


# ----------------------------------------------------------------------------
# 時間解析
# ----------------------------------------------------------------------------
def parse_timestamp(s: str) -> Optional[datetime]:
    """解析 YYYY-MM-DD_HHmm 格式的時間戳記"""
    if not s:
        return None
    try:
        return datetime.strptime(s, "%Y-%m-%d_%H%M")
    except ValueError:
        return None


def format_duration(seconds: float) -> str:
    """將秒數格式化為 Xh Ym"""
    if seconds < 0:
        return "0m"
    hours = int(seconds // 3600)
    minutes = int((seconds % 3600) // 60)
    if hours > 0:
        return f"{hours}h {minutes}m"
    return f"{minutes}m"


def format_duration_hours(seconds: float) -> str:
    """將秒數格式化為 X.X 小時"""
    return f"{seconds / 3600:.1f}h"


# ----------------------------------------------------------------------------
# 統計
# ----------------------------------------------------------------------------
def percentile(data: list, p: float) -> float:
    """計算第 p 百分位數（0-100）"""
    if not data:
        return 0.0
    sorted_data = sorted(data)
    k = (len(sorted_data) - 1) * (p / 100.0)
    f = int(k)
    c = min(f + 1, len(sorted_data) - 1)
    if f == c:
        return sorted_data[f]
    return sorted_data[f] + (sorted_data[c] - sorted_data[f]) * (k - f)


def compute_stats(durations: list) -> dict:
    """從秒數清單計算彙總統計"""
    if not durations:
        return {
            "count": 0,
            "avg": 0,
            "p50": 0,
            "p95": 0,
            "max": 0,
            "min": 0,
        }
    return {
        "count": len(durations),
        "avg": sum(durations) / len(durations),
        "p50": percentile(durations, 50),
        "p95": percentile(durations, 95),
        "max": max(durations),
        "min": min(durations),
    }


# ----------------------------------------------------------------------------
# 報告讀取
# ----------------------------------------------------------------------------
def extract_frontmatter(text: str) -> Optional[dict]:
    """抽取 YAML frontmatter"""
    if not text.startswith("---"):
        return None
    lines = text.split("\n")
    end_idx = None
    for i in range(1, len(lines)):
        if lines[i].rstrip() == "---":
            end_idx = i
            break
    if end_idx is None:
        return None
    fm_text = "\n".join(lines[1:end_idx])
    try:
        return yaml.safe_load(fm_text)
    except yaml.YAMLError:
        return None


def collect_tasks(report_dir: Path) -> list:
    """從 report_dir 讀取所有 task-report，回傳 task 清單"""
    tasks = []
    if not report_dir.exists():
        return tasks

    for path in sorted(report_dir.glob("*.md")):
        text = path.read_text(encoding="utf-8")
        fm = extract_frontmatter(text)
        if not fm or fm.get("type") != "task-report":
            continue

        started_at_str = fm.get("started_at", "")
        completed_at_str = fm.get("completed_at", "")
        started_at = parse_timestamp(started_at_str)
        completed_at = parse_timestamp(completed_at_str)

        # 計算 duration（若有 started + completed）
        duration_sec = None
        if started_at and completed_at:
            duration_sec = (completed_at - started_at).total_seconds()

        tasks.append({
            "id": fm.get("task_id") or fm.get("id", "?"),
            "name": fm.get("name", "?"),
            "status": fm.get("status", "?"),
            "started_at": started_at_str,
            "completed_at": completed_at_str,
            "duration_sec": duration_sec,
            "file": path.name,
        })

    return tasks


# ----------------------------------------------------------------------------
# 輸出
# ----------------------------------------------------------------------------
def print_text_report(tasks: list, stats: dict):
    """文字格式輸出"""
    print(f"{BLUE}━━━ Cycle Time 分析 ━━━{NC}")
    print()
    print(f"已完成任務: {stats['count']} 個")

    if stats["count"] == 0:
        print(f"{YELLOW}無 cycle time 資料（task-report 為舊版格式或無完成任務）{NC}")
        return

    print(f"  平均:  {format_duration_hours(stats['avg'])} ({format_duration(stats['avg'])})")
    print(f"  p50:   {format_duration_hours(stats['p50'])} ({format_duration(stats['p50'])})")
    print(f"  p95:   {format_duration_hours(stats['p95'])} ({format_duration(stats['p95'])})")
    print(f"  最長:  {format_duration_hours(stats['max'])} ({format_duration(stats['max'])})")
    print(f"  最短:  {format_duration_hours(stats['min'])} ({format_duration(stats['min'])})")
    print()
    print(f"{BLUE}━━━ 個別任務（依 cycle time 排序）━━━{NC}")
    print()

    completed = [t for t in tasks if t["duration_sec"] is not None]
    completed.sort(key=lambda t: t["duration_sec"], reverse=True)

    print(f"  {'ID':<8} {'name':<20} {'started':<18} {'completed':<18} {'duration':<10}")
    print(f"  {'-'*8} {'-'*20} {'-'*18} {'-'*18} {'-'*10}")
    for t in completed:
        print(f"  {t['id']:<8} {t['name'][:20]:<20} {t['started_at']:<18} {t['completed_at']:<18} {format_duration(t['duration_sec']):<10}")

    # 列出無 started/completed 的任務
    incomplete = [t for t in tasks if t["duration_sec"] is None]
    if incomplete:
        print()
        print(f"{YELLOW}━━━ 無 cycle time 資料的任務（{len(incomplete)} 個）━━━{NC}")
        for t in incomplete:
            reason = []
            if not t["started_at"]:
                reason.append("缺 started_at")
            if not t["completed_at"]:
                reason.append("缺 completed_at（任務未完成或舊版格式）")
            print(f"  {t['id']:<8} {t['name'][:20]:<20} 狀態: {t['status']:<10} {', '.join(reason)}")


def print_markdown_report(tasks: list, stats: dict) -> str:
    """Markdown 格式輸出（供 phase-report 引用）"""
    lines = []
    lines.append("| 指標 | 數值 | 說明 |")
    lines.append("|------|------|------|")
    lines.append(f"| 已完成任務 | {stats['count']} 個 | status 為 ✅ 完成 |")

    if stats["count"] > 0:
        lines.append(f"| 平均 cycle time | {format_duration_hours(stats['avg'])} | 全部完成的 (completed_at - started_at) 平均 |")
        lines.append(f"| 中位數 (p50) | {format_duration_hours(stats['p50'])} | 排序後中位 |")
        lines.append(f"| p95 | {format_duration_hours(stats['p95'])} | 第 95 百分位（排除極端值）|")
        lines.append(f"| 最長 | {format_duration_hours(stats['max'])} | 識別瓶頸任務 |")
        lines.append(f"| 最短 | {format_duration_hours(stats['min'])} | 識別最佳實踐 |")

    md = "\n".join(lines)

    # 個別任務
    completed = [t for t in tasks if t["duration_sec"] is not None]
    if completed:
        completed.sort(key=lambda t: t["duration_sec"], reverse=True)
        md += "\n\n**個別任務 cycle time**（依時間由長到短排序）：\n\n"
        md += "| 任務 ID | 名稱 | started_at | completed_at | cycle time |\n"
        md += "|---------|------|------------|--------------|------------|\n"
        for t in completed:
            md += f"| {t['id']} | {t['name']} | {t['started_at']} | {t['completed_at']} | {format_duration(t['duration_sec'])} |\n"

    incomplete = [t for t in tasks if t["duration_sec"] is None]
    if incomplete:
        md += f"\n> ⚠️ 以下任務無完整 cycle time 資料：{', '.join(t['id'] for t in incomplete)}\n"

    return md


def print_json_report(tasks: list, stats: dict) -> str:
    """JSON 格式輸出（供程式讀取）"""
    out = {
        "stats": {
            "count": stats["count"],
            "avg_seconds": stats["avg"],
            "p50_seconds": stats["p50"],
            "p95_seconds": stats["p95"],
            "max_seconds": stats["max"],
            "min_seconds": stats["min"],
        },
        "tasks": [
            {
                "id": t["id"],
                "name": t["name"],
                "status": t["status"],
                "started_at": t["started_at"],
                "completed_at": t["completed_at"],
                "duration_seconds": t["duration_sec"],
            }
            for t in tasks
        ],
    }
    return json.dumps(out, ensure_ascii=False, indent=2)


# ----------------------------------------------------------------------------
# G 階段：HTML Dashboard 渲染
# ----------------------------------------------------------------------------
def render_dashboard(tasks: list, stats: dict) -> str:
    """產出 self-contained HTML dashboard（單檔、可離線開）

    含 4 個視覺化元件：
      1. KPI 卡片（count / avg / p95 / max）
      2. 各任務長條圖（bar）
      3. 狀態分佈（圓餅圖）
      4. 趨勢線（時間軸上的 cycle time）
    加上 3 個互動元件：
      - 搜尋（依任務 ID / 名稱）
      - 期間過濾（全部 / 7 天 / 30 天）
      - 複製為 markdown
    """
    # 準備資料（JSON 嵌入 HTML）
    data = {
        "stats": stats,
        "tasks": [
            {
                "id": t.get("id"),
                "name": t.get("name"),
                "status": t.get("status"),
                "started_at": t.get("started_at"),
                "completed_at": t.get("completed_at"),
                "duration_seconds": t.get("duration_sec"),
            }
            for t in tasks
        ],
    }
    data_json = json.dumps(data, ensure_ascii=False)

    # 預計算 KPI
    n_total = stats["count"]
    avg_h = round(stats["avg"] / 3600, 1) if stats["avg"] else 0
    p95_h = round(stats["p95"] / 3600, 1) if stats["p95"] else 0
    max_h = round(stats["max"] / 3600, 1) if stats["max"] else 0
    min_h = round(stats["min"] / 3600, 1) if stats["min"] else 0
    n_paused = sum(1 for t in tasks if t.get("status") == "⏸️ 暫停")
    n_done = n_total

    # 狀態分佈（給圓餅圖用）
    status_count = {"✅ 完成": 0, "⏸️ 暫停": 0, "其他": 0}
    for t in tasks:
        s = t.get("status", "")
        if s in status_count:
            status_count[s] += 1
        else:
            status_count["其他"] += 1

    return f"""<!DOCTYPE html>
<html lang="zh-Hant">
<head>
<meta charset="UTF-8">
<title>Cycle Time Dashboard</title>
<script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.0/dist/chart.umd.min.js"></script>
<style>
  * {{ box-sizing: border-box; margin: 0; padding: 0; }}
  body {{
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang TC", "Microsoft JhengHei", sans-serif;
    background: #f5f7fa; color: #2c3e50; padding: 20px; line-height: 1.6;
  }}
  .header {{ display: flex; justify-content: space-between; align-items: center; margin-bottom: 20px; flex-wrap: wrap; gap: 12px; }}
  h1 {{ font-size: 24px; }}
  .controls {{ display: flex; gap: 8px; flex-wrap: wrap; }}
  .controls input, .controls select, .controls button {{
    padding: 8px 12px; border: 1px solid #d1d5db; border-radius: 6px; font-size: 14px;
  }}
  .controls button {{ background: #3b82f6; color: white; border: none; cursor: pointer; }}
  .controls button:hover {{ background: #2563eb; }}
  .kpis {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(180px, 1fr)); gap: 16px; margin-bottom: 20px; }}
  .kpi {{ background: white; border-radius: 8px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.05); }}
  .kpi-label {{ color: #6b7280; font-size: 13px; margin-bottom: 8px; }}
  .kpi-value {{ font-size: 28px; font-weight: 700; color: #1f2937; }}
  .kpi.warn .kpi-value {{ color: #f59e0b; }}
  .kpi.danger .kpi-value {{ color: #ef4444; }}
  .kpi.success .kpi-value {{ color: #10b981; }}
  .charts {{ display: grid; grid-template-columns: 2fr 1fr; gap: 20px; margin-bottom: 20px; }}
  @media (max-width: 768px) {{ .charts {{ grid-template-columns: 1fr; }} }}
  .chart-box {{ background: white; border-radius: 8px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.05); }}
  .chart-box h2 {{ font-size: 16px; margin-bottom: 12px; color: #374151; }}
  .chart-box canvas {{ max-height: 300px; }}
  .table-box {{ background: white; border-radius: 8px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.05); }}
  table {{ width: 100%; border-collapse: collapse; font-size: 14px; }}
  th, td {{ padding: 10px; text-align: left; border-bottom: 1px solid #e5e7eb; }}
  th {{ background: #f9fafb; color: #6b7280; font-weight: 600; }}
  tr:hover {{ background: #f9fafb; }}
  .badge {{ display: inline-block; padding: 2px 8px; border-radius: 12px; font-size: 12px; }}
  .badge.done {{ background: #d1fae5; color: #065f46; }}
  .badge.paused {{ background: #fee2e2; color: #991b1b; }}
  .badge.other {{ background: #e5e7eb; color: #374151; }}
  .empty {{ text-align: center; color: #9ca3af; padding: 40px; }}
  .footer {{ text-align: center; color: #9ca3af; font-size: 12px; margin-top: 30px; }}
</style>
</head>
<body>
<div class="header">
  <h1>📊 Cycle Time Dashboard</h1>
  <div class="controls">
    <input type="text" id="search" placeholder="🔍 搜尋任務 ID 或名稱...">
    <select id="period">
      <option value="all">全部期間</option>
      <option value="7">最近 7 天</option>
      <option value="30">最近 30 天</option>
    </select>
    <button onclick="copyMarkdown()">📋 複製為 markdown</button>
  </div>
</div>

<div class="kpis">
  <div class="kpi"><div class="kpi-label">任務數</div><div class="kpi-value">{n_done}</div></div>
  <div class="kpi success"><div class="kpi-label">平均 cycle time</div><div class="kpi-value">{avg_h}h</div></div>
  <div class="kpi warn"><div class="kpi-label">p95 cycle time</div><div class="kpi-value">{p95_h}h</div></div>
  <div class="kpi danger"><div class="kpi-label">最長 cycle time</div><div class="kpi-value">{max_h}h</div></div>
  <div class="kpi"><div class="kpi-label">最短 cycle time</div><div class="kpi-value">{min_h}h</div></div>
  <div class="kpi"><div class="kpi-label">⏸️ 暫停數</div><div class="kpi-value">{n_paused}</div></div>
</div>

<div class="charts">
  <div class="chart-box">
    <h2>各任務 cycle time（小時）</h2>
    <canvas id="barChart"></canvas>
  </div>
  <div class="chart-box">
    <h2>狀態分佈</h2>
    <canvas id="pieChart"></canvas>
  </div>
</div>

<div class="chart-box" style="margin-bottom: 20px;">
  <h2>趨勢線（任務依完成時間排序）</h2>
  <canvas id="trendChart"></canvas>
</div>

<div class="table-box">
  <h2 style="margin-bottom: 12px;">任務清單</h2>
  <table>
    <thead>
      <tr>
        <th>ID</th>
        <th>名稱</th>
        <th>狀態</th>
        <th>開始</th>
        <th>結束</th>
        <th>cycle time</th>
      </tr>
    </thead>
    <tbody id="taskTable">
    </tbody>
  </table>
</div>

<div class="footer">
  由 <code>scripts/cycle-time.py --dashboard</code> 產生 · 資料時間：{datetime.now().strftime("%Y-%m-%d %H:%M")}
</div>

<script>
const DATA = {data_json};

function formatDuration(sec) {{
  if (sec === null || sec === undefined) return "-";
  const h = sec / 3600;
  return h.toFixed(1) + "h";
}}

function getFilteredTasks() {{
  const q = document.getElementById("search").value.toLowerCase();
  const period = document.getElementById("period").value;
  const cutoff = period === "all" ? 0 : Date.now() - period * 86400 * 1000;
  return DATA.tasks.filter(t => {{
    if (q && !((t.id || "").toLowerCase().includes(q)) && !((t.name || "").toLowerCase().includes(q))) return false;
    if (cutoff && t.completed_at) {{
      const t_str = t.completed_at.replace(/_/g, "-");
      // 在尾端 HHMM 加上冒號變成 ISO 格式
      const colonized = t_str.slice(0, -4) + ":" + t_str.slice(-4);
      const t_time = new Date(colonized).getTime();
      if (t_time < cutoff) return false;
    }}
    return true;
  }});
}}

function renderBarChart(tasks) {{
  const labels = tasks.map(t => t.id || "?");
  const data = tasks.map(t => t.duration_seconds ? (t.duration_seconds / 3600).toFixed(1) : 0);
  const colors = data.map(d => d > 4 ? "#ef4444" : d > 2 ? "#f59e0b" : "#10b981");
  new Chart(document.getElementById("barChart"), {{
    type: "bar",
    data: {{ labels, datasets: [{{ label: "小時", data, backgroundColor: colors }}] }},
    options: {{ responsive: true, maintainAspectRatio: false, plugins: {{ legend: {{ display: false }} }} }},
  }});
}}

function renderPieChart(tasks) {{
  const groups = {{}};
  tasks.forEach(t => {{ const s = t.status || "其他"; groups[s] = (groups[s] || 0) + 1; }});
  new Chart(document.getElementById("pieChart"), {{
    type: "doughnut",
    data: {{
      labels: Object.keys(groups),
      datasets: [{{
        data: Object.values(groups),
        backgroundColor: ["#10b981", "#ef4444", "#6b7280", "#3b82f6", "#f59e0b"],
      }}],
    }},
    options: {{ responsive: true, maintainAspectRatio: false }},
  }});
}}

function renderTrendChart(tasks) {{
  const sorted = [...tasks].filter(t => t.completed_at).sort((a, b) => a.completed_at.localeCompare(b.completed_at));
  const labels = sorted.map(t => t.completed_at);
  const data = sorted.map(t => t.duration_seconds ? (t.duration_seconds / 3600).toFixed(1) : 0);
  new Chart(document.getElementById("trendChart"), {{
    type: "line",
    data: {{ labels, datasets: [{{ label: "cycle time (h)", data, borderColor: "#3b82f6", backgroundColor: "rgba(59, 130, 246, 0.1)", fill: true, tension: 0.3 }}] }},
    options: {{ responsive: true, maintainAspectRatio: false, scales: {{ y: {{ beginAtZero: true }} }} }},
  }});
}}

function renderTable(tasks) {{
  const tbody = document.getElementById("taskTable");
  if (tasks.length === 0) {{
    tbody.innerHTML = '<tr><td colspan="6" class="empty">無符合條件的任務</td></tr>';
    return;
  }}
  tbody.innerHTML = tasks.map(t => {{
    const status = t.status || "?";
    const badgeClass = status.includes("完成") ? "done" : status.includes("暫停") ? "paused" : "other";
    return `<tr>
      <td><code>${{t.id || "?"}}</code></td>
      <td>${{t.name || ""}}</td>
      <td><span class="badge ${{badgeClass}}">${{status}}</span></td>
      <td><small>${{t.started_at || "-"}}</small></td>
      <td><small>${{t.completed_at || "-"}}</small></td>
      <td>${{formatDuration(t.duration_seconds)}}</td>
    </tr>`;
  }}).join("");
}}

function refresh() {{
  const tasks = getFilteredTasks();
  // 清除舊圖表
  ["barChart", "pieChart", "trendChart"].forEach(id => {{
    const old = Chart.getChart(id);
    if (old) old.destroy();
  }});
  renderBarChart(tasks);
  renderPieChart(tasks);
  renderTrendChart(tasks);
  renderTable(tasks);
}}

function copyMarkdown() {{
  const tasks = getFilteredTasks();
  const lines = ["| ID | 名稱 | 狀態 | cycle time |", "|---|---|---|---|"];
  tasks.forEach(t => {{
    lines.push(`| ${{t.id || "?"}} | ${{t.name || ""}} | ${{t.status || "?"}} | ${{formatDuration(t.duration_seconds)}} |`);
  }});
  navigator.clipboard.writeText(lines.join("\\n")).then(() => alert("已複製 " + tasks.length + " 筆到剪貼簿"));
}}

document.getElementById("search").addEventListener("input", refresh);
document.getElementById("period").addEventListener("change", refresh);
refresh();
</script>
</body>
</html>"""


# ----------------------------------------------------------------------------
# 主程式
# ----------------------------------------------------------------------------
def main():
    parser = argparse.ArgumentParser(
        description="從 task-report frontmatter 計算 Cycle Time 統計"
    )
    parser.add_argument(
        "--dir",
        default="./report",
        help="task-report 目錄（預設 ./report）"
    )
    parser.add_argument(
        "--format",
        choices=["text", "markdown", "json"],
        default="text",
        help="輸出格式（預設 text）"
    )
    parser.add_argument(
        "--dashboard",
        action="store_true",
        help="產出 self-contained HTML dashboard（取代 --format）"
    )
    parser.add_argument(
        "--output",
        help="dashboard 輸出路徑（搭配 --dashboard，預設 openspec/cycle-time-dashboard.html）"
    )

    args = parser.parse_args()

    if not HAS_YAML:
        print(f"{RED}錯誤{NC}: 缺少 PyYAML，請依 ai-dev-workflow README 建立專屬鎖版 Python 環境", file=sys.stderr)
        return 2

    report_dir = Path(args.dir)
    if not report_dir.is_dir():
        print(f"{RED}錯誤{NC}: 目錄不存在: {report_dir}", file=sys.stderr)
        return 2

    tasks = collect_tasks(report_dir)

    # 計算統計（只算 status 為 ✅ 完成 且 有 started_at + completed_at 的）
    completed_durations = [
        t["duration_sec"] for t in tasks
        if t["status"] == "✅ 完成" and t["duration_sec"] is not None
    ]
    stats = compute_stats(completed_durations)

    if args.format == "text":
        print_text_report(tasks, stats)
    elif args.format == "markdown":
        print(print_markdown_report(tasks, stats))
    elif args.format == "json":
        print(print_json_report(tasks, stats))

    if args.dashboard:
        html = render_dashboard(tasks, stats)
        output = Path(args.output) if args.output else Path("openspec/cycle-time-dashboard.html")
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(html, encoding="utf-8")
        print(f"{GREEN}✓{NC} Dashboard 寫入: {output}", file=sys.stderr)

    return 0


if __name__ == "__main__":
    sys.exit(main())
