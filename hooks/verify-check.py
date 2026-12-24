#!/usr/bin/env python3
"""
verify-check.py — 掃描 todo.md 派工單，檢查驗收欄位 + 給改進建議

設計原則（依維護者 2026-08-23 指示）：
  - 不只檢查，還要「判斷執行方向」
  - 給「應補但未填」的警告，而非只是報錯
  - 統計與建議並列

解決方案（v1.1.0 / T-085）：
  - 改用 Python csv 模組解析，徹底解決 IFS='|' 受內含 pipe 干擾問題
  - shell 包裝器（verify-check.sh）只負責呼叫 + 退出碼轉譯
  - 邏輯、訊息、統計全部 python 化

修正（v1.1.1 / 原始私有 repo T-113）：
  - ID 比對從 `T-\d+` 改為 `T-\d+[a-z]?`，修復 T-101a/T-101b/T-097a
    這類字母後綴 ID 從建立以來就被列表比對整條跳過、完全不進入統計的問題

合法值：
  method: none | manual | automated | browser-use
  status: pending | passed | failed | skipped

退出碼：0 = 全部正常，1 = 發現缺漏，2 = 用法錯誤
"""
import csv
import io
import re
import sys
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Optional

VALID_METHODS = {"none", "manual", "automated", "browser-use"}
VALID_STATUSES = {"pending", "passed", "failed", "skipped"}
FILENAME_TS_RE = re.compile(r"_(\d{4}-\d{2}-\d{2}_\d{4})(?=_|\.md$)")
FRONTMATTER_RE = re.compile(r"^---\s*\r?\n(.*?)\r?\n---(?:\s*$|\r?\n)", re.DOTALL)
FM_TIME_LINE_RE = re.compile(r"^(started_at|completed_at|generated_at)\s*:\s*(.*)$")

# 預設不豁免；需要豁免的 repo 請在 todo.md frontmatter 宣告 exempt_ids
def load_exempt_ids(text: str) -> set:
    """只從 todo.md frontmatter 讀取明確宣告的 exempt_ids，未宣告則回傳空集合。

    預設不豁免；需要豁免的 repo 請在 todo.md frontmatter 宣告 exempt_ids。

    格式（YAML list）：
        exempt_ids:
          - T-039
          - T-050
    或（YAML inline）：
        exempt_ids: [T-039, T-050]
    """
    m = re.match(r"^---\s*\n(.*?)\n---", text, re.DOTALL)
    if not m:
        return set()

    fm = m.group(1)
    # 找 exempt_ids 段（支援 list 與 inline 兩種格式；list 最後一項結尾可能無換行）
    list_match = re.search(r"^exempt_ids:\s*\n((?:\s*-\s*[^\n]+(?:\n|\Z))+)", fm, re.MULTILINE)
    if list_match:
        ids = set()
        for line in list_match.group(1).splitlines():
            id_m = re.match(r"\s*-\s*['\"]?(T-\d+[a-z]?)['\"]?", line)
            if id_m:
                ids.add(id_m.group(1))
        return ids

    inline_match = re.search(r"^exempt_ids:\s*\[([^\]]+)\]", fm, re.MULTILINE)
    if inline_match:
        return set(re.findall(r"['\"]?(T-\d+[a-z]?)['\"]?", inline_match.group(1)))

    return set()


@dataclass
class CheckResult:
    missing: list = field(default_factory=list)
    invalid: list = field(default_factory=list)
    legacy: list = field(default_factory=list)
    exempt: list = field(default_factory=list)
    suspicious: list = field(default_factory=list)
    closure_hygiene: list = field(default_factory=list)
    future_reports: list = field(default_factory=list)
    pending: list = field(default_factory=list)
    passed: list = field(default_factory=list)


def has_task_report(report_dir: Path, task_id: str) -> bool:
    """檢查 report_dir 底下是否存在以 <ID>_ 開頭的檔案。"""
    prefix = f"{task_id}_"
    return any(
        entry.is_file() and entry.name.startswith(prefix)
        for entry in report_dir.iterdir()
    )


