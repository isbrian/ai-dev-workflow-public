---
title: dispatch-task-execution 變更日誌
description: dispatch-task-execution skill 的所有顯著變更記錄
type: meta
scope: ~/.claude/skills/dispatch-task-execution/
audience: 採用 dispatch-task-execution 的團隊、Tech Lead
version: 1.12.1
last_reviewed: 2026-11-30
machine_parsable: true
---

# Changelog

所有 dispatch-task-execution skill 的顯著變更都會記錄於此檔案。

格式基於 [Keep a Changelog](https://keepachangelog.com/zh-TW/1.1.0/)，
版本編號遵循 [Semantic Versioning](https://semver.org/lang/zh-TW/)。

---

> **2026-12-24 註記**：公開版移除 web-gemini 角色（T-070），歷史條目中的 web-gemini 敘述僅供參考。

## [1.12.1] - 2026-11-30

### Triggered By

- T-066：2026-11-30 全庫作業流程檢視 P2 項目（對齊審查產出路徑與清理過期設定）。

### Changed

- `SKILL.md`：「自我審查（self-review）」步驟 4 的報告產出路徑由舊制 `.claude/reviews/{dispatch_completed_at}_dispatch-{N}.md` 對齊為 `report/{dispatch_completed_at}_dispatch-{N}_審查報告.md`，與 `code-review` skill 及 `validate-frontmatter.py --dir report/` 一致，避免並行 Claude Code CLI 行程清理 `.claude/` 造成報告遺失。

規格書：T-066 審查產出路徑對齊與過期設定清理（`todo/spec/T-066-審查路徑對齊與過期設定清理.md`，僅存於私有 repo）。

---

## [1.12.0] - 2026-11-30

### Triggered By

- T-065：2026-11-30 全庫作業流程檢視 P1 項目（解決 `SKILL.md` 單檔膨脹至 1,871 行／94 KB 造成的高 token 負擔，並為微小變更建立輕量派工通道）。

### Added

- `REFERENCE.md`：新建工具與演算法參考手冊，完整收錄自 `SKILL.md` 拆出的 `dispatch-tools.py` 詳細 CLI 範例、路徑與 Scope 解析演算法虛擬碼、37 項測試明細與 P2 觀察紀錄（測試數同步更新為 37 項）。
- `SKILL.md` 新增「輕量通道（Fast-Track）」（≤3 檔、≤20 行且無程式邏輯／護欄／契約變更時免建獨立規格書）與「派工單結案列字數與歷史歸檔規範」（結案列 ≤150 字摘要＋報告連結、超過 50 張可歸檔至 `todo/archive/`）。

### Changed

- `SKILL.md` 瘦身：移除檔頭歷代重複 patch 公告牆、特定專案 ASP.NET Core `Program.cs` DI 特例與斷鏈、重複圖表與重複關鍵字列，精簡 `qa-verification` 條件說明，並統一修正讀取側 `onboarding-auto-detect.sh` 敘述；保留全部核心規則、T-062 報告分工表、T-064 防死鎖與重試契約及 `Self Contract` 錨點。

規格書：T-065 dispatch-task-execution 巨石瘦身與輕量派工通道（`todo/spec/T-065-派工Skill瘦身與輕量通道.md`，僅存於私有 repo）。

---

## [1.11.7] - 2026-11-30

### Triggered By

- T-064：2026-11-30 全庫作業流程檢視 P0 項目（解除 `context-monitor` ≥70%/90% 與 Pre-flight 交接死鎖、修補 Ralph 重試失憶症與移除規則 3 未定義狀態）。

### Changed

- `hooks/context-monitor.sh`（v1.2.0）與本檔「Context 超限自動交接」：bypass 改為綁定 `session_id`（`context-monitor-bypass-<session_id>`），對 `Write`/`Edit` 寫入 `plans/session-handoff-*.md` 與 `todo/todo.md` 新增交接寫檔豁免（`exit 0`），並明定 `>= 90%` 強制攔截時 Pre-flight 可跳過高輸出全測直接寫出交接與暫停紀錄。
- 「Ralph Loop 統一 Prompt」與「特殊狀態處理」：明定失敗重試未達上限時必須切回 `develop` 將 `todo/todo.md` 重試次數 `+1`、狀態改為 `🔄 重試中 (n/3)` 並 commit，嚴禁未寫回即跨迭代重跑同一任務。
- 「規則 3：過度不採用反思 SOP」：移除未定義於狀態詞彙表的孤兒狀態，改為設回合法狀態 `待執行` 並限制每張工單最多重啟評估 1 次，防止評估乒乓迴圈。

規格書：T-064 流程防死鎖與防打轉收斂（`todo/spec/T-064-流程防死鎖與防打轉收斂.md`，僅存於私有 repo）。

---

## [1.11.6] - 2026-11-30

### Triggered By

- T-062：2026-11-30 T-061 結案剩餘風險第 2 項；使用者回覆「全區的也要處理」，依規格書精簡全域規則 `rules/CLAUDE.md`。

### Changed

- `SKILL.md`：報告 skill 分工表、協作 SOP 與共用資源從 `rules/CLAUDE.md` 移入本 skill「### 與其他報告 skill 的分工」；frontmatter `version` 升為 `1.11.6`、`last_reviewed` 註解更新，並於檔頭新增 v1.11.6 patch 說明。
- `rules/CLAUDE.md`：全域規則同步瘦身——Leader 段縮短、跨 Skill 引用改為摘要並指向本 skill（保留觸發關鍵字表與研究品質條件式路由）、規則強制執行公約分級表併成一行、Ponytail 刪除未使用的強度模式與多餘範例。

規格書：T-062 全域規則瘦身（`todo/spec/T-062-全域規則瘦身.md`，僅存於私有 repo）。

---

## [1.11.5] - 2026-11-30 — Patch Release

### Triggered By

- T-059：2026-11-30 工單檢討第 1 項；使用者回覆「依照你的建議開始執行」。`rules/CLAUDE.md` 與 `SKILL.md` 將規則 2 標為「工具強制」、規則 4 標為「hook 提醒」，並保留從未實作的 CLI／hook 範例，與實際狀況不符。規則本身仍有使用（T-019～T-021 規格書引用規則 2），因此保留規則、將標示對齊現況。

### Changed

- `rules/CLAUDE.md` §規則強制執行公約：
  - 規則 2 強制性改為「🟡 SOP」，處置改為人工依步驟執行並寫進規格書「規格撰寫前盤點」表。
  - 規則 4 強制性改為「🟢 SOP＋部分檢查」，處置改為 commit 前人工核對，並對照 `scripts/verify-environment.sh`（`[E_RULE_DRIFT]`）的 Herdr 區塊檢查。
  - 規則 5 說明更新為 context 監控、派工單驗收欄位與結案衛生（含缺執行報告）由 hook 檢查。
  - 「強制性分級」表同步改為 `🟡 SOP` 與 `🟢 SOP＋部分檢查`。
- `SKILL.md` §規則強制執行公約：
  - 更新「覆蓋範圍」與定位說明（保留 T-110、補上 T-059），明列規則 2/3/4 為 SOP、無配套 CLI 或 hook，`dispatch-tools.py` 子指令以「Helper Script 子指令」表為準。
  - 規則 2：移除未實作的 `estimate` 指令與輸出範例；步驟 5 改為寫進規格書「規格撰寫前盤點」表；註明步驟 1 可與同概念盤點合併執行。
  - 規則 3：移除未實作的 `reflect-over-decline` 指令與輸出範例，保留 SOP 步驟與反思段範本。
  - 規則 4：標題改為「（SOP＋部分檢查）」，移除 hook 設計／輸出範例／註冊位置，檢查項目表改為 commit 前人工核對清單，並補註 `scripts/verify-environment.sh` 的 `[E_RULE_DRIFT]`。
  - 規則 5 矩陣：「報告產出」列更新為 `verify-check.py`＋`verify-check-hook.sh` 結案衛生警告（T-052、T-057）；「CLAUDE.md 對齊」「工時預估」「過度不採用反思」三列移除規劃中工具名稱，改標「—（SOP，無工具）」並加註 Herdr 區塊檢查；下方原則三點同步改寫。
  - `SKILL.md` frontmatter `version` 升為 `1.11.5`、`last_reviewed` 改為 `2026-11-30`、`更新時間` 改為 `2026-11-30`，檔頭新增 v1.11.5 patch 說明。

規格書：T-059 規則強制公約標示對齊現況（`todo/spec/T-059-規則強制公約標示對齊現況.md`，僅存於私有 repo）。

---

## [1.11.4] - 2026-11-29 — Patch Release

### Triggered By

- T-055：`rd-gemini` 第二輪唯讀檢討 F-12（規格書「不修改」與完整模板／自動邏輯要求回填互相矛盾）；維護者 2026-11-29 裁決規格書定位為**開工前快照**，結案時不回填，既有 8 份佔位文字維持原狀。

### 盤點實況

`todo/spec/` 共 33 份規格書，**零回填**：25 份沒有 `## Git Commit` 段，8 份（T-023、T-027、T-041、T-044、T-046、T-047、T-048、T-050）僅有「完成後補」或「由 Leader 填寫」的佔位文字；commit、tag 與驗收結果皆已記在派工單結案列與執行報告。

### 原先矛盾位置（`SKILL.md`）

| 位置 | 原內容 | 原意 |
|------|--------|------|
| 第 716 行（檔案更新規則） | 「規格書不進行修改或更新，僅供參考」 | 不回填 |
| 第 1857 行（Common Mistakes） | 同上 | 不回填 |
| 第 944 行（完整模板） | `- [ ] ...（已完成的打勾）` | 回填 |
| 第 946～948 行（完整模板） | `## Git Commit` 與 `{commit hash}` | 回填 |
| 第 985 行（自動邏輯） | 「完成後 → 更新『更新時間』與『Git Commit』」 | 回填 |

### Changed

- `SKILL.md` 第 716 行：保留「規格書不進行修改或更新，僅供參考」，補明規格書是開工前快照，結案時不回填 commit 或驗收狀態，這些記在派工單結案列與執行報告。
- `SKILL.md` 完整模板：刪除 `## Git Commit` 段（含 `{commit hash}` 行）；驗收標準的 `- [ ] ...（已完成的打勾）` 改為 `- [ ] ...`。
- `SKILL.md` 自動邏輯：將「完成後 → 更新『更新時間』與『Git Commit』」改為「完成後 → 不回填規格書；commit、tag 與驗收結果寫進派工單結案列與執行報告」。
- `SKILL.md` frontmatter 升為 `1.11.4`（`codename: spec-snapshot`、`release_date` 與 `last_reviewed` 為 `2026-11-29`），並補上頂端 patch 說明。

規格書：T-055 規格書定位為開工前快照（`todo/spec/T-055-規格書定位為開工前快照.md`，僅存於私有 repo）。

---

## [1.11.3] - 2026-11-29 — Patch Release

### Triggered By

- T-054：`rd-gemini` 第二輪唯讀檢討 F-03（規格階段反覆漏列受影響檔案與安全邊界）。

### Added

- `SKILL.md` 新增「規格撰寫前盤點（必做）」一節（位於「規格書格式」之前），Leader 寫實作類規格書前完成同概念盤點、既有假設盤點、安全邊界列舉、環境差異四項，並把結果表寫進規格書的「影響範圍」或「背景」。

### 實例

| 工單 | 規格漏掉的部分 | 結果 |
|------|---------------|------|
| T-041 | `dispatch-tools` 也受「`TMPDIR` 在 repo 內」影響 | 2 輪 |
| T-044 | `web-gemini*.md` 第 10 行 | 2 輪 |
| T-046 | remote URL 帳密、直推 URL 時 `$1` 也是 URL | 3 輪，Leader 對抗測試才抓到 token 外洩 |
| T-050 | `herdr/README.md`、第二台主機同步清單 | 事後由 T-051 補 |
| T-052 | `verify-check.py` 只處理 9 欄派工單；`DEFAULT_EXEMPT_IDS` 屬於其他 repo | `web-gemini` 改了 3 個回合 |

規格書：T-054 規格撰寫前盤點檢核（`todo/spec/T-054-規格撰寫前盤點檢核.md`，僅存於私有 repo）。

---

## [1.11.2] - 2026-11-27 — Patch Release

### Triggered By

- T-024：T-022 的 dual-review（AI-A／AI-B 盲審，皆 warn）判定成立的問題，詳見 `report/T-022_*_dual-review審查報告.md`。

### Fixed

- `verify-environment.sh --strict-python`：workspace 檢查的專案 Python 由 `-E -s -B` 改為 `-I -B`，呼叫端 cwd 的同名模組（`yaml.py`、`json.py`）不再被載入。
- site-packages 隔離改以實際 `sys.path` 判斷；原本以 grep 判斷 `pyvenv.cfg`，遇到重複 key（先 false 後 true）會誤判通過。
- 失敗分支改為專屬錯誤代碼（`[E_VENV_MISSING]`、`[E_PY_VERSION]`、`[E_NOT_VENV]`、`[E_VENV_PATH]`、`[E_SITE_PACKAGES]`、`[E_LOCK_MISSING]`、`[E_UV_MISSING]`、`[E_UV_VERSION]`、`[E_UV_CHECK]`、`[E_IMPORT]`）。版本、venv、路徑分開判斷並印出實際值；uv 版本先單獨檢查，不再被誤報為依賴漂移。
- 文件中的 `uv sync` 安裝指令前加上 `env -u VIRTUAL_ENV -u UV_PROJECT -u UV_PROJECT_ENVIRONMENT`，避免同步到呼叫端的環境。

### Changed

- 「一般模式向下相容」的宣稱精確化為「退出碼與檢查項目相容」。另列出 T-022 起的兩項可見變更：帶未知或多餘參數以 exit 2 拒絕；缺 PyYAML 的提示文字改為指向 README。
- 依賴表註明 Python 3.8+ 是標準庫模式的最低版本，3.11 是開發標準環境。

### Tests

- `tests/python-environment-test.sh`：19 → 25 項。負向案例改比對錯誤代碼，並斷言輸出沒有成功訊息。新增 cwd 同名模組、已啟用 venv／`UV_PROJECT` 注入、嚴格模式 workspace 分支（以 PATH 上的假 `python3` 證明使用專案解譯器）、`E_IMPORT`、pyvenv.cfg 重複 key、多餘參數等案例。去除 `lib/python3.11` 與 `attrs` 的硬編碼，漂移對象改為直接依賴 PyYAML。
- `tests/report-tools-test.py`：7 → 9 項，新增「`task_id` 與 `id` 並存時以 `task_id` 為準」和「兩者皆缺時顯示 `?`」。

### 補記（1.11.1 漏列）

- 1.11.1 另含 `skills/scripts/cycle-time.py`、`skills/scripts/verify-status-summary.py` 的 `task_id`／`id` 相容修正，以及新增的 `tests/report-tools-test.py`。

---

## [1.11.1] - 2026-11-27 — Patch Release

### Triggered By

- T-022：使用者核定方案 A，完整標準化 Python 開發工具環境。
- 重現 Python 3.11 缺少 PyYAML 與 jsonschema，造成文件驗證及 Dispatch workspace 功能受解譯器選擇影響。

### Changed

- 標準開發環境採 Python 3.11、uv 及 repo 專屬鎖版環境。
- 更新第三方依賴安裝及跨專案呼叫指引，避免誤用其他專案或全域 Python 套件。
- 新增 `verify-environment.sh --strict-python` 唯讀驗證入口，明確偵測依賴缺失與漂移。
- 保留既有 CLI 相容性、單檔 UI 標準庫模式及原有安全護欄執行環境。

### Added

- 根目錄 `pyproject.toml`、`uv.lock` 及 Python 環境隔離回歸測試。

---

## [1.11.0] - 2026-11-26 — Minor Release

### Triggered By

- 2026-11-26 維護者裁決（T-021 執行中）：報告 frontmatter 契約要往哪個方向對齊——
  選「**改 schema 接受現況**」，而不是改 17 份既有報告去符合 schema。

### Context

- 2026-11-26 實測 `validate-frontmatter.py --dir report/` → **14 通過 / 17 錯誤**。
- 盤點 repo 內 31 份 report/ 文件：`type` 欄位出現 27 次，其中 task-report 21 份、review 5 份、analysis-report 1 份。
- **T-001～T-014 用 `id`**（14 份，驗得過）；**T-015～T-021 用 `task_id` ＋ `scope`／`branch`／`spec`／`umbrella`**（7 份，驗不過）。
- `task-report.schema.json` 原本要求 `id`、且 `additionalProperties: false` → 上述 7 份全數失敗。
- 另 10 份不是任務報告（5 份 review、1 份 analysis-report、4 份無 frontmatter），
  卻因 validator 用「父目錄 == report」當路由而被套上 task-report schema，產生假錯誤。

### Changed

- `task-report.schema.json`：接受 `task_id`（現行慣例）或 `id`（相容別名）擇一；
  新增 `scope`／`branch`／`spec`／`umbrella`／`progress` 選填欄位；`status` enum 補 `⚠️ 等待`（部分完成）。
- `task-report.schema.json` 修正**重複 `allOf` 鍵**（JSON 解析時後者覆蓋前者，
  導致「status 為 ✅ 完成時必須有 started_at／completed_at」這條規則從未生效）——
  合併為單一 `allOf`，該條改為建議不強制（早期 14 份報告沒有 cycle time 欄位）。
- SKILL.md「報告 frontmatter（強制）」範本：`id: T-XXX` → `task_id: T-XXX`，並補選填欄位說明。

### Added

- `skills/schemas/review-report.schema.json`：依 [code-review skill](../code-review/SKILL.md) 已宣告的 frontmatter
  （`type: review`／`target_sha`／`base_sha`／`verdict`／`reviewed_at`／`files_changed`）建立 schema——
  該類文件先前完全沒有 schema，validator 只能產生假錯誤。
- `skills/scripts/validate-frontmatter.py`：schema 路由改以**文件自己宣告的 `type`** 為準（報告家族），
  保留 `SKILL.md`／`REFERENCE.md`／`CHANGELOG.md`／`PROGRESS_REPORT_*` 的路徑規則作為例外與保險。
- REFERENCE.md §6.2 補完整欄位表、§6.4 新增 review-report frontmatter、§6.5 新增 schema 路由規則。

### Fixed

- `validate-frontmatter.py` 的 `detect_schema()` 判定順序：skill 目錄底下的 `CHANGELOG.md`
  先前被當成 skill 檔驗證（`'name' is a required property` 等假錯誤）。

---

## [1.10.0] - 2026-11-16 — Minor Release

### Triggered By

- 2026-11-16 維護者決策：「查訂閱配額的功能不再使用了，相關的功能可以移除」。該 skill 的唯一用途就是查 MiniMax Token Plan 訂閱配額，本機也沒有可用的訂閱金鑰 → 移除 skill 本體與 dispatch 流程中對應的步驟。

### Removed

- `~/.claude/skills/minimax-token-plan/` skill（實體目錄、不在本 repo → bootstrap 不會重建；已於本機刪除）。
- SKILL.md「任務完成後處理流程」的原第 6 步「配額檢查」（執行 `minimax-token-plan` 查詢 5 小時視窗剩餘比例）。
- SKILL.md「### 配額檢查邏輯」整節（dotgraph ＋ 情境表）。
- `qa_trigger` 流程圖中 3 個「繼續配額檢查」節點（改為「流程結束」）。

### Changed

- SKILL.md 後處理步驟表保留一段移除說明（記錄移除原因與原步驟內容），避免日後誤以為漏做。
- dispatch 後處理流程現在到第 5 步（QA 觸發判斷）為止。
- SKILL.md frontmatter：`metadata.version` 1.9.1 → 1.10.0、`release_date`／`last_reviewed` → 2026-11-16、`codename` → `remove-token-plan-quota`；檔頭「更新時間」→ 2026-11-16。
- `docs/migration.md`、`docs/specs/skill-vs-plugin.md`、`docs/superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md`：移除 `minimax-token-plan` 條目（skill 已不存在）。

### Not Changed

- 不動「個人／專案專屬工具不進 repo」的分類原則本身，只移除已不存在的這個條目。
- 不動歷史版本區塊（1.9.1 及之前）。

---

## [1.9.1] - 2026-10-22 — Patch Release

### Triggered By

- 2026-10-22 在這台主機補回 `~/.claude/workspace.yaml` 時，4 個 repo 的 `path` 是另一台主機的路徑（`~/Documents/專案/...`；這台是 `<專案目錄>/...`）。`services` exit 0、4 個 repo 都顯示「派工單：…（無）」，跟「repo 在、只是沒有 todo.md」分不出來，一度被誤判成檔案或目錄被刪（T-011）。

### Fixed

- `repo_summary()`／`workspace_snapshot()` 每筆多 `path_exists`（dispatch_tools v1.3.1）；`exists` 語意不變。
- `services`：路徑不存在的 repo 標示「（不存在）」、不印派工單行，列完後提示「N 個 repo 的路徑在這台主機上不存在」。退出碼維持 0（外接硬碟沒掛載是正常狀態）。
- 全區介面：頁籤標示「（路徑不存在）」，內文提示改 `path` 或檢查外接硬碟；判斷順序為無法讀取 → 路徑不存在 → 無派工單。啟動訊息該 repo 後面加「（路徑不存在）」。
- `scripts/verify-environment.sh`：「全區工單 workspace」段逐 repo 印 `ok`／`missing`（路徑不存在）／`warn`（無派工單或讀不到）。
- 1 個自我測試（35 → 36）：路徑不存在／存在但無派工單／正常三種 repo 的標示。

### Changed

- SKILL.md §`workspace.yaml` schema 補「每台主機各一份」；`services`、`ui --workspace` 段補路徑不存在的顯示規則；測試數與版本號更新。
- `docs/troubleshooting.md`「全區工單介面開不起來」補「路徑不存在」一列。
- CHANGELOG frontmatter 的 `version` 原本停在 1.8.0（v1.9.0 漏改），一併更新。

### Not Changed

- schema 不變（不加主機別名或路徑變數）：目前兩台主機各一份 workspace.yaml 已足夠。

---

## [1.9.0] - 2026-10-22 — Minor Release

### Triggered By

- 使用者要求「參考已規劃好的設定，設定全區工單的新規劃」，並把 todo 變成 HTML 版本的工單介面（T-010）。
- 對應 dispatch 既有的 **P3.1（`workspace.yaml` schema＋解析）** 與 **P3.4（`services` 子指令）**——兩者早已寫在 SKILL.md 裡，狀態一直是「⏸️ 觀察中」。
- 已確認的決策：沿用 `workspace.yaml` 原案（P3.1）；權威檔放本機 `~/.claude/workspace.yaml`（不進版控）；UI ＋ `services` ＋ `info`/`scope` 一次打通；`todo.md` 仍是正本。

### Added

- `workspace.yaml` schema 與解析（dispatch_tools v1.3.0）：
  - 權威位置 `~/.claude/workspace.yaml`；schema 定義寫在 SKILL.md §跨專案使用情境。
  - 查找優先序：`WORKSPACE_CONFIG` env > `~/.claude/workspace.yaml` > `cwd/workspace.yaml`（向上搜尋至 git root）。env 指到不存在的檔直接報錯，不靜默降級。
  - `repos` 每筆要 `name`（唯一）與 `path`；`todo` 選填（預設 `todo/todo.md`）。相對路徑以 workspace.yaml 所在目錄為基準，`~` 會展開。
  - 驗證失敗語意：YAML 語法或 schema 不符 → `ValueError`（F6）；缺 PyYAML → `RuntimeError`（F6）。
- `dispatch-tools.py ui --workspace [--workspace-file PATH]`：一次開啟 workspace 裡所有 repo 的派工單。
  - 介面頂端是 repo 頁籤（repo 名 ＋ 待辦數）；只有一個 repo 時不顯示頁籤列。
  - **寫入互相隔離**：改 A repo 不動 B repo 任何位元組；每個 repo 各有自己的寫入鎖。
  - 某 repo 沒有派工單檔時該頁唯讀。
- `dispatch-tools.py services [--workspace-file PATH] [--json]`（P3.4）：列出每個 repo 的名稱、路徑、派工單檔、工單數與狀態統計。
- `info` 與 `scope` 打通 workspace：新增 `workspace` 欄位（`file` ＋ `repos`）；`scope --shell` 多輸出 `WORKSPACE_FILE` 與 `WORKSPACE_REPOS`。
- 5 個自我測試（26 → 31）：workspace 解析、schema 驗證、查找優先序、多 repo snapshot、多 repo 寫入隔離。
  - 獨立審查後再補 4 個（31 → 35）：`services` 輸出、`info`/`scope` 的 workspace 欄位、壞掉的 repo 不拖垮其他 repo、`todo` 欄的 containment。

### Changed

- `/api/todo` 的回傳形狀由 `{file, tables}` 改為 `{repos: [{key, name, path, file, exists, tables}]}`；`/api/cell` 與 `/api/insert` 的 body 新增 `repo`。
  - 這是內部契約，唯一消費者是 `ui.html`（同步更新）。單檔模式就是只有一筆的 repos，前端不分叉。
  - `repo` 省略時：只有一個 repo 就用它；有多個則回 400。
- `workspace_config` 欄位維持原值不變（避免破壞既有契約），實際路徑另由 `workspace.file` 帶。
- SKILL.md：跨專案支援情境表、環境變數表、P3 整體狀態表（P3.1／P3.4 改 ✅）、P3 啟動條件註記（2026-10-22 三項達成）、新增 §`workspace.yaml` schema、Helper Scripts 新增 `services` 與 `ui --workspace` 章節、失敗語意新增三列。
- CHANGELOG／SKILL.md frontmatter 版本 → 1.9.0；dispatch_tools 版本 → 1.3.0（codename `workspace-multi-repo-ui`）。

### Fixed（獨立審查發現，2026-10-22）

審查代理實測重現後修正的三個阻擋性問題：

- **寫入成功卻回 500，且錯誤歸因到錯誤的檔案**：多 repo 後 `GET /api/todo` 會重新讀所有 repo 的檔案，只要其中一個讀不到（權限、非 UTF-8），整個請求就丟例外——目標 repo 的檔案其實已經改寫成功，API 卻回 500，訊息還寫成「讀寫『目標檔』失敗」，把使用者引導去查錯的檔案。
  → 改成**逐 repo 容錯**：每個 repo 各自 try，壞掉的只在那一筆標 `error`；寫入與產生快照拆開，寫入成功就回 200。
- **一個壞掉的 repo 讓整個 workspace 介面開不起來**：其他健康 repo 也跟著救不回來。
  → 同上逐 repo 容錯；前端對有 `error` 的 repo 顯示「此 repo 的派工單無法讀取」，其他 repo 照常可用。
- **`services` 輸出與 `info`/`scope` 的 workspace 欄位沒有測試保護**：規格書明列要測卻沒測，任何改動都沒有 regression 抓。
  → 補 4 個測試（31 → 35）。

同時修掉審查指出的建議性問題：

- `todo` 欄的 containment：絕對路徑或 `..` 走出 repo 目錄一律拒絕（原本可寫到 workspace 以外）。
- 寫入鎖改以**解析後的檔案路徑**為 key（兩個 name 指向同一個檔案時要拿到同一把鎖）。
- 選中「無派工單」的 repo 時，頁籤文字對比只有 1.06:1 幾乎看不見 → 補 `.tab.active.missing { color: #fff; }`。
- `workspace_info` 不再靜默吞掉壞掉的 workspace，改帶 `error` 欄位說明原因。
- `cmd_services` 補接 `OSError`（權限問題原本會直接 traceback）。
- SKILL.md 的 `workspace_config` 文件改回描述實際回傳值（原本寫成解析後路徑，與程式不符）；Self Contract 補上 `workspace` 欄位。
- `verify-environment.sh` 的 PyYAML 檢查移出「workspace.yaml 存在」分支；`bootstrap/install.sh` 的預設佔位改成絕對路徑。

### Compatibility

- 表格格式和既有 SOP 都不變：dispatch、grill-tools、verify-check、onboarding hook 照舊直接讀寫 `todo.md`。
- 既有 6 個子指令的行為與退出碼不變；單檔 `ui` 與 `ui --file` 行為不變。
- `workspace.yaml` 不進版控——裡面是絕對路徑，進版控換機器就失效；schema 在 SKILL.md 可重現。

---

## [1.8.0] - 2026-10-21 — Minor Release

### Triggered By

- 使用者要求派工單改成用 HTML 操作：表格呈現、插入工單的 UI、需求和說明欄可以編輯（T-009）。
- 已確認的決策：`todo.md` 仍是正本；用本機小伺服器存檔；保留表格欄位；直接併進本 skill。

### Added

- `dispatch-tools.py ui [--cwd DIR] [--file PATH] [--port N] [--no-browser]`（dispatch_tools v1.2.0）：
  - `todo_table.py`：
    - 解析派工表格，條件是表頭含 `ID` 和 `需求`。
    - 手術式改格與插入：只動目標儲存格或新增的那一行，保留 CRLF、BOM 和結尾換行，並以原子方式替換檔案。
    - 以「行號＋原文」當錨點：位置移了會自動找回，同一列被改過會判定為衝突。
    - 依前一列 ID 建議下一號（`T-008`→`T-009`、`MV-PROTO-011`→`MV-PROTO-012`）。
  - `ui_server.py`：只用標準庫的 `ThreadingHTTPServer`，綁 127.0.0.1，以隨機 token 加 Host 白名單保護；API 回傳 400／403／409／500 時附中文訊息。
  - `ui.html`：單檔、零外部依賴。
    - 狀態以徽章顯示；說明預設最多 4 行，可切換完整顯示。
    - 點擊編輯，⌘/Ctrl+Enter 儲存、Esc 取消。
    - 發生衝突時保留草稿，並顯示檔案目前的內容。
    - 回到分頁時自動同步；欄位數不符的列唯讀並顯示原文。
- 7 個自我測試（19 → 26）。

### Fixed（同版本內，審查時發現）

- `todo.md` 是 symlink 時，寫入會把 symlink 換成一般檔，真正的目標檔卻沒有更新；改成寫入 symlink 指向的檔案。
- 寫檔失敗（例如目錄不可寫）時，伺服器直接斷線不回應，前端誤報成「連不到伺服器」；改成回 500 並附訊息。

### Verified

- `dispatch-tools.py test` 26/26 通過。
- 用 7 份真實派工單的副本做往返測試：610 格寫入相同值時都沒有寫檔；改成新值再改回後逐位元組相同；插入測試 16/16。
  - 這 7 份是 ai-dev-workflow、下游專案 F、原始私有 repo（10 欄）、下游專案 G（含 2 列破損列）、下游專案 H（10 個表格）、下游專案 I（`MV-*` ID）、ECC。
- Playwright 端對端測試 21/21 通過。

### Compatibility

- 表格格式和既有 SOP 都沒有改：dispatch、grill-tools、verify-check、onboarding hook 照舊直接讀寫 `todo.md`。
- 既有 5 個子指令的行為與退出碼不變。

---

## [1.7.1] - 2026-10-05 — Patch Release

### Triggered By

- 使用者明確要求把「老闆的脾氣／什麼叫完成／什麼叫溝通」沉澱成可執行規則，避免再次出現 PR merged 就提前結案、被問問題不先正面回答、以說明代替實際收尾等情況。

### Added

- `§重要原則 → 執行中的溝通規則（硬性）`：規範開始前 todo、過程中的高價值更新、工具結果回來後才下結論、問題先回答、確認與推測分開、有缺口明說、下一步直接執行。
- 禁止行為：不得以「應該／大概／看起來」代替驗證、不得只講做法不執行、不得重問 workspace 可取得資訊、不得在仍有 pending/in_progress 時輸出 `done` / `ALL_DONE`、不得把局部成功視為整體完成。
- 與 `verification-before-completion` 對齊：任務完成必須有 fresh evidence 且整體閉環。

### Changed

- frontmatter 版本升至 `1.7.1`，更新 `last_reviewed` 與 codename。

---

## [1.7.0] - 2026-09-09 — Minor Release

### Triggered By

- 下游專案 G `report/T-244_di-missing-registrations_2026-09-09_1908_執行報告.md`：下游專案 C API 後台 4 個端點全 500,根因為 T-218a~T-218h 系列 8 個 commit **集體漏加 `Program.cs` 的 `AddSingleton<>()` 註冊**。ASP.NET Core DI 為 lazy resolution,`dotnet build 0 errors` + `dotnet test 332/332 通過` 都抓不到。

### Added

- **`§重要原則 → 新增 Service / Controller（強制要求）`**：必做 4 步 checklist
  - 1. model
  - 2. service
  - 3. controller
  - 4. **`Program.cs` `AddSingleton<>`** ← 漏了就 500
- 禁忌清單：只 commit model/service/controller 沒 commit Program.cs、報告寫「DI 註冊略後續補」、沒跑實際 HTTP 請求就宣稱完成
- 預防建議：新增 controller 後用 `WebApplicationFactory<Program>` 寫 1 個 integration test 涵蓋 happy path 200,或至少 spot-check curl
- 交叉引用：aspnet-core-patterns skill（新建於同日,記錄 ASP.NET Core 8 通用踩坑）

### Documentation

- 新章節「新增 Service / Controller」與現有「資料庫變更」「分支與 Merge」「Context 超限自動交接」並列於 `§重要原則`

---

## [1.6.1] - 2026-08-31 — Patch Release

### Triggered By

- **v1.6.0 上線後首次實跑**（原始私有 repo T-121、T-122 自己）：兩張工單都走完整 PR → 合併流程，`qa_status` 卻始終停在 `-`，QA 從未被觸發。

### Fixed

- **QA 觸發點設計缺陷**：v1.6.0 把觸發點綁在「dispatch 自己的 Auto-Merge 成功」，隱含假設 merge 跟任務完成發生在同一次 dispatch 流程裡。這個假設在**專案覆寫 PR 政策、merge 需人工在 GitHub 網頁核准**時不成立（merge 常延後、常跨 session，dispatch 早已回報完成離場）。修正：新增「適用情境判斷」，PR 閘門專案的 QA 觸發點改為**不屬於本節**，應綁定在專案自己的合併 SOP（例如原始私有 repo `CLAUDE.md §三 步驟 5`），由實際執行 merge 的當下觸發
- 流程圖（`qa_trigger` dot graph）補上「專案是否為 PR 閘門情境」判斷分支；先前的圖仍停留在舊版 `merge-base end/T-XXX main` 演算法標籤，一併同步成 v1.6.0 已修正的「merge 前記 base、merge 後讀 head」

### Added

- 「適用情境判斷」對照表：預設情境（dispatch 自己觸發）vs PR 閘門情境（不適用本節）

---

## [1.6.0] - 2026-08-31 — Minor Release

### Triggered By

- **原始私有 repo T-121**：回應 session-handoff-2026-08-27_1711.md 缺口 2——`qa-verification` skill（原始私有 repo 專屬）Phase 3「掛進 dispatch-task-execution 自動觸發」規劃已久但未執行，46 張進行中工單裡只有 4 張真的跑過正式 `qa_status`。

### Added

- 「任務完成後處理流程」新增第 5 步「QA 觸發判斷」：任務 `✅ 完成` + Auto-Merge 成功時，若當前專案存在 `.claude/skills/qa-verification/SKILL.md`，自動呼叫該 skill
- base/head 推算邏輯：`--base` = 執行 `git merge` 前先記下的 main HEAD、`--head` = merge 完成後的 main HEAD（不用 `main~1` 或事後 `git merge-base end/{T-XXX} main`——分支合併進 main 後已變成 main 祖先，merge-base 只會抓回分支自己的 tip，diff 是空的；此陷阱在 T-121 實測時發現並修正）

### Changed

- 「後處理步驟」表格由 5 步擴為 6 步（QA 觸發判斷插入配額檢查之前）

### Design Constraints

- **跨專案限制**：`qa-verification` 非全區 skill，判斷邏輯必須先確認當前專案有無該 skill 存在，沒有就跳過——避免拖累其他用 dispatch-task-execution 的 fork 專案
- QA 失敗或執行出錯不阻塞 dispatch 完成（QA 是品質把關，不是硬性 gate），交給 qa-verification 自己的 Phase 4 處理

### Removed

無

---

## [1.5.0] - 2026-08-25 — Minor Release

### Triggered By

- **觸發 D**：維護者 2026-08-25 反饋「如果時常無法遵守規則，要改成必須遵守的條款」
- **痛點**：v1.4.0 雖已將 context-monitor 改為 hook 強制（技術強制），但規則遵守仍依賴 AI 自覺——連續 4 工單 YAGNI 通過但無反思、工時低估 42 倍、CLAUDE.md 一致性未檢查
- **T-107 規格文件化**：[docs/specs/dispatch-v1.5-spec.md](../../docs/specs/dispatch-v1.5-spec.md)

### Added

- **規則強制執行公約章節**（SKILL.md）：5 大規則強化完整 SOP
  - 規則 1：觸 D 違規強制停止（5 步硬性 SOP + 關鍵字擴充）
  - 規則 2：工時預估 SOP（find 既有實作 → 計算覆蓋率 → 調整預估）
  - 規則 3：過度不採用反思 SOP（≥ 3 工單觸發 + 反思段範本）
  - 規則 4：規則一致性檢查（`claude-md-consistency-check.sh` hook）
  - 規則 5：Always-on 規則矩陣（AI 自覺 vs hook 強制分級原則）
- **全區 CLAUDE.md 公約**：`~/.claude/CLAUDE.md` 新增「規則強制執行公約」章節
- **dispatch-tools.py 新增子指令**（規格）：
  - `dispatch-tools.py estimate T-XXX`：工時預估覆蓋率計算
  - `dispatch-tools.py reflect-over-decline`：連續不採用反思觸發

### Changed

- **觸發 D 章節**：從軟性「不先給選項」升級為硬性 5 步 SOP（停止 → 承認 → 補丁 → Pre-flight + handoff + 暫停 → 停止對話）
- **觸發 D 關鍵字 regex 擴充**：新增「規則改為必須遵守」、「規則必須遵守」、「為什麼不遵守規則」、「不要再犯」
- **frontmatter**：version 1.4.0 → 1.5.0、codename 改為 `rule-mandatory-enforcement`

### Deprecated

無

### Removed

無

### Fixed

- 解決 v1.4.0 觀察期間發現的「連續 YAGNI 無反思」問題
- 解決 v1.4.0 觀察期間發現的「工時低估 42 倍」問題（先 find 既有實作）
- 解決 v1.4.0 觀察期間發現的「CLAUDE.md 一致性未檢查」問題

### Security

- 觸 D 5 步 SOP 的「停止對話」步驟不可繞道（除非使用者明確同意）
- claude-md-consistency-check.sh 預設為 info 等級（不擋 commit），避免噪音過大

### Migration

- 無破壞性變更（向下相容）
- 既有派工單不受影響
- 升版後建議保留 v1.4.0 觀察期（2026-08-31 ~ 2026-09-07）的 log 作為對照

### Related

- T-107 規則強制化補丁派工單
- [docs/specs/dispatch-v1.5-spec.md](../../docs/specs/dispatch-v1.5-spec.md)
- 原始私有 repo `report/T-107_規則強制化補丁_2026-08-25_1700_執行報告.md` [🏠 本地路徑]
- `~/.claude/plans/session-handoff-2026-08-25_1640.md`（觸發源）

---

## [1.4.0] - 2026-08-24 — Minor Release

### Triggered By

- **T-081 完工**：context-monitor.sh hook 在 PostToolUse 三個 matcher（Write/Edit、Bash、Read）實作累計監控 + 攔截機制
- **T-084 spec**：dispatch v1.4.0 規格文件化升版內容
- **痛點**：v1.3.3 觸發 E（AI 自主跑 /context）實務上不可靠——AI 會忘、/context 不可靠、5 分鐘 timer 不可靠、無違規證據。改由 hook 強制執行可徹底解決。

### Added

- **Hook 強制監控章節**：SKILL.md 新章節，明列 4 個累計區間（< 50% 靜默、50-70% 警告、70-90% 攔截、≥ 90% 強制攔截）的行為與退出碼
- **bypass SOP**：70-90% 攔截可繞（需附理由寫入 bypass file），≥ 90% 不可繞

### Changed

- **觸發 E 規則移除**：v1.3.3 的「每 10 tool call / 5 分鐘自主跑 /context」改由 hook 強制執行，AI 不再需要自覺
- **觸發條件章節**：標題由「v1.3.3 新增」改為「v1.3.3」，加「Hook 自動攔截（v1.4.0 新增）」為主觸發
- **frontmatter**：version 1.3.3 → 1.4.0，codename 改為 `hook-forced-monitoring`

### Deprecated

無

### Removed

- 觸發 E 規則文字（保留刪除線記錄）
- 「每 10 tool call / 5 分鐘主動跑 /context 檢查」AI 自覺機制

### Fixed

- 解決 v1.3.3 違規事件中「AI 自覺不可靠」的根本問題
- 解決 v1.3.2 違規事件中「規則存在但執行者未自覺」的延伸問題

### Security

- bypass 機制需附理由（避免濫用）
- ≥ 90% 強制攔截（防止 AI 強行突破）

### Migration

- 無破壞性變更（向下相容）
- 既有派工單不受影響
- 若要啟用 hook 攔截：確保 `~/.claude/settings.json` 的 PostToolUse 含 `context-monitor.sh`（T-081 已預設啟用）

### Related

- T-081 context-monitor.sh hook
- T-084 dispatch v1.4.0 spec
- [docs/specs/dispatch-v1.4-spec.md](../../docs/specs/dispatch-v1.4-spec.md)

---

## [1.3.3] - 2026-08-22 — Patch Release

### Triggered By

- **真實違規事件**：2026-08-22 session-handoff-2026-08-22_0215 之前，使用者問「暫停」後已多次提示 context 超 70%，然而直到使用者明確質問「context已經超過70%，為什麼沒有照著規則執行？」才觸發 v1.3.2 規則——延遲約 1 輪對話。屬「規則定義正確但觸發條件不足」型失誤。

### Added

- **觸發條件 D**：使用者訊息含明確指出違規的字串（regex 清單見 SKILL.md）
  - 觸發後禁止給選項，直接承認 → 寫補丁 → 執行當前動作
  - 解決「規則存在但執行者不知自己已違規」的情境
- **觸發條件 E**：任務結束 / 10 tool calls / 5 分鐘任一條件達成就跑 `/context` 檢查
  - 將 token 檢查從「使用者被動看到」改為「執行者主動跑」
  - 解決「主對話沒人看 token 數字」的盲點
- **強制自我糾正動作**：觸發 D 觸發時的預設行為
  - 順序：承認違規 → 寫補丁 → 執行當前應做的（Pre-flight + handoff + 暫停）
  - 不可繞道「先問使用者偏好」
  - 補丁需在當次對話產出 v1.3.x 版本號、CHANGELOG 條目、frontmatter 更新

### Changed

- **版本前綴備註**：v1.3.3 patch 主要修「執行者不會自我審視規則遵守度」，不是修規則本身內容

### Lessons Learned

| 失誤類型 | 修補 | 防止再犯 |
|---------|------|---------|
| 規則定義正確但觸發不足 | 加 D/E 兩條主動觸發 | 之後規則設計必含「自我審視觸發」 |
| 違規後先給選項而非直接修 | 強制自我糾正動作 | 觸發 D 觸發即跳過確認流程 |
| 道歉無改進迴路 | 要求當次對話產出補丁 | 違規必須留下文件 |

### Backwards Compatibility

- ✅ 觸發 D/E 為附加條件，不影響既有 A/B/C 觸發
- ✅ 強制自我糾正僅在觸發 D 啟用，平常對話不受影響
- ✅ v1.3.2 的 SessionStart hook 與 handoff 格式完全不變

### References

- 對應派工單：原始私有 repo `todo/todo.md`（T-040 為本次新增） [🏠 本地路徑]
- 違規記錄文件：`~/.claude/plans/session-handoff-2026-08-22_0215.md`
- 違規時間軸：2026-08-22_0203（分析報告）→ 2026-08-22_0210（使用者問「暫停」未觸發）→ 2026-08-22_0214（使用者明確指出違規）→ 2026-08-22_0215（執行 handoff）

---

## [1.3.2] - 2026-08-22 — Patch Release

### Added

- **SessionStart hook 自動偵測**：因實查發現 `/onboarding` skill 不存在（僅在 skills-guide.html 中描述，無實際檔案），改用 hook 取代
  - hook script：`~/.claude/scripts/onboarding-auto-detect.sh`（3.8 KB / bash）
  - 註冊位置：`~/.claude/settings.json` 的 `hooks.SessionStart[matcher="startup|resume|clear"]`
  - 觸發時機：新對話開始（startup、resume、clear）
  - 行為：掃 `~/.claude/plans/session-handoff-*.md` → 抽 `continuation_task_id` → 驗證 task 仍在 `todo/todo.md` 內 → 輸出繼續指引
- **三種情境測試通過**：
  - ✅ 無 handoff → 靜默退出（exit 0，不打擾）
  - ✅ 有 handoff 但 task 不在 todo.md → 警告訊息
  - ✅ 有 handoff 且 task 有效 → 繼續指引（含接手文件路徑、年齡天數）

### Changed

- **讀取側章節**：從「走 `/onboarding` skill」改為「走 SessionStart hook」
- **摩擦對比表**：v1.3.1 設計 vs v1.3.2 實際——列出四種使用者輸入情境

### Backwards Compatibility

- ✅ 完全向後相容：v1.3.0 / v1.3.1 的觸發條件與 Pre-flight 流程保留
- ✅ 無 handoff 時 hook 完全靜默，不會干擾正常 onboarding
- ✅ 接手文件 frontmatter 規範不變（v1.3.1 引入的 `continuation_task_id` 仍必要）

### References

- 對應派工單：原始私有 repo `todo/todo.md`（T-034 ~ T-036 為本次新增） [🏠 本地路徑]
- 對應 hook script：`~/.claude/scripts/onboarding-auto-detect.sh`

---

## [1.3.1] - 2026-08-22 — Patch Release

### Added

- **Pre-flight 檢查表**（觸發交接前必須通過）：
  - 所有檔案變更已 commit（含 WIP commit）
  - 測試通過或明確標記 N 個失敗
  - `git status` 乾淨或僅有計畫中的未追蹤檔
  - 接手文件可寫入（磁碟空間、權限）
- **寫入側綁定 `/session-handoff`**：接手文件不再自創格式，必須呼叫既有 skill
- **讀取側綁定 `/onboarding`**：新 session 開頭必須走 onboarding 復原流程
- **接手文件 frontmatter 規範**（機器可讀）：
  ```yaml
  ---
  type: session-handoff
  continuation_task_id: T-005
  dispatch_file: todo/todo.md
  trigger: context-over-70%
  handoff_reason: context-overrun
  next_session_entry: "繼續 T-005（決策樹反向索引）"
  ---
  ```

### Changed

- **繼續入口格式**：從模糊的「繼續」改為明確一行指令（含任務 ID 與簡述）
- **禁忌清單擴充**：新增 3 條——不可在 pre-flight 失敗時強行交接／不可自創接手文件格式／不可在新 session 開頭不讀接手文件直接做事
- **與既有流程的關係表**：新增 2 列（Pre-flight 失敗、新 session 開頭）

### Backwards Compatibility

- ✅ 接手文件 frontmatter 為附加欄位，舊版接手文件仍可讀
- ✅ `/session-handoff` 與 `/onboarding` 既有呼叫方式不變
- ✅ v1.3.0 的觸發條件與基本流程保留

### Use Cases

| 情境 | v1.3.0 風險 | v1.3.1 補強 |
|------|------------|------------|
| 接手文件內容模糊 | 新 session 不知道做什麼 | 必含 `continuation_task_id` + `next_session_entry` |
| 未 commit 變更遺失 | 進度倒退 | Pre-flight 強制先 commit |
| 接手文件太長又滿 | 二次觸發交接 | 走 `/session-handoff` skill 的極簡格式 |
| 新 session 走錯方向 | 跳過繼續執行 | 強制走 `/onboarding` 讀 plans/ |

---

## [1.3.0] - 2026-08-22 — Feature Release

### Added

- **Context 超限自動交接（context > 70%）**：新增強制交接規則
  - 觸發條件：主對話 token 使用率 > 70%、接近 compact 閾值、Ralph Loop 累計迭代吃滿 buffer
  - 必須執行 4 步：立即停止 → 產出 SESSION_HANDOFF（含繼續入口）→ 標記派工單「⏸️ 暫停（context 超限）」→ 等待新對話
  - 接手文件必含 4 區塊：已完成進度、待執行清單、關鍵決策、繼續入口
  - 與既有流程整合：70-85% 觸發、85-95% 必須交接不可 compact、> 95% 已被搶先觸發
- **新派工單狀態值**：「⏸️ 暫停（context 超限）」——與「⏸️ 暫停」區分，可用 `/status` 或 grep 篩選

### Changed

- **重要原則章節**：新增「Context 超限自動交接（context > 70%）」子節
- **frontmatter**：`version` 1.1.1 → 1.3.0、`last_reviewed` 2026-06-16 → 2026-08-22、`codename` `alt-paths-stable` → `context-handoff`

### Backwards Compatibility

- ✅ 完全向後相容：未觸發條件（context ≤ 70%）時行為與 v1.2.0 相同
- ✅ 既有派工單狀態值「⏸️ 暫停」仍可用，新值「⏸️ 暫停（context 超限）」為附加
- ✅ Ralph Loop 既有行為不變，僅在觸發條件時介入

### Use Cases

| 情境 | v1.2.0 行為 | v1.3.0 行為 |
|------|------------|------------|
| Context 70-85% | 繼續執行，可能撞牆 | 觸發交接，先寫 SESSION_HANDOFF |
| Context 85-95% | 自動 compact 提示 | 強制交接，不可 compact 後繼續 |
| 多任務連續執行 | 易滿載後整批損失 | 每個任務結束前主動檢查 context |

### References

- 對應派工單：原始私有 repo `todo/todo.md`（33 張 skills-guide.html 改進工單） [🏠 本地路徑]
- 對應分析報告：原始私有 repo `skills優化/openspec/PROGRESS_REPORT_2026-08-22_0203.md` [🏠 本地路徑]

---

## [1.2.0] - 2026-08-20 — Feature Release

### Added

- **任務類型識別**：新增「實作任務」與「文件任務」的識別邏輯
  - 識別關鍵字：`蒸餾`、`文件`、`報告`、`分析`、`整理`、`規格書`、`遷移`
  - 文件任務自動跳過分支創建、git commit、merge 等流程
  - 支援 frontmatter `task_type` 欄位明確標記任務類型
  - 支援 `TASK_TYPE_DEFAULT`、`DOC_SKIP_GIT` 環境變數
  - 更新 Ralph Loop 統一 Prompt 與工作流程圖

### Changed

- **派工單表格**：新增「類型」欄位，區分「實作」與「文件」任務
- **工作流程圖**：加入任務類型分支判斷
- **State Mutation**：說明文件任務跳過 git 分支操作的條件

---

## [1.1.1] - 2026-06-16 — Patch Release

### Fixed

- **`find_git_root` fallback 嚴格化**（[P3.3](https://example.com/p3.3)）：`.git` 不再接受檔案型
  - 修正前：`(current / ".git").exists()` — 對檔案與目錄都回傳 True，誤建空檔 `.git` 會被誤判為 git root
  - 修正後：`(current / ".git").is_dir()` — 只接受目錄型 `.git/`，檔案型直接略過、繼續向上找
  - 解決 P2 observation report §痛點 #4
  - 對應 P3-003 task-report
  - 對應 v1.1.1 patch notes

### Tests

- ✅ 1 個新測試：
  - `find_git_root strict (rejects .git file) (v1.1.1)` — 驗證 `.git` 為檔案時 `find_git_root` 回傳 `None`（fail fast）
- ✅ **19/19 自我測試全通過**（從 v1.1.0 的 18/18 提升）

### Backwards Compatibility

- ✅ 完全向後相容：真實 git repo 的 `.git/` 仍為目錄，行為與 v1.1.0 相同
- ✅ v1.1.0 既有 18 個測試零回歸
- ⚠️ 若使用者環境真有「.git 檔案（非目錄）」的怪異結構，行為從「誤判為 git root」改為「視為非 git root」— 屬 fail fast 改善

---

## [1.1.0] - 2026-06-16 — Minor Release

### Added

- **`DISPATCH_PATHS` 環境變數**（[P3.2](https://example.com/p3.2)）：逗號分隔的派工單搜尋清單
  - 支援「替代派工單位置」：團隊可用 `.dispatch/todo.md` 或 `dispatch.md` 等慣例
  - 每個 entry 可為 `.md` 檔案路徑，或目錄（自動附加 `todo.md`）
  - 第一個存在的 entry 勝出；都不存在則 fall through 至既有的 cwd 向上搜尋
  - 解析優先序：`DISPATCH_FILE` > `DISPATCH_PATHS` > `cwd/todo/todo.md` > 向上搜尋
  - 解決 P2 observation report §痛點 #3（低成本高覆蓋）

### Tests

- ✅ 3 個新測試：
  - `DISPATCH_PATHS first match wins (v1.1.0)` — 多個 entry，第一個存在者勝出
  - `DISPATCH_PATHS accepts dir entries (v1.1.0)` — 目錄 entry 自動補 `todo.md`
  - `DISPATCH_PATHS all missing → fallback (v1.1.0)` — 全部不存在時 fall through
- ✅ **18/18 自我測試全通過**（從 v1.0.1 的 15/15 提升）

### Backwards Compatibility

- ✅ 完全向後相容：未設定 `DISPATCH_PATHS` 時，行為與 v1.0.1 完全相同
- ✅ v1.0.1 既有 15 個測試零回歸

---

## [1.0.1] - 2026-06-16 — Patch Release

### Fixed

- **path-derived scope 剝除 `.md` 副檔名**：`scope.service` 不再含副檔名（`cms.md` → `cms`）
- **sub-dispatch 模式正確識別為 single-repo**：`todo/<name>.md` 為單 repo 內分類，非 monorepo service
- **git_root 偵測使用 `path.parent` 而非 cwd**：DISPATCH_FILE 跨目錄時 git_root 正確
  - 修正前：`find_git_root(cwd or Path.cwd())` — 當 DISPATCH_FILE 指向 cwd 之外時 git_root 錯
  - 修正後：`find_git_root(path.parent)` — 永遠以 dispatch 檔案位置為準

### Tests

- ✅ 2 個新測試：
  - `Sub-dispatch in todo/ (v1.0.1)` — 驗證 cms.md → scope.service=cms, type=single-repo
  - `git_root from path.parent (v1.0.1)` — 驗證 DISPATCH_FILE 跨目錄時 git_root 正確
- ✅ **15/15 自我測試全通過**（從 v1.0.0 的 13/13 提升）

### Backwards Compatibility

- ✅ 完全向後相容
- ✅ v1.0.0 既有測試無回歸
- ✅ 真實專案升級測試現在全通過（8/8）

### References

- 觸發：`<專案目錄>/TEST連續作業/openspec/2026-06-16_v1.0-real-upgrade-test.md` [🏠 本地路徑] §4 議題
- 修訂者：維護者
- 修訂日期：2026-06-16

---

## [1.0.0] - 2026-06-16 — `monorepo-stable`

### Added
- **跨專案支援（cross-project support）**：派工單可放在子目錄，自動向上搜尋最近層
- **環境變數覆寫**：`DISPATCH_FILE` / `DEFAULT_BRANCH` 提供 CI/特殊情境明確指定
- **monorepo frontmatter schema**：`scope.{type, service, repo}` + `default_branch` + `report_dir`
- **`dispatch-tools.py` 參考實作**：5 個子指令（resolve / parse / info / scope / test）
- **P2 scope merge**：frontmatter 優先於路徑推導，附 `scope_source` 標記
- **`scope` 子指令**：輕量查詢（含 `--shell` 與 `--verbose` 模式）
- **13 個自我測試**：100% 通過，覆蓋單 repo / monorepo / env 覆寫 / frontmatter 解析 / scope merge

### Documentation
- `## 跨專案使用情境` 章節（4 種情境 + 解析優先序圖 + 環境變數表）
- `## Helper Scripts` 章節（CLI 參考 + 退出碼表）
- `## 演算法規格` 章節（解析虛擬碼 + 優先序表）
- `## 測試案例` 章節（13 個測試清單）
- `## P2 觀察記錄` 章節（11 個情境 + 4 個痛點 + 修正記錄）
- `## Quick Reference` 章節（跨專案指令）
- 全文 Input Contract 從 5 個參數擴展至 8 個
- Failure Modes 新增 F6 設定錯誤層級

### Backwards Compatibility
- ✅ 預設行為完全不變（`todo/todo.md` / `develop` branch / `./report/` 目錄）
- ✅ 無 frontmatter 仍可運作（路徑推導為 fallback）
- ✅ 既有單 repo 專案零變更升級

### Deferred to v1.1+ (P3)
- `workspace.yaml` schema 與解析（multi-repo 支援）
- `DISPATCH_PATHS` 環境變數（替代派工單位置）
- `find_git_root` 嚴格化（拒絕非目錄型 `.git`）
- `services` 子指令（列舉 monorepo 內所有 service）

**啟動條件**：1-2 個月觀察期 + 至少 1 個真實 multi-repo 需求

### References
- 設計提案：`<專案目錄>/TEST連續作業/openspec/2026-06-15_dispatch跨專案支援設計.md` [🏠 本地路徑]
- P2 觀察報告：`<專案目錄>/TEST連續作業/openspec/2026-06-16_p2-observation-report.md` [🏠 本地路徑]
- v1.0 Release Notes：`<專案目錄>/TEST連續作業/openspec/2026-06-16_v1.0-release-notes.md` [🏠 本地路徑]

---

## 版本演進路徑

```mermaid
graph LR
    P0[P0 文件<br/>2026-06-15<br/>契約 770 行] --> P1[P1 實作<br/>2026-06-15<br/>Python 594 行<br/>9/9 測試]
    P1 --> P2[P2 觀察<br/>2026-06-16<br/>+207 行 + 4 測試<br/>13/13 測試]
    P2 --> V100[v1.0 穩定版<br/>2026-06-16<br/>monorepo-stable]
    V100 -.->|需真實需求| V110[v1.1 觀察期後<br/>P3: multi-repo]

    style V100 fill:#a8e6cf
    style V110 fill:#ffeaa7
```
