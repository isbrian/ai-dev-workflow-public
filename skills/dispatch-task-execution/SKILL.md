---
name: dispatch-task-execution
description: Use when reading dispatch file (todo/todo.md) to execute tasks in order, create feature branches, generate per-task execution/analysis reports in ./report/, and update dispatch status
metadata:
  version: 1.12.1
  status: stable
  release_date: 2026-11-30
  last_reviewed: 2026-11-30  # T-066：自我審查產出路徑對齊至 report/
  codename: fast-track
---

# Dispatch Task Execution

更新時間：2026-11-30

> **v1.12.1 patch**（2026-11-30）：將「自我審查」報告產出路徑自 `.claude/reviews/` 對齊至專案根目錄 `report/`（避開並行 Claude CLI 行程對 `.claude/` 的清理；詳見 [CHANGELOG.md](./CHANGELOG.md) 與 [REFERENCE.md](./REFERENCE.md)）。

## Overview

執行派工單（`todo/todo.md`）中的任務，逐項處理並產出**單一任務的執行/分析報告**（存放於 `./report/`）。

**與 create-report 的關係**：本 skill 產出 task-level 報告（每個任務一份）。若需彙整整個開發階段的進度、版本對標、技術變更摘要，請在派工完成後使用 `create-report` skill 產出 phase-level 進度報告，並在「任務執行彙總」章節引用本 skill 產出的單任務報告。

### 與其他報告 skill 的分工

本節由全域規則 `rules/CLAUDE.md` 移入（T-062），全域規則只保留摘要與觸發關鍵字。

| 面向 | dispatch-task-execution | create-report | experience-report |
|------|------------------------|---------------|-------------------|
| **回答的問題** | 這個任務做完了嗎 | 進度到哪、版本落後嗎 | **怎麼做的、踩了什麼、下次注意什麼** |
| **粒度** | Task-level（每任務一份） | Phase-level（每階段一份） | 主題級（每次導入／除錯／決策一份） |
| **產出位置** | `./report/` | `openspec/` 或根目錄 | `./report/`（同 dispatch）|
| **檔名格式** | `{T-XXX}_{需求名稱}_{YYYY-MM-DD_HHmm}_{類型}.md` | `PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md` | `EXPERIENCE_REPORT_{YYYY-MM-DD_HHmm}.md`（+ `.html`）|
| **觸發時機** | 每完成/暫停一個任務 | 每個開發階段結束 | 導入新工具、密集除錯、架構決策之後 |
| **報告類型** | `type: task-report` | `type: phase-report` | `type: experience-report` |
| **時效** | 隨任務結束 | 隨階段結束作廢 | **知識長期有效** |

**協作 SOP**

1. 派工：建立 `todo/todo.md`（含 `T-XXX` ID）
2. 執行：`dispatch-task-execution` 產出 `./report/T-XXX_*.md`
3. 彙整：階段結束時，`create-report` 引用 `./report/` 產出 `openspec/PROGRESS_REPORT_*.md`
4. 沉澱：若本次有**非顯而易見的踩雷或判準**，`experience-report` 產出 `./report/EXPERIENCE_REPORT_*.md` + `.html`

第 4 步不是每次都要做——例行的小修小補沒有可記的教訓，寫了只是增加雜訊。

**共用資源**

- 完整 SOP：`skills/dispatch-task-execution/CHANGELOG.md` 與 `SKILL.md`
- 狀態詞彙表：以 `skills/dispatch-task-execution/SKILL.md` 為主，`skills/create-report/SKILL.md` 引用之

## When to Use

- 收到「開始執行」指令，或需要依序處理 `todo/todo.md` 中的待執行任務
- 使用 Ralph Loop 自動執行待處理任務，或派工完成後搭配 `create-report` 彙整階段報告

## 觸發方式

- **對話觸發（預設）**：收到「開始執行」→ 讀取 `todo/todo.md` → 找出待處理項目 → 依序執行。
- **Ralph Loop 觸發（可選）**：`/ralph-loop "執行所有待執行的派工單任務，每個任務遵循 dispatch-task-execution 規則（單任務最多重試 3 次），完成後說 ALL_DONE" --completion-promise "ALL_DONE" --max-iterations 30`

