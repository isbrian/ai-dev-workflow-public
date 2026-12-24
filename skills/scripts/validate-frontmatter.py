#!/usr/bin/env python3
"""
validate-frontmatter.py — 使用 JSON Schema 驗證 Markdown frontmatter

支援 5 種 schema：
  - task-report    : frontmatter type: task-report
  - phase-report   : frontmatter type: phase-report
  - review-report  : frontmatter type: review（code-review skill 產出）
  - skill          : */SKILL.md
  - reference-doc  : frontmatter type: reference / guide / meta

schema 依「文件自己宣告的 type 欄位」選擇（見 SCHEMA_BY_TYPE）；
無法判斷的文件（無 frontmatter、或 type 未對應任何 schema）會被跳過，不視為錯誤。

另有一組「已知但未納入契約」的 type（見 UNCONTRACTED_TYPES）：它們沒有產出者、
也沒有對應 schema，因此同樣跳過——但會在摘要**明確列出**是哪個 type、幾份、為什麼不驗，
避免「不知道有這回事」的靜默狀態（2026-11-26 裁決，T-021 殘餘 A）。

使用方式：
  validate-frontmatter.py file1.md [file2.md ...]
  validate-frontmatter.py --dir report/
  validate-frontmatter.py --schema task-report file.md

結束代碼：
  0 = 全部通過
  1 = 有驗證錯誤
  2 = 使用方式錯誤 / 缺少依賴
"""

import argparse
import json
import re
import sys
from datetime import datetime, timedelta
from pathlib import Path
from typing import Optional

# jsonschema 與 pyyaml 是選用依賴；缺少時提供友善錯誤
try:
    import jsonschema
    from jsonschema import Draft7Validator
    import yaml
    HAS_DEPS = True
except ImportError:
    HAS_DEPS = False


# ----------------------------------------------------------------------------
# 設定
# ----------------------------------------------------------------------------
SCRIPT_DIR = Path(__file__).resolve().parent
SKILLS_DIR = SCRIPT_DIR.parent
SCHEMAS_DIR = SKILLS_DIR / "schemas"

SCHEMA_FILES = {
    "task-report":   SCHEMAS_DIR / "task-report.schema.json",
    "phase-report":  SCHEMAS_DIR / "phase-report.schema.json",
    "skill":         SCHEMAS_DIR / "skill-frontmatter.schema.json",
    "reference-doc": SCHEMAS_DIR / "reference-doc.schema.json",
    "review-report": SCHEMAS_DIR / "review-report.schema.json",
}

# frontmatter 的 `type` 欄位 → schema
#
# 路由依「文件自己宣告的類型」而不是所在目錄：`report/` 底下同時存在 task-report、
# review（code-review skill 產出）與 analysis-report 三種文件，用目錄當路由會把
# 非任務報告也套上 task-report schema，產生假錯誤。`type` 是各 skill 自己宣告的
# 欄位（REFERENCE §6.1），以它為準才是唯一真相來源。
#
# 只涵蓋「報告家族」——reference-doc 仍以慣例檔名（REFERENCE.md／QUICKSTART.md／
# CHANGELOG.md）判定：那三個檔名的 frontmatter 規格是 skills 套件的共用契約，
# 不該套用到專案內其他只是「type: reference」的說明文件（如 docs/rtk-known-issues.md）。
SCHEMA_BY_TYPE = {
    "task-report":   "task-report",
    "phase-report":  "phase-report",
    "review":        "review-report",
}