def check_report_future_times(report_dir: Path, now: Optional[datetime] = None) -> list[str]:
    """掃描 report_dir 下所有 .md 報告，檢查 frontmatter 與檔名時間是否晚於現在。"""
    current = now if now is not None else datetime.now()
    warnings: list[str] = []

    for path in sorted(report_dir.rglob("*.md")):
        if not path.is_file():
            continue
        rel_name = path.relative_to(report_dir).as_posix()

        # 檔名中的 _YYYY-MM-DD_HHmm_（或 _YYYY-MM-DD_HHmm.md）
        for ts_str in FILENAME_TS_RE.findall(path.name):
            try:
                parsed = datetime.strptime(ts_str, "%Y-%m-%d_%H%M")
            except ValueError:
                continue
            if parsed > current:
                warnings.append(
                    f"{rel_name} 檔名時間={ts_str} 晚於現在，請用 date 取實際時間"
                )

        # frontmatter 的 started_at / completed_at / generated_at
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue

        fm_match = FRONTMATTER_RE.match(text)
        if not fm_match:
            continue

        for line in fm_match.group(1).splitlines():
            line_match = FM_TIME_LINE_RE.match(line.strip())
            if not line_match:
                continue
            field_name = line_match.group(1)
            raw_val = re.sub(r"\s+#.*$", "", line_match.group(2).strip()).strip("'\"")
            if not raw_val:
                continue
            try:
                parsed = datetime.strptime(raw_val, "%Y-%m-%d_%H%M")
            except ValueError:
                continue
            if parsed > current:
                warnings.append(
                    f"{rel_name} {field_name}={raw_val} 晚於現在，請用 date 取實際時間"
                )

    return warnings


def _parse_table_row(line: str) -> list[str]:
    """用 csv 模組解析單列 Markdown 表格（處理 \| 跳脫與首尾空框）。"""
    PIPE_PLACEHOLDER = "␁PIPE␁"  # ␁ symbol + PIPE
    line_normalized = line.replace("\\|", PIPE_PLACEHOLDER)
    reader = csv.reader(io.StringIO(line_normalized), delimiter="|")
    try:
        cols = next(reader)
    except StopIteration:
        return []
    cols = [c.replace(PIPE_PLACEHOLDER, "|").strip() for c in cols]
    if cols and cols[0] == "":
        cols = cols[1:]
    if cols and cols[-1] == "":
        cols = cols[:-1]
    return cols


def parse_todo(todo_path: Path) -> CheckResult:
    """用 csv 模組解析 todo.md 表格，收集驗收狀態。"""
    result = CheckResult()

    try:
        text = todo_path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as e:
        print(f"錯誤: 讀取檔案失敗: {e}", file=sys.stderr)
        sys.exit(2)

    # 從 frontmatter 載入明確宣告的 exempt_ids（預設不豁免）
    exempt_ids = load_exempt_ids(text)
    report_dir = todo_path.resolve().parent.parent / "report"
    check_reports = report_dir.is_dir()

    # 動態偵測表頭中的 ID / 狀態 / 說明 欄位索引；找不到時沿用舊固定索引 (0, 1, 3)
    id_idx, status_idx, desc_idx = 0, 1, 3
    for line in text.splitlines():
        if line.lstrip().startswith("|"):
            header_cols = _parse_table_row(line)
            if {"ID", "狀態", "說明"}.issubset(set(header_cols)):
                id_idx = header_cols.index("ID")
                status_idx = header_cols.index("狀態")
                desc_idx = header_cols.index("說明")
                break

    min_hygiene_cols = max(id_idx, status_idx, desc_idx) + 1

    for line in text.splitlines():
        if not re.match(r"^\|\s*T-\d+[a-z]?\s*\|", line):
            continue

        cols = _parse_table_row(line)
        if len(cols) < min_hygiene_cols:
            continue

        raw_id = cols[id_idx]
        if not re.match(r"^T-\d+[a-z]?$", raw_id):
            continue

        status = cols[status_idx].strip()
        desc = cols[desc_idx].strip()

        # 結案衛生檢查（支援 7 欄與 9 欄表格；只警告，不改變 exit code；僅豁免 frontmatter 明確宣告者）
        if "✅" in status and "完成" in status and raw_id not in exempt_ids:
            if "原說明：" in desc or "待做：" in desc:
                result.closure_hygiene.append(
                    f"{raw_id} 結案列殘留開單內容（原說明／待做），請改寫為結案摘要"
                )
            if check_reports and not has_task_report(report_dir, raw_id):
                result.closure_hygiene.append(
                    f"{raw_id} 已完成但沒有執行報告"
                )

        if len(cols) < 9:
            # 欄位不足（7 欄派工單或 partial row，跳過 9 欄驗收統計）
            # 正常驗收工單 9 欄：ID/狀態/需求/說明/類型/重試次數/暫停原因/verify_method/verify_status
            continue

        # 欄位對應（依 9 欄驗收表頭）
        raw_method = cols[7] if len(cols) > 7 else ""
        raw_vstatus = cols[8] if len(cols) > 8 else ""

        method = raw_method.strip()
        vstatus = raw_vstatus.strip()

        # T-068 之前的工單沒 verify 欄位
        if not method and not vstatus:
            result.legacy.append(raw_id)
            continue

        # 部分缺漏
        if not method or not vstatus:
            result.missing.append(f"{raw_id} (method='{method}', status='{vstatus}')")
            continue

        # 合法值檢查
        if method not in VALID_METHODS:
            result.invalid.append(f"{raw_id} (method='{method}' 不合法)")
        if vstatus not in VALID_STATUSES:
            result.invalid.append(f"{raw_id} (status='{vstatus}' 不合法)")

        # 分類
        if method == "none" and vstatus == "skipped":
            result.exempt.append(raw_id)
            if "✅" in status and raw_id not in exempt_ids:
                result.suspicious.append(
                    f"{raw_id} (狀態完成但標 none/skipped，建議改為 manual/passed)"
                )
        elif vstatus == "pending":
            result.pending.append(f"{raw_id} (method={method})")
        elif vstatus == "passed":
            result.passed.append(raw_id)

    if check_reports:
        result.future_reports.extend(check_report_future_times(report_dir))

    return result