### Ralph Loop 統一 Prompt

```text
我目前在 {當前目錄} 工作。每次迭代時：
1. 讀取 todo/todo.md，找出第一個「待處理」項目（狀態為空白、「待執行」或「🔄 重試中 (n/3)」）
2. 識別任務類型：檢查是否符合「輕量通道」或含「蒸餾/文件/報告/分析/整理/規格書/遷移」關鍵字
3. 若為文件任務：跳過分支建立，執行並產出報告，更新狀態為「✅ 完成」並繼續下一項
4. 若為實作任務：
   4a. 確認規格書 todo/spec/{需求名稱}.md 存在且充足（輕量通道除外）；不足則標記「⏸️ 暫停」並產出分析報告
   4b. 建立 feature 分支，實作，完成後 commit
   4c. 若實作或驗證失敗：
       - 重試未達上限（預設 3 次）：切回 develop，將 todo/todo.md 重試次數 +1、狀態改為「🔄 重試中 (n/3)」並 commit（嚴禁未更新 todo/todo.md 即進入下一輪迭代）
       - 重試已達上限或無法更新 todo/todo.md：切回 develop，標記「⏸️ 暫停」、產出含「原地打轉分析」的分析報告並 commit
   4d. 若成功：切回 develop（依專案政策執行或不執行 Merge），將狀態標記為「✅ 完成」並 commit
5. 繼續下一項直到無「待處理」項目，所有項目皆有明確終態（✅完成/⚠️等待/⏸️暫停）時輸出 ALL_DONE
```

### 特殊狀態與重試上限

| 狀態 | Ralph 行為 |
|------|-----------|
| `空白` 或 `待執行` | 作為當前任務處理 |
| `🔄 重試中 (n/3)` | 續行重試（單任務最多重試 **3 次**；`n >= 3` 時轉為 `⏸️ 暫停` 並產出含「原地打轉分析」的分析報告） |
| `⚠️ 等待git commit` | 嘗試完成 commit（不進行 Merge） |
| `⚠️ Merge失敗` / `⚠️ Merge衝突` | CI 失敗或合併衝突，跳過並繼續下一任務 |
| `暫停` / `⏸️ 暫停` | 跳過，繼續下一項 |

## 重要原則

### 執行中的溝通規則（硬性）

1. **開始前**：超過 2–3 步的工作先建立 todo，同一時間僅一項為 `in_progress`。
2. **過程中**：有實質進展、重要發現、風險或方向改變時以 1–2 句回報，不逐指令洗版。
3. **工具結果回來後再下結論**：送出指令或編輯不等於成功，讀結果後才能宣告完成或通過。
4. **問題先正面回答**、**確認與推測分開**、**有缺口明說（如 8/10）**、**說下一步就直接做**（除非需人工決策）。
5. **禁止**：用「應該／大概／看起來」代替驗證、只講做法不動手、被指違規先辯解、重問已知資訊、尚有未完成 todo 就輸出 `done`／`ALL_DONE`、把局部成功當整張工單完成。

### 資料庫變更與分支原則

- **資料庫變更（強制）**：必須建立 Migration 檔案處理；**嚴禁**直接執行 SQL 或在報告寫「需自行執行 SQL」。無法建立 Migration 時必須標記 `⏸️ 暫停` 並產出分析報告。
- **分支與 Merge**：實作任務永遠從 `feature/{需求名稱}` 分支工作，完成後切回預設分支（預設 `develop`）；合併衝突或 CI 失敗時立即中止等待人工處理。

### Context 超限自動交接（context > 70%）

當 `context-monitor.sh` PostToolUse 累計 ≥ 70%、主對話接近 `compact` 閾值、或命中下方**觸發 D** 時，必須先交接再繼續。