# 已知但**未納入 frontmatter 契約**的 type。
#
# 2026-11-26 裁決（T-021 殘餘 A）：這些 type 由「非 skill 產出的工作產物」使用——
# 沒有產出者、沒有對應 schema、也沒有產出流程會維護它們。為沒有 owner 的文件立契約，
# 等於立一個會腐化、沒人更新的 schema（與 T-021 要消滅的漂移同一類問題）。
#
# 所以不建 schema，改為**明確記錄 + 顯性跳過**：掃描時不驗它們，但會在摘要列出
# 「哪個 type、幾份、為什麼不驗」。這比靜默跳過誠實，也比假契約安全。
#
# 若日後真的出現產出者（例如把「專案深度分析」做成一支 skill），再回頭建 schema 並
# 從這個清單移除——schema 是宣告式的，成本很低。
UNCONTRACTED_TYPES = {
    "analysis-report": "非 skill 產出的唯讀分析工作產物，沒有產出者與對應 schema，"
                        "不屬 frontmatter 契約範圍（REFERENCE §6.1）",
}

# 顏色
RED = "\033[0;31m"
GREEN = "\033[0;32m"
YELLOW = "\033[1;33m"
BLUE = "\033[0;34m"
NC = "\033[0m"


# ----------------------------------------------------------------------------
# Frontmatter 解析
# ----------------------------------------------------------------------------
def extract_frontmatter(text: str) -> Optional[dict]:
    """從 Markdown 文字抽取 YAML frontmatter（使用 PyYAML）"""
    if not text.startswith("---"):
        return None

    # 找第二個 --- 行
    lines = text.split("\n")
    if len(lines) < 2:
        return None

    end_idx = None
    for i in range(1, len(lines)):
        if lines[i].rstrip() == "---":
            end_idx = i
            break

    if end_idx is None:
        return None

    fm_text = "\n".join(lines[1:end_idx])

    # 使用 PyYAML 解析（支援巢狀 object 與 list）
    try:
        result = yaml.safe_load(fm_text)
        if not isinstance(result, dict):
            return None
        # 將 date / datetime 轉回 ISO 格式字串（PyYAML 1.1 自動解析）
        return _normalize_dates(result)
    except yaml.YAMLError:
        return None


def _normalize_dates(obj):
    """遞迴將 datetime.date 轉為 ISO 格式字串（保留 datetime 以讓 schema 拒絕錯誤格式）"""
    import datetime
    if isinstance(obj, dict):
        return {k: _normalize_dates(v) for k, v in obj.items()}
    elif isinstance(obj, list):
        return [_normalize_dates(item) for item in obj]
    elif isinstance(obj, datetime.datetime):
        # 保留 ISO 格式（包含 T 分隔符），讓 schema regex 拒絕
        return obj.isoformat()
    elif isinstance(obj, datetime.date):
        return obj.strftime("%Y-%m-%d")
    return obj


# ----------------------------------------------------------------------------
# Schema 自動選擇
# ----------------------------------------------------------------------------
def read_frontmatter_type(file_path: Path) -> Optional[str]:
    """讀出 frontmatter 的 `type` 欄位（讀不到／不是字串回 None）"""
    try:
        text = file_path.read_text(encoding="utf-8")
    except Exception:
        return None
    fm = extract_frontmatter(text)
    if not fm:
        return None
    value = fm.get("type")
    return value if isinstance(value, str) else None


def detect_schema(file_path: Path) -> Optional[str]:
    """根據檔案路徑或 frontmatter 的 `type` 欄位自動選擇 schema

    判定順序：
      1. `SKILL.md` → skill（skill frontmatter 沒有 `type` 欄位，只能靠路徑判斷）
      2. frontmatter 的 `type` → 對應 schema（報告家族的唯一真相來源）
      3. 固定檔名的參考文件（REFERENCE.md / QUICKSTART.md / CHANGELOG.md）→ reference-doc
      4. `report/T-XXX_*` → task-report（type 欄位寫錯時仍要驗得到，不能靜默跳過）
      5. 其他 → None（跳過，不視為錯誤）
    """
    name = file_path.name
    parent = file_path.parent.name
    grand = file_path.parent.parent.name if file_path.parent.parent else ""

    if name == "SKILL.md":
        return "skill"

    doc_type = read_frontmatter_type(file_path)
    if doc_type in SCHEMA_BY_TYPE:
        return SCHEMA_BY_TYPE[doc_type]

    # 相容：固定檔名的參考文件（即使沒有 frontmatter 也套 reference-doc）
    if name in ("REFERENCE.md", "QUICKSTART.md", "CHANGELOG.md"):
        return "reference-doc"

    # 階段報告（openspec/）
    if name.startswith("PROGRESS_REPORT_"):
        return "phase-report"

    # 報告目錄下的 T-XXX 任務報告：即使 type 欄位寫錯也要能被驗到
    if parent == "report" and name.startswith("T-"):
        return "task-report"

    # skills/<skill>/ 底下的巢狀 SKILL.md
    if grand == "skills" and name == "SKILL.md":
        return "skill"

    return None