def render_report(todo_path: Path, result: CheckResult) -> int:
    """輸出報告，回傳退出碼。"""
    print("=== verify-check.sh 報告 ===")
    print(f"todo 檔案: {todo_path}")
    print()

    exit_code = 0

    # 嚴重問題
    if result.missing or result.invalid:
        print("❌ 嚴重問題（必修）")
        if result.missing:
            print()
            print(f"  ⚠️  缺漏驗收欄位的工單 ({len(result.missing)} 張)：")
            for t in result.missing:
                print(f"    - {t}")
        if result.invalid:
            print()
            print(f"  ⚠️  驗收欄位值不合法 ({len(result.invalid)} 筆)：")
            for t in result.invalid:
                print(f"    - {t}")
        print()
        # 不直接 exit 1，因為 LEGACY 是已知情況
        exit_code = 1

    # 警告
    if result.suspicious:
        print("⚠️  建議改進（已完成工單但標 none/skipped）")
        print("  這些工單狀態為 ✅ 完成，但驗收欄位標 none/skipped")
        print("  建議改為 manual/passed（除非真的是無實質驗收的合併/評估類）")
        print()
        for t in result.suspicious:
            print(f"  - {t}")
        print()

    if result.closure_hygiene:
        print("⚠️  結案衛生警告（已完成工單遺漏結案清理）")
        print("  這些工單狀態為 ✅ 完成，但說明欄仍殘留開單內容或缺少執行報告")
        print()
        for t in result.closure_hygiene:
            print(f"  - {t}")
        print()

    if result.future_reports:
        print("⚠️  報告時間警告（報告時間晚於現在）")
        print("  以下報告的 frontmatter 時間或檔名時間戳記晚於現在，請用 date 取實際時間")
        print()
        for t in result.future_reports:
            print(f"  - {t}")
        print()

    # 既有工單
    if result.legacy:
        print("📜 既有工單（無 verify 欄位，依規格不追溯）")
        print(f"  數量: {len(result.legacy)} 張（T-068 之前）")
        print("  規格：見 docs/specs/verify-spec.md 第四章")
        print()

    # 統計
    print("📊 統計")
    print(f"  已通過驗收 (passed): {len(result.passed)}")
    print(f"  待驗收 (pending):     {len(result.pending)}")
    print(f"  免驗收 (none+skipped): {len(result.exempt)}")
    print(f"  既有工單（不追溯）:   {len(result.legacy)}")
    total_checked = (
        len(result.passed)
        + len(result.pending)
        + len(result.exempt)
        + len(result.legacy)
    )
    print("  ─────────────────────")
    print(f"  總計: {total_checked}")
    print()

    if result.pending:
        print("📋 待驗收工單：")
        for t in result.pending:
            print(f"  - {t}")
        print()

    if (
        exit_code == 0
        and not result.suspicious
        and not result.closure_hygiene
        and not result.future_reports
        and not result.pending
    ):
        print("✅ 全部工單驗收欄位正常，無待辦")

    return exit_code


def main() -> int:
    todo_arg = sys.argv[1] if len(sys.argv) > 1 else "todo/todo.md"
    todo_path = Path(todo_arg)

    if not todo_path.is_file():
        print(f"用法: {sys.argv[0]} [todo.md 路徑]", file=sys.stderr)
        print(f"錯誤: 找不到檔案 '{todo_arg}'", file=sys.stderr)
        return 2

    result = parse_todo(todo_path)
    return render_report(todo_path, result)


if __name__ == "__main__":
    sys.exit(main())
