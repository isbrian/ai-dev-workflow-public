"""todo_table - 派工單表格解析與手術式寫入（供 `ui` 子指令使用）.

模組職責：
  - load_lines / save_lines: 保留 CRLF、BOM、結尾換行的讀寫；原子替換
  - parse_tables: 找出派工表格（表頭同時含 `ID` 與需求欄）
  - edit_cell: 改寫單一儲存格（只開放 需求 / 說明）
  - insert_row: 在錨點列之後插入一行新工單
  - snapshot: 給 UI 用的 JSON 結構

寫入契約：除了目標儲存格（或新增的那一行）以外，檔案其他位元組一律不變。
dispatch skill、grill-tools、verify-check 等各自用 regex 讀 todo.md，
多改一個空白都可能讓它們讀錯。

錨點：前端送「載入時的行號 + 該行原文」。行號上的內容仍相同就直接套用；
否則全檔找完全相同的一行，剛好一行就套用（代表上方有插入、位置移了）；
其餘情況丟 ConflictError（該列在編輯期間被改過）。
"""

import os
import re
import tempfile
from pathlib import Path
from typing import Optional

# GFM：未跳脫的 | 才是欄位分隔（反引號內的 | 也一樣會切欄）
_PIPE = re.compile(r"(?<!\\)\|")
_SEP_CELL = re.compile(r"^\s*:?-+:?\s*$")
_BR = re.compile(r"<br\s*/?>", re.IGNORECASE)
_HEADING = re.compile(r"^#{1,6}\s+(.+?)\s*#*\s*$")
_ID_NUM = re.compile(r"^(.*?)(\d+)$")

REQUIREMENT_COLUMNS = ("需求", "需求／規格")
EDITABLE_COLUMNS = (*REQUIREMENT_COLUMNS, "說明")
DEFAULTS = {"狀態": "待執行", "類型": "實作", "說明": "-", "重試次數": "0", "暫停原因": "-"}


class ConflictError(Exception):
    """錨點列在編輯期間被改過，或全檔有多個相同列，無法安全套用。"""


# ──────────────────────────────────────────────────────────
# 讀寫
# ──────────────────────────────────────────────────────────

def split_lines(text: str) -> list[str]:
    """只以 \\n 切行並保留行尾（str.splitlines 會連 \\u2028 等字元一起切）。"""
    parts = text.split("\n")
    lines = [p + "\n" for p in parts[:-1]]
    if parts[-1]:
        lines.append(parts[-1])
    return lines


def load_lines(path: Path) -> list[str]:
    return split_lines(path.read_bytes().decode("utf-8"))


def save_lines(path: Path, lines: list[str]) -> None:
    """先寫同目錄暫存檔再 os.replace，避免寫到一半被其他程式讀到。

    path 是 symlink 時寫入它指向的檔案；直接 replace 會把 symlink 換成一般檔，
    兩邊內容從此分岔。
    """
    target = path.resolve()
    fd, tmp = tempfile.mkstemp(dir=str(target.parent), prefix=f".{target.name}.", suffix=".tmp")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write("".join(lines).encode("utf-8"))
        os.chmod(tmp, target.stat().st_mode & 0o777)
        os.replace(tmp, target)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


# ──────────────────────────────────────────────────────────
# 解析
# ──────────────────────────────────────────────────────────

def _split_ending(line: str) -> tuple[str, str]:
    body = line.rstrip("\r\n")
    return body, line[len(body):]


def _cell_spans(body: str) -> Optional[list[tuple[int, int]]]:
    """回傳每格在 body 內的 (start, end)，不含兩側的 |。不是表格列回 None。"""
    if not body.lstrip().startswith("|"):
        return None
    pipes = [m.start() for m in _PIPE.finditer(body)]
    spans = [(pipes[i] + 1, pipes[i + 1]) for i in range(len(pipes) - 1)]
    tail = len(body.rstrip())
    if pipes[-1] != tail - 1:  # 沒有結尾的 |，最後一格延伸到行尾
        spans.append((pipes[-1] + 1, tail))
    return spans


def _is_separator(body: str) -> bool:
    spans = _cell_spans(body)
    return bool(spans) and all(_SEP_CELL.match(body[a:b]) for a, b in spans)


def to_display(raw_cell: str) -> str:
    return _BR.sub("\n", raw_cell.strip()).replace("\\|", "|")


def to_markdown(value: str) -> str:
    value = value.replace("\r\n", "\n").replace("\r", "\n").strip()
    return value.replace("|", "\\|").replace("\n", "<br>")


def _normalize(value: str) -> str:
    return value.replace("\r\n", "\n").replace("\r", "\n").strip()


def _suggest_id(all_ids: list[str], base_ids: list[str]) -> str:
    """取 base_ids 中第一個「結尾是數字」的 ID，在同前綴裡找最大號 +1，位數補齊。"""
    for base in base_ids:
        m = _ID_NUM.match(base)
        if not m:
            continue
        prefix, digits = m.groups()
        nums = [int(x.group(2)) for x in map(_ID_NUM.match, all_ids)
                if x and x.group(1) == prefix]
        return f"{prefix}{max(nums) + 1:0{len(digits)}d}"
    return ""


