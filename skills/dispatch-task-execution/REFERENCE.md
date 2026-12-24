---
title: dispatch-task-execution 工具與演算法參考手冊
description: dispatch-tools.py CLI 詳解、路徑與 Scope 演算法虛擬碼、37 項測試明細與 P2/P3 演進紀錄
type: reference
scope: ~/.claude/skills/dispatch-task-execution/
audience: 採用 dispatch-task-execution 的團隊、Tech Lead、Skill 維護者
version: 1.12.0
last_reviewed: 2026-11-30
machine_parsable: true
---

# dispatch-task-execution 工具與演算法參考手冊

> 本檔案由 [SKILL.md](./SKILL.md) 拆出（T-065），收錄 [`scripts/dispatch-tools.py`](./scripts/dispatch-tools.py) 的詳細 CLI 用法、路徑與 Scope 解析演算法虛擬碼、37 項自我測試明細與 P2/P3 歷史觀察紀錄，供維護者與編排整合查閱；日常派工執行規則以 [SKILL.md](./SKILL.md) 為準。

## Helper Scripts

v1.1.1 提供 [`scripts/dispatch-tools.py`](scripts/dispatch-tools.py) 作為契約的參考實作，涵蓋派工單解析、frontmatter 解析、資訊聚合、輕量 scope 查詢等子指令。

### CLI 一覽

```
$ dispatch-tools.py --help
usage: dispatch-tools.py [-h] [--version] {resolve,parse,info,scope,test,ui,services} ...

Helper utilities for dispatch-task-execution skill v1.3.1

positional arguments:
  {resolve,parse,info,scope,test,ui,services}
    resolve             Resolve the dispatch file path
    parse               Parse frontmatter from a dispatch file
    info                Combined: resolve + parse + derived values, output as JSON
    scope               Lightweight scope check (dispatch_file + scope + default_branch)
    test                Run self-tests
    ui                  Edit the dispatch file in a local browser UI
    services            List the repos in the workspace (P3.4)
```

### 7 個子指令

#### `resolve` — 解析派工單路徑

```bash
$ dispatch-tools.py resolve
<專案目錄>/TEST連續作業/todo/todo.md  # [🏠 本地路徑]

$ cd services/auth && ../../scripts/dispatch-tools.py resolve
<專案目錄>/TEST連續作業/services/auth/todo/todo.md  # [🏠 本地路徑]

$ DISPATCH_FILE=/custom/path/todo.md dispatch-tools.py resolve
/custom/path/todo.md

$ dispatch-tools.py resolve --json
{"dispatch_file": "/path/to/todo.md", "scope": {...}}
```

#### `parse` — 解析 frontmatter

```bash
$ dispatch-tools.py parse todo/todo.md
{'scope': {'type': 'monorepo', 'service': 'auth'}, 'default_branch': 'main'}

$ dispatch-tools.py parse todo/todo.md --json
{"scope": {"type": "monorepo", "service": "auth"}, "default_branch": "main"}
```

#### `info` — 解析 + 聚合所有設定

```bash
$ dispatch-tools.py info
{
  "dispatch_file": "/path/to/todo/todo.md",
  "scope": {"type": "monorepo", "service": "auth", "repo": null, "source": "path"},
  "default_branch": "develop",
  "report_dir": "./report/auth/",
  "git_root": "/path/to/repo",
  "env": {"DISPATCH_FILE": null, "DISPATCH_PATHS": null, "DEFAULT_BRANCH": null}
}
```

#### `scope` — 輕量查詢（shell 友善）

```bash
$ dispatch-tools.py scope
type: monorepo
service: auth
repo: (null)
source: path
default_branch: develop
report_dir: ./report/auth/

# Shell eval 模式（輸出 KEY=value）
$ eval $(dispatch-tools.py scope --shell)
$ echo $scope_type
monorepo
$ echo $default_branch
develop

# 詳細模式（含 git_root、原始 path/frontmatter scope）
$ dispatch-tools.py scope --verbose
```