> ⚠️ **觸發 D 違規強制停止 SOP（硬性）**：當使用者訊息含「為什麼沒照規則執行／違反自己寫的規則／規則是寫好看的嗎／這不是重點嗎／規則改為必須遵守／規則必須遵守／為什麼不遵守規則／不要再犯」任一關鍵字時（除非使用者明示「這次不算違規」），**必須依序執行 5 步不可跳過**：
> 1. **立即停止當前動作**（不可繼續執行、不可 commit）
> 2. **直接承認違規**（不繞彎、不解釋、不先給選項）
> 3. **寫補丁到下個 patch**（產出 spec + CHANGELOG）
> 4. **同步執行交接**（Pre-flight → 寫入 `plans/session-handoff-*.md` 交接檔 → 標記暫停）
> 5. **停止對話**（不可繼續下一任務）

#### Hook 強制監控（`~/.claude/scripts/context-monitor.sh` v1.2.0）

| 累計使用率 | 動作 | 退出碼 | 可繞過 |
|-----------|------|--------|--------|
| < 50% | 靜默 | 0 | — |
| 50-70% | 警告（stderr 訊息）| 0 | — |
| 70-90% | 攔截（交接寫檔豁免 `exit 0`）| 2 | ✅ 寫 session 專屬 bypass file |
| ≥ 90% | 強制攔截（僅交接檔與派工單寫入豁免 `exit 0`）| 2 | ❌ |

**Session 專屬 bypass（僅 70-90% 且經使用者同意）**：`echo "使用者同意繼續 - $(date -u +%Y-%m-%dT%H:%M:%SZ)" >> ~/.claude/state/context-monitor-bypass-<session_id>`。

#### Pre-flight 與交接讀寫 SOP

1. **Pre-flight 檢查（觸發前必過）**：① 所有變更已 commit（含 `WIP: T-XXX`）；② 70-90% 時跑測試確認基準，**≥ 90% 強制攔截時跳過高輸出測試並在交接檔註明**；③ `git status` 無計畫外半成品；④ `plans/` 可寫入。
2. **寫入側**：直接寫入 `plans/session-handoff-{YYYY-MM-DD_HHmm}.md` 交接檔（frontmatter 必含 `type: session-handoff`、`generated_at`、`covers_period`、`continuation_task_id`、`dispatch_file`、`trigger`、`handoff_reason`、`next_session_entry`），將派工單標為 `⏸️ 暫停（context 超限）` 並**立即停止當前對話**。（該兩類檔案寫入享有 hook 豁免，不會被 `exit 2` 阻擋。）
3. **讀取側**：新 session 啟動時由 `~/.claude/scripts/onboarding-auto-detect.sh`（`SessionStart[startup|resume|clear]`）自動掃描最新交接檔、核對 `continuation_task_id` 是否仍在 `todo/todo.md` 內，並直接輸出繼續指引，無須手動輸入特定密語。

---

## 規則強制執行公約

> 規則 2/3/4 為人工 SOP（無配套 CLI 子指令）；`dispatch-tools.py` 實際子指令見下方「Helper Scripts」。

1. **規則 1：觸 D 違規強制停止（🔴 硬性）** — `停止 → 承認 → 補丁 → Pre-flight + handoff + 暫停 → 停止對話` 五步不可繞道。
2. **規則 2：工時預估 SOP（🟡 SOP）** — 開單前先搜尋 `~/.claude` 與專案內既有實作並評估覆蓋率（可與「規格撰寫前盤點」第 1 項合併執行）：覆蓋率 `>= 80%` 降為評估型（1h），`< 80%` 列出重複風險，結果寫入規格書盤點表。
3. **規則 3：過度不採用反思 SOP（🟡 SOP）** — 連續 **≥ 3 張工單**結論為「不採用／不啟用／不整合」時，必須在 `task-report` 新增 `## 過度不採用反思` 段落逐項反向論證；若確認過度保守，將派工單狀態設回合法狀態 **`待執行`**（說明欄註記 `經過度不採用反思重啟評估（限 1 次）`）重新評估，若重評後仍不採用則以 `✅ 完成` 結案，防止評估乒乓迴圈。
4. **規則 4：規則一致性檢查（🟢 SOP＋部分檢查）** — commit 前核對修改的 `.md` 是否與 `~/.claude/CLAUDE.md` 及專案 `CLAUDE.md` 對齊、修改 `todo.md` 時 commit 訊息含 `T-XXX`；`CLAUDE.md`／`AGENTS.md` 的 Herdr 區塊由 `scripts/verify-environment.sh`（`[E_RULE_DRIFT]`）檢查。
5. **規則 5：Always-on 規則矩陣（🟢 矩陣對齊）** — 核心規則（context 監控、派工單驗收欄位、結案衛生含缺報告與未來時間）由 `context-monitor.sh` 與 `verify-check.py`＋`verify-check-hook.sh` 自動檢查；流程改進與輔助核對規則維持 SOP。