def parse_tables(lines: list[str]) -> list[dict]:
    """找出所有派工表格。程式碼區塊內的內容與非派工表格都略過。"""
    tables: list[dict] = []
    heading = ""
    in_fence = False
    i, n = 0, len(lines)
    while i < n:
        body, _ = _split_ending(lines[i])
        if body.lstrip().startswith(("```", "~~~")):
            in_fence = not in_fence
        if in_fence:
            i += 1
            continue
        m = _HEADING.match(body.strip())
        if m:
            heading = m.group(1)
        spans = _cell_spans(body)
        if not (spans and i + 1 < n and _is_separator(_split_ending(lines[i + 1])[0])):
            i += 1
            continue

        header = [body[a:b].strip() for a, b in spans]
        sep = _split_ending(lines[i + 1])[0]
        rows = []
        j = i + 2
        while j < n:
            row_body, _ = _split_ending(lines[j])
            row_spans = _cell_spans(row_body)
            if row_spans is None:
                break
            rows.append({
                "line": j,
                "raw": row_body,
                "cells": [to_display(row_body[a:b]) for a, b in row_spans],
                "ok": len(row_spans) == len(header),
            })
            j += 1

        if "ID" in header and any(name in header for name in REQUIREMENT_COLUMNS):
            tables.append({
                "heading": heading,
                "header": header,
                "sep_line": i + 1,
                "sep_raw": sep,
                "rows": rows,
            })
        i = j

    # 欄位數不符的列，ID 格通常仍完整，照樣取出：避免建議或新增出重複 ID
    for t in tables:
        id_col = t["header"].index("ID")
        for r in t["rows"]:
            r["id"] = r["cells"][id_col] if id_col < len(r["cells"]) else ""
    all_ids = [r["id"] for t in tables for r in t["rows"]]
    for t in tables:
        ids = [r["id"] for r in t["rows"]]
        for k, r in enumerate(t["rows"]):
            r["suggest_id"] = _suggest_id(all_ids, ids[k::-1])
        t["suggest_id"] = _suggest_id(all_ids, ids)
    return tables


def snapshot(path: Path) -> dict:
    """deprecated: 多 repo 版請改用 workspace.workspace_snapshot（會逐 repo 容錯）。"""
    return {"file": str(path), "tables": parse_tables(load_lines(path))}


# ──────────────────────────────────────────────────────────
# 寫入
# ──────────────────────────────────────────────────────────

def _locate(lines: list[str], line: int, raw: str) -> int:
    if 0 <= line < len(lines) and _split_ending(lines[line])[0] == raw:
        return line
    hits = [k for k, l in enumerate(lines) if _split_ending(l)[0] == raw]
    if len(hits) == 1:
        return hits[0]
    raise ConflictError("這一列在你編輯時被其他程式改過")


def _find_table(tables: list[dict], idx: int) -> tuple[dict, Optional[dict]]:
    """回傳 (表格, 列)；idx 是分隔列時列為 None。"""
    for t in tables:
        if t["sep_line"] == idx:
            return t, None
        for r in t["rows"]:
            if r["line"] == idx:
                return t, r
    raise ConflictError("這一列已不在派工表格內")


def edit_cell(lines: list[str], line: int, raw: str, column: str, value: str) -> bool:
    """改寫單一儲存格，保留該格原本的前後空白。值沒變回 False（不必寫檔）。"""
    if column not in EDITABLE_COLUMNS:
        raise ValueError(f"「{column}」欄不開放編輯")
    if column in REQUIREMENT_COLUMNS and not _normalize(value):
        raise ValueError("需求不可空白")
    idx = _locate(lines, line, raw)
    table, row = _find_table(parse_tables(lines), idx)
    if row is None or column not in table["header"]:
        raise ValueError(f"這個表格沒有「{column}」欄")
    if not row["ok"]:
        raise ValueError("這一列欄位數和表頭不符，請直接改 md")

    body, ending = _split_ending(lines[idx])
    a, b = _cell_spans(body)[table["header"].index(column)]
    cell = body[a:b]
    if to_display(cell) == _normalize(value):
        return False
    if cell.strip():
        lead = cell[:len(cell) - len(cell.lstrip())]
        trail = cell[len(cell.rstrip()):]
    else:
        lead = trail = " "
    lines[idx] = body[:a] + lead + to_markdown(value) + trail + body[b:] + ending
    return True


def insert_row(lines: list[str], line: int, raw: str, fields: dict) -> int:
    """在錨點列（或分隔列＝表格最上方）之後插入新工單，回傳新行的行號。"""
    new_id = _normalize(str(fields.get("ID", "")))
    if not new_id:
        raise ValueError("ID 不可空白")
    if "|" in new_id or "\n" in new_id:
        raise ValueError("ID 不可含 | 或換行")
    if not _normalize(str(fields.get("需求", ""))):
        raise ValueError("需求不可空白")

    idx = _locate(lines, line, raw)
    tables = parse_tables(lines)
    table, _ = _find_table(tables, idx)
    existing = {r["id"] for t in tables for r in t["rows"]}
    if new_id in existing:
        raise ValueError(f"ID {new_id} 已存在")

    cells = []
    for name in table["header"]:
        source = "需求" if name in REQUIREMENT_COLUMNS else name
        value = to_markdown(str(fields.get(source, ""))) if name in ("ID", "類型", *REQUIREMENT_COLUMNS, "說明") else ""
        cells.append(value or DEFAULTS.get(name, "-"))

    body, ending = _split_ending(lines[idx])
    if not ending:  # 錨點是檔案最後一行且沒有換行
        crlf = any(l.endswith("\r\n") for l in lines)
        lines[idx] = body + ("\r\n" if crlf else "\n")
    lines.insert(idx + 1, "| " + " | ".join(cells) + " |" + ending)
    return idx + 1