FUTURE_TIME_FIELDS = ("started_at", "completed_at", "generated_at")
FUTURE_TIME_TOLERANCE = timedelta(minutes=5)


def check_future_timestamps(file_path: Path, fm: dict) -> None:
    """檢查 frontmatter 時間欄位是否晚於現在時間 + 5 分鐘，若是則輸出警告。"""
    threshold = datetime.now() + FUTURE_TIME_TOLERANCE
    for field in FUTURE_TIME_FIELDS:
        value = fm.get(field)
        if not isinstance(value, str):
            continue
        try:
            parsed = datetime.strptime(value, "%Y-%m-%d_%H%M")
        except ValueError:
            continue
        if parsed > threshold:
            print(f"{YELLOW}⚠️ 時間在未來：{file_path} {field}={value}，請用 date 取實際時間{NC}")


# ----------------------------------------------------------------------------
# 驗證單一檔案
# ----------------------------------------------------------------------------
def validate_file(file_path: Path, schema_name: str) -> tuple[bool, list[str]]:
    """驗證單一檔案。回傳 (是否通過, 錯誤訊息清單)"""
    errors = []

    if not file_path.exists():
        return False, [f"檔案不存在: {file_path}"]

    try:
        text = file_path.read_text(encoding="utf-8")
    except Exception as e:
        return False, [f"讀取失敗: {e}"]

    fm = extract_frontmatter(text)
    if fm is None:
        return False, ["缺少 YAML frontmatter（檔案應以 --- 開頭）"]

    check_future_timestamps(file_path, fm)

    schema_path = SCHEMA_FILES[schema_name]
    schema = json.loads(schema_path.read_text(encoding="utf-8"))

    # 執行驗證（為每個檔案建立 validator 實例以綁定 schema）
    validator = Draft7Validator(schema)
    validation_errors = list(validator.iter_errors(fm))
    if validation_errors:
        for err in validation_errors:
            path = ".".join(str(p) for p in err.absolute_path) if err.absolute_path else "(root)"
            errors.append(f"  {path}: {err.message}")
        return False, errors

    return True, []