---

## 跨專案使用情境

- **路徑解析優先序（高到低）**：`DISPATCH_PATHS`（逗號分隔，第一個存在者勝出；目錄自動補 `todo.md`） → `DISPATCH_FILE`（不存在直接報錯） → `cwd/todo/todo.md` → 向上逐層搜尋至 git repo root → 找不到則 `F1 致命`。
- **環境變數**：`DISPATCH_FILE`、`DISPATCH_PATHS`、`SPEC_DIR`（預設 `todo/spec/`）、`DEFAULT_BRANCH`（預設 `develop`）、`REPORT_DIR`（預設 `./report/`，monorepo service 為 `./report/{service}/`）、`BRANCH_PREFIX`（預設 `feature/`）、`WORKSPACE_CONFIG`（預設 `workspace.yaml`）、`RETRY_LIMIT`（預設 `3`）。
- **派工單選填 frontmatter**：支援 `scope: {type: monorepo|multi-repo|single-repo, service: ...}`、`default_branch`、`task_type: document|implementation`、`exempt_ids: [...]`；無 frontmatter 時預設 `single-repo`＋`develop`。

### `workspace.yaml` schema

權威位置為本機 `~/.claude/workspace.yaml`（含本機絕對路徑，不進版控；查找優先序：`WORKSPACE_CONFIG` env > `~/.claude/workspace.yaml` > `cwd/workspace.yaml`）：

```yaml
repos:
  - name: ai-dev-workflow                    # 必填，唯一識別（頁籤名與 API key）
    path: ~/Documents/專案/ai-dev-workflow    # 必填，repo 根目錄（相對路徑以 workspace.yaml 所在目錄為準）
    todo: todo/todo.md                       # 選填，相對於 path（禁絕對路徑與 .. 越界）
```

單一 repo 路徑不存在或讀取失敗時僅標記該 repo（`services` 印 `（不存在）`、UI 唯讀），不影響其他 repo。

## 目錄結構

### 派工單檔案

統一使用 `todo/todo.md`，依上到下順序處理：

```markdown
| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-001 | ✅ 完成 | 實作 | 任務 A | **結案（2026-11-30）**：merge `abc1234`、tag `v1.0`；完成摘要。[執行報告](../report/T-001_任務A_2026-11-30_1200_執行報告.md)・[規格書](spec/T-001-任務A.md) | 0 | - |
| T-002 | 待執行 | 實作 | 任務 B | 修改重點與驗收摘要。[規格書](spec/T-002-任務B.md) | 0 | - |
```

- **暫停原因**：狀態為 `⏸️ 暫停` 時必填（規格書不足 / 重試達上限 / 原地打轉 / 環境問題 / 等待人工決策），其餘填 `-`。

### 派工單結案列字數與歷史歸檔規範

- **結案列精簡原則**：新結案工單在 `todo/todo.md` 的「說明」欄以 **150 字內**為原則，僅記錄「1 句結論摘要＋commit/tag＋執行報告／規格書連結」（且不殘留 `原說明：`／`待做：` 開單字眼）；詳細過程與測試數據一律寫在 `./report/T-XXX_*.md`，避免 `todo/todo.md` 無限膨脹。
- **歷史歸檔慣例（選用）**：當活躍 `todo/todo.md` 內 `✅ 完成` 工單超過 50 張時，可將早期已結案列移入 `todo/archive/todo-YYYY-QN.md`（保留相同 Markdown 表頭供查閱，活躍 `todo/todo.md` 僅留近期與未完成工單）。