#### `test` — 執行自我測試

```bash
$ dispatch-tools.py test
Running dispatch-tools.py self-tests...

  ✅ Single repo (backward compat)
  ... (37 個測試)
Results: 37 passed, 0 failed
```

#### `ui` — 派工單 HTML 編輯介面（v1.2.0）

```bash
$ dispatch-tools.py ui                     # 依 resolve 規則找 todo.md，開瀏覽器
$ dispatch-tools.py ui --file path/todo.md # 指定檔案
$ dispatch-tools.py ui --no-browser --port 8791
派工單編輯介面：http://127.0.0.1:8791/?t=<隨機 token>
編輯檔案：/path/to/todo/todo.md
按 Ctrl+C 結束
```

- **`todo.md` 仍是正本**：介面只讀寫 md。AI、hooks、grill-tools 照舊直接讀寫 md，不需要改。
- 介面上可以：
  - 用表格呈現派工單，欄位跟 md 表頭相同。
  - 點擊**需求**和**說明**格直接編輯。Enter 換行，存檔時轉成 `<br>`；`|` 會自動跳脫。
  - 在任一列後面或表格最上方**插入工單**。ID 會依前一列建議下一號，狀態、重試次數、暫停原因自動帶預設值。
- **派工表格**的定義是表頭同時含 `ID` 和 `需求` 欄。其他表格、文字、程式碼區塊都不顯示，也不會被改到。
- **手術式寫入**：只改目標儲存格，或只新增那一行，其他位元組完全不變。
- **錨點**：前端送出載入時的行號和該行原文。
  - 那一行的位置變了，伺服器會依原文找回。
  - 那一行的內容被改過，回 409。前端會重新載入，並保留使用者的草稿。
- 欄位數和表頭不符的列（通常是內容有沒跳脫的 `|`）一律唯讀，顯示整行原文。
- **安全**：
  - 只綁 `127.0.0.1`。
  - 所有 API 都要帶 `X-Token` 標頭，token 是啟動時隨機產生的。
  - 檢查 `Host`，防 DNS rebinding。
  - 儲存格內容一律以純文字渲染。
- 只用 Python 標準庫，不需要安裝任何套件（不需要 PyYAML）。

#### `services` — 列出 workspace 的 repo（v1.9.0）

```bash
$ dispatch-tools.py services
工作區：~/.claude/workspace.yaml

  ai-dev-workflow
    路徑：~/Documents/專案/ai-dev-workflow
    派工單：~/Documents/專案/ai-dev-workflow/todo/todo.md（有）
    工單數：10
      ✅ 完成：9
      待執行：1

$ dispatch-tools.py services --json
```

- `path` 在這台主機不存在的 repo（v1.9.1）：印 `路徑：<path>（不存在）`、不印派工單那一行，列完後多一行 `⚠️ N 個 repo 的路徑在這台主機上不存在…` 提示；`--json` 每筆有 `path_exists`。
- 退出碼仍是 0：外接硬碟沒掛載是正常狀態，列表不該失敗；健康檢查交給 `scripts/verify-environment.sh`（逐 repo 印 `ok`／`missing`／`warn`）。

#### `ui --workspace` — 全區工單介面（v1.9.0）

```bash
$ dispatch-tools.py ui --workspace                # 用 WORKSPACE_CONFIG / ~/.claude/workspace.yaml
$ dispatch-tools.py ui --workspace-file path.yaml  # 指定 workspace 檔
派工單編輯介面：http://127.0.0.1:8791/?t=<隨機 token>
工作區（2 個 repo）：
  - ai-dev-workflow：~/Documents/專案/ai-dev-workflow/todo/todo.md
  - 原始私有 repo：~/Documents/專案/原始私有 repo/todo/todo.md
按 Ctrl+C 結束
```