# ----------------------------------------------------------------------------
# 主程式
# ----------------------------------------------------------------------------
def report_uncontracted(skipped: dict, quiet: bool) -> None:
    """列出「已知但未納入契約」而被跳過的文件。

    明列而非靜默：跳過它們是刻意的（見 UNCONTRACTED_TYPES），但必須看得到
    「哪個 type、幾份、為什麼不驗」，否則就退回「不知道有這回事」的狀態。
    不影響 exit code——它們本來就不在契約範圍內。
    """
    if not skipped:
        return
    print(f"\n{BLUE}ℹ 未納入 frontmatter 契約而跳過（依 REFERENCE §6.1，明列以免靜默）：{NC}")
    for doc_type, paths in sorted(skipped.items()):
        print(f"    - {doc_type} ×{len(paths)}：{UNCONTRACTED_TYPES[doc_type]}")
        if not quiet:
            for p in paths:
                print(f"        {p}")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="驗證 Markdown frontmatter 符合 JSON Schema 規範"
    )
    parser.add_argument("files", nargs="*", help="要驗證的 Markdown 檔案")
    parser.add_argument(
        "--dir",
        action="append",
        help="遞迴驗證目錄（可重複）；會自動選擇 schema"
    )
    parser.add_argument(
        "--schema",
        choices=list(SCHEMA_FILES.keys()),
        help="強制指定 schema（覆蓋自動偵測）"
    )
    parser.add_argument(
        "--quiet", "-q",
        action="store_true",
        help="僅輸出錯誤與最終統計"
    )

    args = parser.parse_args()

    if not HAS_DEPS:
        print(f"{RED}錯誤{NC}: 缺少 Python 套件 'jsonschema' 或 'pyyaml'")
        print("安裝方式: pip install jsonschema pyyaml")
        return 2

    if not args.files and not args.dir:
        print(f"{RED}錯誤{NC}: 請指定檔案或 --dir", file=sys.stderr)
        return 2

    # 收集要驗證的檔案
    targets = []  # list of (path, schema_name)
    skipped_uncontracted = {}  # type -> [paths]（已知但未納入契約者，見 UNCONTRACTED_TYPES）
    for f in args.files:
        path = Path(f)
        schema_name = args.schema or detect_schema(path)
        if schema_name is None:
            doc_type = read_frontmatter_type(path)
            if doc_type in UNCONTRACTED_TYPES:
                skipped_uncontracted.setdefault(doc_type, []).append(path)
                print(f"{BLUE}ℹ{NC} 未納入 frontmatter 契約（type: {doc_type}），跳過：{path}")
            else:
                print(f"{YELLOW}警告{NC}: 無法判斷 {path} 的 schema，跳過")
            continue
        targets.append((path, schema_name))

    for d in args.dir or []:
        dir_path = Path(d)
        if not dir_path.is_dir():
            print(f"{RED}錯誤{NC}: 目錄不存在: {dir_path}", file=sys.stderr)
            return 2
        for path in dir_path.rglob("*.md"):
            schema_name = args.schema or detect_schema(path)
            if schema_name is None:
                doc_type = read_frontmatter_type(path)
                if doc_type in UNCONTRACTED_TYPES:
                    skipped_uncontracted.setdefault(doc_type, []).append(path)
                continue
            targets.append((path, schema_name))

    if not targets:
        report_uncontracted(skipped_uncontracted, args.quiet)
        print(f"{YELLOW}警告{NC}: 沒有可驗證的檔案")
        return 0

    # 執行驗證
    passes = 0
    failures = 0
    total_errors = 0

    if not args.quiet:
        print(f"{BLUE}ℹ{NC} 開始驗證 {len(targets)} 個檔案...\n")

    for path, schema_name in targets:
        passed, errors = validate_file(path, schema_name)
        if passed:
            passes += 1
            if not args.quiet:
                print(f"{GREEN}✓{NC} [{schema_name}] {path}")
        else:
            failures += 1
            total_errors += len(errors)
            print(f"{RED}✗{NC} [{schema_name}] {path}")
            for err in errors:
                print(f"{RED}  {err}{NC}")

    # 統計
    print()
    print("=" * 50)
    print(f"  {GREEN}通過{NC}: {passes}    {RED}錯誤{NC}: {failures}    {YELLOW}錯誤訊息{NC}: {total_errors}")
    print("=" * 50)

    # 已知但未納入契約而被跳過的文件：明確列出，避免「不知道有這回事」的靜默狀態。
    # 不算錯誤（exit code 不受影響）——它們本來就不在契約範圍內。
    report_uncontracted(skipped_uncontracted, args.quiet)

    if failures > 0:
        print(f"\n{RED}✗ 驗證失敗{NC}")
        return 1
    else:
        print(f"\n{GREEN}✓ 全部通過{NC}")
        return 0


if __name__ == "__main__":
    sys.exit(main())