### Cycle Time 追蹤（P2）

每份 `task-report` frontmatter 應帶 `started_at`（實際開始實作時間；若 `grill-me` 先寫入初始值，接手實作時覆寫之）與 `completed_at`（`✅ 完成` 時必填，`⏸️ 暫停` 時省略），格式皆為 `YYYY-MM-DD_HHmm`（必須以 `date '+%Y-%m-%d_%H%M'` 取真實時間，晚於當下會觸發 `verify-check.py` 警告）。

## 檔案更新規則

- **規格書（`todo/spec/{需求名稱}.md`）**：**開工前快照，結案時不修改、不回填 commit 或打勾**；commit、tag 與驗收結果一律記在派工單結案列與執行報告。
- **報告（`./report/`）**：每個任務結束（完成或暫停）皆**必須**產出對應報告於 `./report/`。

## 任務類型識別

### 類型識別關鍵字與兩種流程差異

說明或需求欄含 `蒸餾`、`文件`、`報告`、`整理`、`重構文件`、`分析`、`研究`、`規格書`、`遷移文件`（或 frontmatter `task_type: document`）視為**文件任務**，否則為**實作任務**（可用 `TASK_TYPE_DEFAULT`、`DOC_SKIP_GIT` 環境變數調整）：

| 步驟 | 實作任務 | 文件任務 | 輕量通道（Fast-Track） |
|------|---------|---------|----------------------|
| 獨立規格書 `todo/spec/` | ✅ 需要 | ⚠️ 簡化／選填 | ❌ 免建（寫於 `todo.md` 說明欄） |
| 建立 feature 分支 | ✅ 需要 | ❌ 不需要 | ✅ 需要（無並行時免獨立 worktree） |
| 寫檔安全與測試驗證 | ✅ 需要 | ✅ 寫檔與連結驗證 | ✅ 需要 |
| 更新派工單與產出報告 | ✅ 需要 | ✅ 需要 | ✅ 需要（精簡版報告） |

### 輕量通道（Fast-Track）

符合以下**全部條件**的小型變更可走輕量通道，減少重複文書摩擦：

1. **量化門檻**：修改檔案數 **≤ 3 個**，且總增刪行數 **≤ 20 行**。
2. **性質限制**：僅限純文件說明更正、錯字／斷鏈修補、註解或無行為改變的微小文字對齊；**不涉及**程式／腳本執行邏輯、Hook 攔截規則、JSON Schema 契約或安全邊界變更。
3. **簡化與底線**：免建立獨立 `todo/spec/T-XXX.md`（開單時直接在 `todo/todo.md` 說明欄寫明修改點與驗收條件，結案時改寫為 ≤150 字結案摘要）；單人無並行時可免開獨立 worktree。**不可省略底線**：`check-unicode-safety.js`、`ja-vocab-check.sh`、相關驗證指令、精簡版 `report/T-XXX_*_執行報告.md` 與版本契約 tag 判定一律照常執行。

## Core Pattern 與工作流程

```mermaid
flowchart LR
    A["讀 todo/todo.md 找首筆待處理"] --> B{"任務類型"}
    B -->|文件任務| C["直接執行 → 產報告 → 標 ✅ 完成"]
    B -->|實作／輕量| D{"規格充足？"}
    D -->|否| P["產分析報告 → 標 ⏸️ 暫停"]
    D -->|是| E["feature 分支實作與驗證"]
    E -->|通過| F["commit → 產執行報告 → 後處理／Merge → 標 ✅ 完成"]
    E -->|失敗 < 3 次| R["切回 develop 更新重試次數 n/3 → 重試"]
    E -->|失敗達 3 次或打轉| P
```

### 識別原地打轉的信號