- 介面頂端是 **repo 頁籤**，每個頁籤顯示 repo 名與「N 未完成」數（狀態不是 `✅ 完成` 的列都算，含暫停與進行中）；只有一個 repo 時不顯示頁籤列。
- 一次載入所有 repo 的派工單，切換頁籤不再重新請求。
- **寫入互相隔離**：改 A repo 不會動到 B repo 的任何位元組；每個 repo 各有自己的寫入鎖。
- 某個 repo 沒有 `todo/todo.md` 時，頁籤標示「無派工單」，該頁唯讀。
- 某個 repo 的 `path` 在這台主機不存在時（v1.9.1），頁籤標示「路徑不存在」，內文提示改 `path` 或檢查外接硬碟；啟動訊息該 repo 後面也會加「（路徑不存在）」。
- `workspace.yaml` 的 schema 見上方「跨專案使用情境 → `workspace.yaml` schema」。
- **需要 PyYAML**（解析 workspace.yaml）。缺少時 CLI 會明確報錯；建議依下方「依賴與安裝」建立 ai-dev-workflow 專屬鎖版環境，不直接修改全域 Python 套件。

### 整合範例（給 `skill-orchestration` 或 shell 腳本用）

> `skill-orchestration` 公開版未收錄，見 [skills/REFERENCE.md §9](../REFERENCE.md#9-skill-契約)。

```bash
# 取得派工單路徑
DISPATCH_FILE=$(./scripts/dispatch-tools.py resolve --cwd "$PWD")

# 取得 default_branch
DEFAULT_BRANCH=$(./scripts/dispatch-tools.py info --cwd "$PWD" | python3 -c "import sys, json; print(json.load(sys.stdin)['default_branch'])")

# 取得 scope.service（給 monorepo 環境）
SERVICE=$(./scripts/dispatch-tools.py scope --shell --cwd "$PWD" | grep SCOPE_SERVICE | cut -d= -f2)
```

### 依賴與安裝

| 依賴 | 用途 | 安裝 |
|------|------|------|
| Python 3.8+ | 標準函式庫模式（`resolve`／單檔 `ui`）的最低支援版本；開發標準環境為 3.11（見下方） | 內建 |
| PyYAML | `parse`、`info` 的 frontmatter 解析，以及 workspace 模式 | ai-dev-workflow 專屬鎖版環境（見下方） |
| `git` CLI | `find_git_root` 主路徑（缺時 fallback 向上搜尋 `.git/`）| `xcode-select --install` |

T-022 標準開發環境使用 Python 3.11、uv 0.9.2 以上及 repo 根目錄的 `uv.lock`。先從 ai-dev-workflow 根目錄明確執行：

```bash
env -u VIRTUAL_ENV -u UV_PROJECT -u UV_PROJECT_ENVIRONMENT uv sync --locked --python 3.11 --no-python-downloads --no-build
./scripts/verify-environment.sh --strict-python
.venv/bin/python -B skills/dispatch-task-execution/scripts/dispatch-tools.py test
```

跨專案呼叫時，將解譯器及腳本均指定為 ai-dev-workflow 根目錄下的絕對路徑，保留呼叫端原本的工作目錄與工單解析語意。不要使用其他專案的 uv 環境，也不要為了解決依賴缺失而直接安裝全域套件。既有相容 Python 環境及單檔 UI 不強制使用 uv；安全 Hooks 與 Workflow Mirror 亦不切換至此環境。

## 演算法規格

本節為 `dispatch-tools.py` 的演算法虛擬碼，給其他實作者（`skill-orchestration`、自訂 wrapper）對照。

### 派工單解析虛擬碼

```python
def resolve_dispatch_file(cwd: Path) -> Path:
    """依優先序解析派工單路徑（v1.1.0+ 含 DISPATCH_PATHS）"""
    # Priority 1: DISPATCH_PATHS 環境變數（v1.1.0+，逗號分隔）
    if paths := os.environ.get("DISPATCH_PATHS"):
        for entry in paths.split(","):
            entry = entry.strip()
            if not entry:
                continue
            p = Path(entry).expanduser()
            if not p.exists():
                continue
            # 目錄 entry 自動補 todo.md
            if p.is_dir():
                p = p / "todo.md"
            if p.exists():
                return p.resolve()
        # 全部缺失，繼續往下

    # Priority 2: DISPATCH_FILE 環境變數（最高單一優先，失敗應 raise）
    if env := os.environ.get("DISPATCH_FILE"):
        path = Path(env).expanduser().resolve()
        if not path.exists():
            raise FileNotFoundError(f"DISPATCH_FILE={env} 不存在")
        return path

    # Priority 3-4: 自動搜尋（cwd 最近層 → 向上至 git root）
    git_root = find_git_root(cwd)
    current = cwd.resolve()

    while True:
        candidate = current / "todo" / "todo.md"
        if candidate.exists():
            return candidate
        if git_root and current == git_root:
            break
        if current.parent == current:  # filesystem root
            break
        current = current.parent

    raise FileNotFoundError("找不到派工單（F1 致命）")
```

### `find_git_root` 虛擬碼（v1.1.1 嚴格化）

```python
def find_git_root(start: Path) -> Optional[Path]:
    """v1.1.1: fallback 嚴格化，只接受 .git/ 目錄，不接受檔案型 .git"""
    # Priority 1: git rev-parse（處理 worktree、submodule、gitfile）
    try:
        result = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            cwd=start, capture_output=True, text=True, check=True,
        )
        return Path(result.stdout.strip()).resolve()
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass  # git CLI 失敗或不存在，fallback

    # Priority 2: 向上搜尋 .git/ 目錄（v1.1.1 嚴格化）
    current = start.resolve()
    while current != current.parent:
        if (current / ".git").is_dir():   # v1.1.1: was (current / ".git").exists()
            return current
        current = current.parent
    return None
```

### 設定值解析優先序

| 設定 | 優先序（高到低） |
|------|----------------|
| `default_branch` | `DEFAULT_BRANCH` env > frontmatter `default_branch` > `develop` |
| `report_dir` | `REPORT_DIR` env > frontmatter `report_dir` > 自動計算 |
| `report_dir` 自動計算 | monorepo + service → `./report/{service}/`，否則 `./report/` |
| `spec_dir` | `SPEC_DIR` env > `todo/spec/` |
| `branch_prefix` | `BRANCH_PREFIX` env > `feature/` |
| `workspace_config` | 環境變數 `WORKSPACE_CONFIG` 的值（未設時為字串 `workspace.yaml`）。**實際解析到的路徑看 `workspace.file`** |
| `workspace` | `WORKSPACE_CONFIG` env > `~/.claude/workspace.yaml` > `cwd/workspace.yaml`（回傳 `{file, repos, error}`）|
| `retry_limit` | `RETRY_LIMIT` env > `3` |
| `dispatch_file` | `DISPATCH_FILE` env > `DISPATCH_PATHS` env > `cwd/todo/todo.md` > 向上搜尋 |

### Git Root 偵測策略

1. **主要**：`git rev-parse --show-toplevel`（處理 worktree、submodule、gitfile）
2. **Fallback**（v1.1.1 嚴格化）：向上搜尋 `.git/` 目錄（`.is_dir()` 而非 `.exists()`，不依賴 git CLI）

### Scope 推導規則

| 路徑結構 | scope.type | service |
|---------|-----------|---------|
| `git_root/todo/todo.md` | `single-repo` | `null` |
| `git_root/todo/<name>.md` | `single-repo` | `<name>`（v1.0.1 修正：sub-dispatch 模式）|
| `git_root/services/{name}/todo/todo.md` | `monorepo` | `{name}` |
| `git_root/repos/{name}/todo/todo.md` | `monorepo` | `{name}` |
| 任何其他相對路徑下的 `todo/todo.md` | `monorepo` | 末段目錄名 |

### Scope Merge（P2）

`merge_scope(frontmatter_scope, path_scope)` 規則：

- frontmatter 有 `type` → 用 frontmatter 的 `type`
- frontmatter 有 `service` → 用 frontmatter 的 `service`
- frontmatter 有 `repo` → 用 frontmatter 的 `repo`
- 任一欄位 frontmatter 缺 → fallback 至 path-derived
- 全部 frontmatter 都給 → `scope.source = "frontmatter"`
- 部分或全無 frontmatter → `scope.source = "path"`

### 失敗語意

| 失敗情境 | 錯誤型別 | 對應 F 等級 |
|---------|---------|------------|
| `DISPATCH_FILE` 指向不存在 | `FileNotFoundError` | F6 設定錯誤 |
| `WORKSPACE_CONFIG` 指向不存在 | `FileNotFoundError` | F6 設定錯誤 |
| `workspace.yaml` YAML 語法或 schema 不符 | `ValueError` | F6 設定錯誤 |
| 缺 PyYAML（解析 workspace.yaml） | `RuntimeError` | F6 設定錯誤 |
| 向上搜尋後仍找不到 | `FileNotFoundError` | F1 致命 |
| frontmatter YAML 解析失敗 | `ValueError` | F6 設定錯誤 |
| PyYAML 未安裝（`parse` 時） | `RuntimeError` | — |

## 測試案例

37 個自動測試案例，執行 `dispatch-tools.py test` 一鍵驗證（下表列到 #26，v1.3.0 之後新增的見「測試演進」）：

| # | 場景 | 階段 | 輸入 | 預期 | F 等級 |
|---|------|------|------|------|--------|
| 1 | 單 repo | v1.0 | `cwd=git_root` | 回傳 `root/todo/todo.md` | — |
| 2 | Monorepo | v1.0 | `cwd=services/auth` | 回傳 `auth/todo/todo.md`（最近層）| — |
| 3 | 環境變數覆寫 | v1.0 | `DISPATCH_FILE=path` | 回傳該 path（無論 cwd）| — |
| 4 | 環境變數指向不存在 | v1.0 | `DISPATCH_FILE=missing` | `FileNotFoundError` | F6 |
| 5 | 找不到派工單 | v1.0 | 無 `todo/` | `FileNotFoundError` | F1 |
| 6 | Frontmatter 解析（有效）| v1.0 | 有效 YAML | 回傳 parsed dict | — |
| 7 | Frontmatter 缺失 | v1.0 | 無 `---` 區塊 | 回傳 `{}` | — |
| 8 | Frontmatter 無效 | v1.0 | YAML 錯誤 | `ValueError` | F6 |
| 9 | 資訊聚合 | v1.0 | env + frontmatter 同時存在 | env 優先 | — |
| 10 | Scope 合併：frontmatter 勝 | v1.0 | frontmatter 有完整 scope | frontmatter 全勝 | — |
| 11 | Scope 合併：path fallback | v1.0 | 無 frontmatter scope | path-derived 全套 | — |
| 12 | Scope 合併：部分 frontmatter | v1.0 | frontmatter 只有 type | type 來自 fm、其他 fallback | — |
| 13 | Scope 子指令輸出 | v1.0 | 有 frontmatter 的 dispatch | 回傳合併後 scope + scope_source | — |
| 14 | Sub-dispatch in todo/ | v1.0.1 | `todo/cms.md` | scope.service=cms, type=single-repo | — |
| 15 | git_root from path.parent | v1.0.1 | `DISPATCH_FILE` 跨目錄 | git_root 從 path.parent 算 | — |
| 16 | DISPATCH_PATHS first match wins | v1.1.0 | 多個 entry | 第一個存在者勝出 | — |
| 17 | DISPATCH_PATHS accepts dir entries | v1.1.0 | 目錄 entry | 自動補 `todo.md` | — |
| 18 | DISPATCH_PATHS all missing → fallback | v1.1.0 | 全部不存在 | fall through 至既有搜尋 | — |
| 19 | find_git_root strict (rejects .git file) | v1.1.1 | `.git` 為檔案 | `find_git_root` 回傳 `None` | — |
| 20 | ui：只解析派工表格 | v1.2.0 | 多表格、依賴表、程式碼區塊、`\|`、`<br>`、破損列 | 只回傳表頭含 ID+需求 的表格；破損列 `ok=false` | — |
| 21 | ui：手術式改格 | v1.2.0 | LF／CRLF 各一 | 只有目標行變動；改回原值逐位元組相同 | — |
| 22 | ui：拒絕不可編輯 | v1.2.0 | 改狀態、改破損列、需求空白 | `ValueError` | — |
| 23 | ui：錨點位移／衝突 | v1.2.0 | 上方插行、同列被改 | 位移可找回；同列被改 `ConflictError` | — |
| 24 | ui：插入工單 | v1.2.0 | 7 欄／10 欄、最上方、無結尾換行 | 依表頭補預設值；重複 ID 等被拒 | — |
| 25 | ui：寫入 symlink | v1.2.0 | todo.md 是 symlink | 寫進目標檔，symlink 保留 | — |
| 26 | ui：伺服器 | v1.2.0 | token、Host、GET、POST、舊錨點、目錄不可寫 | 403／200／409／400／500 | — |

**執行測試**：

```bash
./scripts/dispatch-tools.py test
```

**預期輸出**：

```text
Running dispatch-tools.py self-tests...

  ✅ Single repo (backward compat)
  ... (37 個)
Results: 37 passed, 0 failed
```

**測試演進**：

| 版本 | 新增 | 累計 |
|------|------|------|
| v1.0.0 | 9 個（單 repo / monorepo / env 覆寫 / frontmatter / info / 4 個 P2 scope）| 13/13 |
| v1.0.1 | 2 個（sub-dispatch、git_root from path.parent）| 15/15 |
| v1.1.0 | 3 個（DISPATCH_PATHS 三情境）| 18/18 |
| v1.1.1 | 1 個（find_git_root strict）| 19/19 |
| v1.2.0 | 7 個（ui：解析、改格、規則、錨點、插入、symlink、伺服器）| 26/26 |
| v1.3.0 | 9 個（workspace：解析、schema、查找優先序、snapshot、寫入隔離、services、info/scope、壞 repo 隔離、todo containment）| 35/35 |
| v1.3.1 | 1 個（workspace：repo 路徑不存在的標示）| 36/36 |
| T-019 | 1 個（派工表格需求欄位別名相容性）| 37/37 |

T-022 已使用專案鎖版 Python 3.11 環境重新驗證全部 37 項自我測試，37/37 通過。

**手動驗證指令**：

```bash
# 1. 從 repo root 解析
./scripts/dispatch-tools.py resolve

# 2. 從子目錄向上搜尋
cd services/auth/ && ../../scripts/dispatch-tools.py resolve

# 3. 環境變數覆寫
DISPATCH_FILE=/custom/path/todo.md ./scripts/dispatch-tools.py resolve

# 4. DISPATCH_PATHS 替代位置（v1.1.0+）
DISPATCH_PATHS=dispatch.md,.dispatch/todo.md ./scripts/dispatch-tools.py resolve

# 5. 聚合資訊
./scripts/dispatch-tools.py info  # info 本身輸出 JSON；不接受 --json
```

## P2 觀察記錄（2026-06-16 完成）

本節記錄 P2 觀察期的 11 個使用情境、發現的痛點、已實施的修正與對 P3 的推薦。

### 11 個使用情境結果

| # | 情境 | 結果 | 評估 |
|---|------|------|------|
| 1 | 從 `services/auth` 解析 | ✅ auth/todo/todo.md | 最近層優先正確 |
| 2 | 從 `services/cms` 解析 | ✅ cms/todo/todo.md | monorepo 自動偵測 |
| 3 | `DISPATCH_FILE` 環境變數覆寫 | ✅ 採用 env var | CI 友善 |
| 4 | `DISPATCH_FILE` 指向不存在 | ✅ `FileNotFoundError` | F6 設定錯誤觸發 |
| 5 | 跨多層目錄向上搜尋 | ✅ repo root 的 todo.md | 向上搜尋正確 |
| 6 | worktree 內派工單 | ✅ worktree 優先 | git_root 正確 |
| 7 | submodule 內派工單 | ✅ submodule 優先 | git rev-parse 正確 |
| 8 | 派工單無 frontmatter | ✅ 視為 single-repo | 向後相容 |
| 9 | 派工單有部分 frontmatter | ✅ 部分 frontmatter 勝 | P2 merge 邏輯正確 |
| 10 | 派工單完全 frontmatter | ✅ frontmatter 全勝 | P2 merge 邏輯正確 |
| 11 | 派工單 `todo/cms.md`（sub-dispatch）| ✅ scope.service=cms | v1.0.1 修正 |

### 4 個痛點與 P3 候選啟動

| # | 痛點 | P3 候選 | 啟動時機 | 狀態 |
|---|------|---------|---------|------|
| 1 | monorepo 內 cross-service 依賴 | P3.1 `workspace.yaml` | 1-2 月觀察 + 至少 1 個真實 multi-repo 需求 | ✅ v1.9.0 解決 |
| 2 | 派工單只能放 `todo/todo.md` | P3.2 `DISPATCH_PATHS` | 低成本高覆蓋 | ✅ v1.1.0 解決 |
| 3 | 派工單需 CI 顯式覆寫 | P3.2 涵蓋 | — | ✅ v1.1.0 涵蓋 |
| 4 | `find_git_root` 接受隨機 `.git` 檔案 | P3.3 `find_git_root` 嚴格化 | 痛點明確，patch 等級 | ✅ v1.1.1 解決 |

### P3 整體狀態

| P3 ID | 項目 | 工時 | 對應版本 | 狀態 |
|-------|------|------|---------|------|
| P3.1 | `workspace.yaml` schema + 解析 | 1+ 週 | v1.9.0 | ✅ 完成 |
| P3.2 | `DISPATCH_PATHS` 環境變數 | 0.5 天 | v1.1.0 | ✅ 完成 |
| P3.3 | `find_git_root` 嚴格化 | 0.5 天 | v1.1.1 | ✅ 完成 |
| P3.4 | `services` 子指令 | 1 天 | v1.9.0 | ✅ 完成 |
| P3.5 | SKILL.md 補完 | 1-2 小時 | v1.1.1 | ✅ 完成（本文件）|

**P3 啟動條件**（共同）：

- 1-2 個月觀察期
- 至少 1 個真實 multi-repo / 跨服務依賴需求
- 痛點累積至 3 個獨立情境

> ✅ **2026-10-22 三項條件全部達成**（觀察期已 4 個月、真實 multi-repo 需求為「全區工單介面」、痛點為①全區 symlink 搬家後全斷 ②多專案各自 todo.md 無統一次序 ③跨專案工單無歸屬欄位）→ P3.1 與 P3.4 於 v1.9.0 一併落地。

### 完整 P2 觀察報告

詳見 `<專案目錄>/TEST連續作業/openspec/2026-06-16_p2-observation-report.md` [🏠 本地路徑]。

### v1.1.1 patch notes

詳見 `<專案目錄>/TEST連續作業/openspec/2026-06-16_v1.1.1-patch-notes.md` [🏠 本地路徑]。