出現以下任一信號即視為原地打轉，應立即跳出重試循環、標記 `⏸️ 暫停` 並產出含 `## 原地打轉分析` 的分析報告：
- **錯誤訊息相同**（連續 2 次失敗錯誤訊息 80% 相似）
- **修改無實質變化**（diff 僅改動空行、註解或變數名）
- **測試非預期 flaky** 或 **環境／權限／網路錯誤**（無法靠改程式碼解決）

## 規格撰寫前盤點（必做）

撰寫實作類規格書前必須完成以下 4 項檢核，並將結果貼入規格書：

| 檢核項目 | 結果 | 不改或已列入影響範圍的理由 |
|---------|------|---------------------------|
| 同概念盤點（`grep`） | 搜尋關鍵字涵蓋 `README`、`docs/`、`herdr/`、`rules/`、`skills/`、範本、同步清單與 `openspec/` 的命中清單 | 逐項註明已列入影響範圍，或說明不需修改的理由 |
| 既有假設盤點 | 目標解析器／檢查器對欄數、表頭、預設值、豁免清單或路徑的既有假設 | 說明實際輸入是否符合，不符處已納入規格 |
| 安全邊界列舉 | 涉及 log、URL、token、路徑或外部輸入的變形案例（如 `user:token@`、`..` 穿越） | 已將全部邊界變形納入驗收案例，或不涉及敏感輸入 |
| 環境差異 | 確認 worktree（無 `.venv`、`rd-gemini` 無 `git`）、sandbox、CI 皆可執行 | 標註可行指令，或寫明跨環境驗證分工 |

## 規格書格式

位置：`todo/spec/{需求名稱}.md`（若規格書不存在則自動建立含「待確認／可能原因／驗證方向」的排查模板並預設 `暫停`）。

```markdown
# {需求名稱}

更新時間：YYYY-MM-DD

## 基本資訊
| 項目 | 內容 |
|------|------|
| 分支 | feature/{需求名稱} |
| 影響範圍 | |
| 版本契約 | 是否命中必打 tag 條件 |

## 背景與目的
[說明為什麼要做這件事]

## 規格撰寫前盤點
[貼入上方 4 列檢核表]

## 實作內容
[修改檔案與具體變更]

## 驗收標準
- [ ] ...
```

## 分支命名規則

實作中為 `feature/{需求名稱}`（允許中文與 `-`，`【】` 替換為 `[]`）；實作完成待合併時重新命名為 `end/{需求名稱}`。

## 報告格式

### 報告 frontmatter（強制）

```yaml
---
type: task-report        # 固定值
task_id: T-XXX           # 與檔名前綴一致（schema 亦相容舊別名 id）
name: 任務名稱            # 與派工單需求欄一致
status: ✅ 完成          # 或 ⏸️ 暫停（見 skills/REFERENCE.md §3）
retry_count: 0
pause_reason: "-"
started_at: 2026-06-03_0900
completed_at: 2026-06-03_1700   # ⏸️ 暫停時省略
generated_at: 2026-06-03_1700
---
```

選填欄位：`scope`、`branch`、`spec`、`umbrella`、`progress`。

- **執行報告**（`./report/{T-XXX}_{需求名稱}_{YYYY-MM-DD_HHmm}_執行報告.md`）：含基本資訊、需求說明、實作內容、執行紀錄（嘗試歷程＋原地打轉檢查）、交接備註。
- **分析報告**（`./report/{T-XXX}_{需求名稱}_{YYYY-MM-DD_HHmm}_分析報告.md`）：資訊不足或重試達上限時產出，含基本資訊、待確認問題、`## 原地打轉分析`（失敗模式摘要、判斷、可能原因、建議處置）、建議方向與參考資料。

## 任務完成後處理流程

### 後處理步驟與 Auto-Merge

1. **更新交接紀錄**（若有 `SESSION_HANDOVER` 則標記 merge 待執行）
2. **分支重新命名**：`feature/{需求名稱}` → `end/{需求名稱}`
3. **執行 CI 檢查**：lint + 型別檢查 + 單元測試（任一失敗則改標 `⚠️ Merge失敗`，不執行 merge）
4. **Auto-Merge**：切回 `develop` 合併 `end/{需求名稱}`（若發生衝突立即 `git merge --abort` 並改標 `⚠️ Merge衝突`，絕不自動解衝突）
5. **QA 觸發判斷（選配）**：僅在「非 PR 人工閘門專案」、「任務狀態為 `✅ 完成` 且 Auto-Merge 成功」、且當前專案存在 `{git_root}/.claude/skills/qa-verification/SKILL.md` 三者同時成立時，以 merge 前記下的 base SHA 與 merge 後的 head SHA 呼叫該專案的 `qa-verification` skill；缺少該 skill 或屬 PR 閘門專案時直接跳過。

### 收尾驗證（verification-before-completion，任務層級）

將狀態改為 `✅ 完成` **之前**必須依序完成：① 實際執行程式碼／測試 → ② 讀完整輸出與 exit code → ③ 逐項核對驗收標準 → ④ 檢查 `git diff` 確認無多餘變更 → ⑤ 有 fresh evidence 才可宣稱完成。

### 自我審查（self-review，dispatch 層級）

當本次 dispatch 所有任務皆完成後：

| 步驟 | 動作 |
|------|------|
| 1 | `git log --oneline -N` 收集本次 dispatch 對應的 task commits（無 commit 則跳過） |
| 2 | 對變更執行 `code-review` skill 檢查 |
| 3 | 彙整總體 verdict（任一 `fail` → `fail`；有 `warn` 無 `fail` → `warn`；全過 → `pass`） |
| 4 | 產出報告 — `report/{dispatch_completed_at}_dispatch-{N}_審查報告.md`（遵循 `code-review` 規範統一放 `report/`，避開 `.claude/` 以防並行行程清理） |
| 5 | `pass`／`warn` 才算整體完成；`fail` 則標記 `⏸️ 暫停（self-review fail）` 等待人工處理 |

## Helper Scripts

[`scripts/dispatch-tools.py`](scripts/dispatch-tools.py) 提供派工單解析、frontmatter 解析、workspace 聚合與本機瀏覽器編輯介面。完整 CLI 輸出範例、演算法虛擬碼、37 項測試明細與 P2 演進紀錄見 **[REFERENCE.md](./REFERENCE.md)**。

| 子指令 | 用途 |
|--------|------|
| `dispatch-tools.py resolve` | 解析派工單路徑（支援 `--cwd`、`--json`）|
| `dispatch-tools.py parse FILE` | 解析 frontmatter（支援 `--json`）|
| `dispatch-tools.py info` | 解析 + 聚合所有設定輸出 JSON |
| `dispatch-tools.py scope` | 輕量查 scope（支援 `--shell`、`--verbose`）|
| `dispatch-tools.py test` | 執行 37 個自我測試 |
| `dispatch-tools.py ui` | 開本機瀏覽器編輯派工單（`127.0.0.1`＋`X-Token`，手術式改格）；`--workspace` 開啟全區多 repo 頁籤 |
| `dispatch-tools.py services` | 列出 `workspace.yaml` 內所有 repo 的路徑與工單狀態統計 |

標準開發環境使用 `ai-dev-workflow` 根目錄鎖定的 Python 3.11 `.venv`（單檔 `resolve`／`ui` 僅用標準庫，不需 PyYAML）：

```bash
env -u VIRTUAL_ENV -u UV_PROJECT -u UV_PROJECT_ENVIRONMENT uv sync --locked --python 3.11 --no-python-downloads --no-build
.venv/bin/python -B skills/dispatch-task-execution/scripts/dispatch-tools.py test
```

## Self Contract

> `skill-orchestration` 編排層讀取的正式契約（規範來源：[skills/REFERENCE.md §9](../REFERENCE.md#9-skill-契約)；編排層本體公開版未收錄）。

### Input Contract

| 參數 | 型別 | 預設 | 必填 | 說明 |
|------|------|------|------|------|
| `dispatch_file` | path | `todo/todo.md` | 否 | 派工單檔案路徑 |
| `spec_dir` | path | `todo/spec/` | 否 | 規格書目錄 |
| `workspace_config` | string | `workspace.yaml` | 否 | 環境變數值；實際解析路徑見 `workspace.file` |
| `workspace` | object | `null` | 否 | 跨 repo 派工單資訊：`{file, repos, error}` |
| `retry_limit` | int | `3` | 否 | 單任務最大重試次數 |
| `branch_prefix` | string | `feature/` | 否 | feature 分支前綴 |
| `dry_run` | bool | `false` | 否 | 預覽模式（不實際改檔）|

### Output Contract

| 產出 | 類型 | 強制性 | 說明 |
|------|------|--------|------|
| `./report/T-*_執行報告.md` | `task-report` | 條件 | `✅ 完成` 時產出 |
| `./report/T-*_分析報告.md` | `task-report` | 條件 | `⏸️ 暫停` 或原地打轉時產出（含「原地打轉分析」章節） |

### State Mutation

| 檔案／目標 | 動作 | 觸發時機 |
|-----------|------|---------|
| `todo/todo.md` | 更新狀態、說明與重試次數 | 任務完成、失敗重試或暫停時 |
| `git branch` / `commit` / `merge` | 建 `feature/`、提交、改名 `end/`、合併至 `develop`（衝突即 `--abort`） | 實作任務各階段 |

### Execution Constraints

| 欄位 | 值 | 理由 |
|------|-----|------|
| `readonly` | `false` | 建立/切換分支、commit、merge 與更新派工單皆為寫入動作 |
| `is_background` | `true` | 支援 Ralph Loop 無人值守迭代；卡關時自我標記暫停並產出分析報告 |
| `model` | `inherit` | 判斷原地打轉、決定重試或暫停需與主對話同級推理能力 |

### Handoff Status & Failure Modes

- **Handoff Status**：`ok`（全部 `✅ 完成`）、`partial`（部分完成、其餘暫停）、`failed`（`F1` 派工單不存在或非 git repo 等致命錯誤）。
- **Failure Modes**：`F1 致命`（無派工單／非 git repo → `failed`）、`F2 步驟失敗`（達 `retry_limit` → 該單 `⏸️ 暫停`、整體 `partial`）、`F3 部分失敗`（規格不足 → 該單 `⏸️ 暫停`、繼續下一單）、`F4 契約不符`（ID 非 `T-XXX` → `⏸️ 暫停`）、`F5 Merge 失敗／衝突`（標 `⚠️ Merge失敗`／`⚠️ Merge衝突`，繼續下一單）。

### Example Invocation

```json
{
  "step_id": "dispatch",
  "skill": "dispatch-task-execution",
  "status": "ok",
  "started_at": "2026-06-04_0900",
  "completed_at": "2026-06-04_1700",
  "artifacts": [{ "path": "report/T-001_CMS會員整合_2026-06-04_1400_執行報告.md", "type": "task-report" }],
  "exposes": { "completed_tasks": ["T-001"], "paused_tasks": [] },
  "errors": [],
  "warnings": []
}
```

## Common Mistakes

| 錯誤 | 正確做法 |
|------|---------|
| 直接在 `develop` 實作程式碼 | 實作任務一律從 `feature/` 分支工作 |
| 完成或暫停後漏產報告、漏更新 `todo.md` | 每次結束都必須更新 `todo/todo.md` 並在 `./report/` 產出報告 |
| 結案時回頭修改規格書，或在 `todo.md` 塞千字流水帳 | 規格書為開工前快照不回填；`todo.md` 結案列限 ≤150 字摘要＋報告連結 |
| 失敗跨迭代重跑卻未更新 `todo.md` 重試次數 | 切回 `develop` 先將重試次數 `+1` 並 commit，否則直接標 `⏸️ 暫停` |
| 直接執行 SQL 或在報告寫「需自行執行 SQL」 | 必須建立 Migration 檔，無法建立時標記 `⏸️ 暫停` 並產出分析報告 |
