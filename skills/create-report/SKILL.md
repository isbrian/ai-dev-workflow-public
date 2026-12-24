---
name: create-report
description: 自動檢索 git logs 與修改檔案，生成開發進度報告 PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md。適用於每階段開發結束後需要結案報告的場景。
user-invocable: true
metadata:
  version: 1.0.0
  last_reviewed: 2026-06-03
---

# 建立開發進度報告

> **共用規格引用**
>
> - 狀態符號定義：[REFERENCE §3 共用狀態詞彙表](../REFERENCE.md#3-共用狀態詞彙表status-vocabulary)
> - 暫停子狀態定義：[REFERENCE §4 暫停原因子狀態表](../REFERENCE.md#4-暫停原因子狀態表pause-reason-sub-states)
> - 報告檔名命名規範：[REFERENCE §5 報告檔名命名規範](../REFERENCE.md#5-報告檔名命名規範naming-conventions)
> - frontmatter 規範：[REFERENCE §6 frontmatter 規範](../REFERENCE.md#6-frontmatter-規範)
> - 目錄與路徑約定：[REFERENCE §7 目錄與路徑約定](../REFERENCE.md#7-目錄與路徑約定)

過程都用 **繁體中文** 溝通
**Announce at start:** "I'm using the create-report skill to generate the development progress report."

## Overview

此技能會自動完成以下工作：

1. 檢索專案 git logs 與本次修改的所有檔案
2. 聯網搜尋目前使用之核心框架的最新穩定版本或安全性更新
3. 在 `openspec/` 目錄（如不存在則放根目錄）生成 `PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md`
4. 說明 /compact 命令無法執行（Claude Code CLI 中不存在此命令）

**Core principle:** 自動化檢索 → 技術對標 → 格式化報告產出。

**與 dispatch-task-execution 的關係**：本 skill 產出**階段性進度報告**（phase-level）。如本階段使用了 `dispatch-task-execution` skill 派工，請在「五之二、任務執行彙總」章節彙整任務執行結果（完成數、重試數、暫停數），並引用 `../report/` 下的單任務報告。

**與 experience-report 的關係**：本 skill 回答「**進度到哪、完成了什麼**」，[`experience-report`](../experience-report/SKILL.md) 回答「**怎麼做的、踩了什麼、下次注意什麼**」。兩者可並存且互相連結，不重複內容——進度報告在下個階段開始時就沒人看了，經驗報告則長期有效。使用者說「產出報告」「製作報告」時兩邊都可能指，分不出來就問一句，不要猜。

**共用狀態詞彙表**：本 skill 採用 [REFERENCE §3 共用狀態詞彙表](../REFERENCE.md#3-共用狀態詞彙表status-vocabulary) 為唯一來源（含 ⏸️ 暫停子狀態見 [REFERENCE §4](../REFERENCE.md#4-暫停原因子狀態表pause-reason-sub-states)）。

---

## Step 1：自動檢索（git logs 與修改檔案）

### 1-1 檢查是否為 Git Repo

```bash
git log --oneline -20 2>/dev/null || echo "NOT_A_GIT_REPO"
```text
- **如有 git repo**：取得最近 20 條 commit log，擷取標題、主題、作者、日期
- **如非 git repo**：說明「本次專案並非 git 倉庫，改以手動編輯形式留存變更」

### 1-2 確認 openspec 目錄

```bash
ls openspec/ 2>/dev/null || ls openspec 2>/dev/null || echo "NO_OPENSPEC_DIR"
```text
- **如有 `openspec/`**：報告輸出至 `openspec/PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md`
- **如無**：輸出至根目錄 `PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md`

### 1-2.5 確認本階段是否使用 dispatch-task-execution

```bash
# 檢查 ./report/ 目錄是否存在（task-level 報告位置）
ls -la ../report/ 2>/dev/null | head -20 || echo "NO_TASK_REPORTS"
```text
- **如有 `../report/`**：本階段有 task-level 報告，**必須填寫「五之二、任務執行彙總」章節**
- **如無**：本階段無使用 `dispatch-task-execution`，「五之二、任務執行彙總」可標記為「N/A」

### 1-3 列出本次修改的檔案

若是 git repo，執行：

```bash
git diff --name-only HEAD~10..HEAD 2>/dev/null
git diff --cached --name-only 2>/dev/null
```text
若非 git repo，掃描以下常見變更位置：

- `docker/`（Dockerfile, compose 等）
- `fifa-api/`（composer.json, 程式碼）
- `fifa-client/`（前端 assets）
- `doc/`、`docs/`（文件）

---

## Step 2：技術對標（聯網搜尋框架版本）

### 2-1 確認專案使用的框架

根據以下檔案判斷框架種類：

| Framework | 判斷方式 |
|-----------|---------|
| PHP/ThinkPHP | `fifa-api/composer.json` 中 `topthink/framework` |
| Node.js/Express | `**/package.json` 中的 `dependencies` |
| Python | `requirements.txt`、`pyproject.toml` |
| Go | `go.mod` |
| Docker | `docker-compose.yml` 中的 `image` 版本 |

### 2-2 搜尋最新版本

**PHP 生態**（使用 Composer）：

```bash
composer show topthink/framework --all 2>/dev/null | grep "versions"
composer show topthink/think-orm --all 2>/dev/null | grep "versions"
```text
**Node.js 生態**（使用 npm）：

```bash
npm show express@latest version
npm show axios@latest version
npm show <package>@latest version
```text
**Docker Images**：

```bash
docker images --format "{{.Repository}}:{{.Tag}} {{.CreatedAt}}"
```text
### 2-3 安全性檢查（Node.js）

```bash
npm audit --json 2>/dev/null
```text
### 2-4 版本對照表

產出以下格式的對照表：

| 套件 | 目前版本 | 最新穩定版 | 建議 |
|------|---------|-----------|------|
| ... | ... | ... | ... |

---

## Step 3：生成進度報告

### 報告檔名規範（與 dispatch-task-execution 統一）

> 完整檔名規範見 [REFERENCE §5 報告檔名命名規範](../REFERENCE.md#5-報告檔名命名規範naming-conventions)。本 skill 產出 phase-report，檔名格式：`openspec/PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md`，範例：`openspec/PROGRESS_REPORT_2026-06-03_1430.md`。

### 報告 frontmatter（強制）

> 完整 frontmatter 規範見 [REFERENCE §6.3 phase-report frontmatter](../REFERENCE.md#63-phase-report-frontmatter)。可用 [`scripts/validate-frontmatter.py`](../scripts/validate-frontmatter.py) 自動驗證。

```yaml
---
type: phase-report       # 固定值
generated_at: 2026-06-03_1430
covers_period: 2026-05-01 ~ 2026-06-03
dispatch_used: true
task_report_count: 8
---
```text
### 報告內容架構

```markdown
# {ProjectName} 開發進度報告 ({Year-MM})

**報告日期**: {YYYY-MM-DD}
**涵蓋期間**: {StartDate} ~ {EndDate}
**報告版本**: v1.0

---

## 一、本次階段完成目標

| 目標 | 狀態 | 說明 |
|------|------|------|
| ... | ✅/⚠️/❌ | ... |

---

## 二、本次修改檔案清單

| 檔案 | 動作 | 變更摘要 |
|------|------|---------|
| ... | 新增/修改/刪除 | ... |

---

## 三、框架版本對照（技術對標）

> 搜尋時間：{timestamp}

### PHP 生態

| 套件 | 目前版本 | 最新穩定版 | 建議 |
|------|---------|-----------|------|
| ... | ... | ... | ... |

### Node.js 生態

| 套件 | 目前版本 | 最新版本 | 安全性建議 |
|------|---------|---------|-----------|
| ... | ... | ... | ... |

---

## 四、技術變更摘要

### 新增功能
...

### 重構變更
...

---

## 五、效能 / 風險評估（Software Architect 角度）

### 架構健壯度

| 項目 | 評分 | 說明 |
|------|------|------|
| ... | ⭐... | ... |

### 風險識別

| 風險 | 等級 | 緩解措施 |
|------|------|----------|
| ... | 🔴/⚠️/🟡 | ... |

---

## 五之二、任務執行彙總（搭配 dispatch-task-execution 使用）

> **適用情境**：本階段若有使用 `dispatch-task-execution` skill 派工，請填寫本節彙整。

### 報告連結驗證

填寫本節前，**先驗證**所有 task-level 報告路徑可達：

```bash
# 確認 ./report/ 目錄存在於專案根目錄
ls -la ../report/ 2>/dev/null || echo "⚠️ 找不到 ./report/，請確認本報告位於 openspec/ 下且相對路徑正確"
```text
填寫引用時使用相對路徑 `../report/{T-XXX}_{需求名稱}_{YYYY-MM-DD_HHmm}_{類型}.md`。

### 任務狀態統計

> 從 `todo/todo.md` 統計，**按狀態分組**（對應共用詞彙表）。

| 狀態 | 數量 | 佔比 | 說明 |
|------|------|------|------|
| ✅ 完成 | ... | ...% | 已 commit、待人工 merge |
| 🔄 重試中 (n/3) | ... | ...% | 階段結束時仍重試中（罕見） |
| ⏸️ 暫停 | ... | ...% | 見下方「暫停原因分布」 |
| ⚠️ 等待git commit | ... | ...% | 程式完成未提交 |
| ❌ 失敗 | ... | ...% | 階段結束前已標記終態失敗 |
| **總計** | ... | 100% | |

### 暫停原因分布

> 從派工單的「暫停原因」欄位彙整。

| 暫停原因 | 數量 |
|----------|------|
| ⏸️ 規格書不足 | ... |
| ⏸️ 重試達上限 | ... |
| ⏸️ 原地打轉 | ... |
| ⏸️ 環境問題 | ... |
| ⏸️ 等待人工決策 | ... |

### 重試與原地打轉案例

> 自動掃描 `../report/*_分析報告.md`，彙整重試達上限或原地打轉的任務。

| 任務 ID | 任務名稱 | 失敗模式 | 重試次數 | 暫停原因 | 報告連結 |
|---------|---------|---------|---------|---------|---------|
| T-003 | CMS會員整合 | 編譯錯誤原地打轉 | 3/3 | 重試達上限 | [分析報告](../report/T-003_CMS會員整合_2026-06-03_1430_分析報告.md) |
| T-007 | 圖庫API | 環境依賴缺失 | 2/3 | 環境問題 | [分析報告](../report/T-007_圖庫API_2026-06-04_0915_分析報告.md) |

### 任務時間軸

> 保留 task-level 的時間精度，從各任務報告的 frontmatter `generated_at` 彙整。

```mermaid
gantt
    title 任務時間軸（YYYY-MM-DD）
    dateFormat YYYY-MM-DD
    section T-001 CMS會員整合
    執行        :a1, 2026-06-01, 1d
    section T-002 圖庫優化
    執行        :a2, 2026-06-02, 2d
    section T-003 會員整合（原地打轉）
    嘗試 1~3    :a3, 2026-06-03, 1d
```text
或表格形式：

| 任務 ID | 開始時間 | 結束時間 | 持續 | 最終狀態 |
|---------|---------|---------|------|---------|
| T-001 | 2026-06-01 09:00 | 2026-06-01 17:00 | 8h | ✅ 完成 |
| T-003 | 2026-06-03 14:00 | 2026-06-03 14:40 | 40m | ⏸️ 暫停（重試達上限） |

### 派工單狀態快照

> 引用 `todo/todo.md` 的最終狀態（含 ID、暫停原因欄位）。

```markdown
| ID | 狀態 | 需求 | 重試次數 | 暫停原因 |
|----|------|------|---------|---------|
| T-001 | ✅ 完成 | CMS會員整合 | - | - |
| T-003 | ⏸️ 暫停 | 會員整合 | 3 | 重試達上限 |
```text

### Cycle Time 分析（P2）

> **前提**：task-report 帶有 `started_at` 與 `completed_at`（見 [dispatch SKILL.md §Cycle Time 追蹤](../dispatch-task-execution/SKILL.md)）。

從各 task-report 的 `started_at` 與 `completed_at` 計算 cycle time，產出彙總表：

```markdown
| 指標 | 數值 | 說明 |
|------|------|------|
| 已完成任務 | N 個 | status 為 ✅ 完成 |
| 平均 cycle time | X.X 小時 | 全部完成的 (completed_at - started_at) 平均 |
| 中位數 (p50) | Y.Y 小時 | 排序後中位 |
| p95 | Z.Z 小時 | 第 95 百分位（排除極端值）|
| 最長 | W.W 小時 | 識別瓶頸任務 |
| 最短 | V.V 小時 | 識別最佳實踐 |
```

**個別任務 cycle time**（排序）：

```markdown
| 任務 ID | 名稱 | started_at | completed_at | cycle time |
|---------|------|------------|--------------|------------|
| T-001 | CMS會員整合 | 2026-06-03_0900 | 2026-06-03_1700 | 8h 0m |
| T-002 | 圖庫優化 | 2026-06-02_1400 | 2026-06-02_1800 | 4h 0m |
```

可用 [`scripts/cycle-time.py`](../scripts/cycle-time.py) 自動產生此表。

> 若無 `started_at` / `completed_at` 資料，本節標記為「無 cycle time 資料（task-report 為舊版格式）」。

### 視覺驗收分布（T-009 新增，2026-06-16）

> **適用情境**：本階段若有任務使用 `dispatch-task-execution` 步驟 8.5 視覺驗收（驗收方式 = `browser-use` 或 `manual`），自動彙整 `verify_status` 分布。

可用 [`scripts/verify-status-summary.py`](../scripts/verify-status-summary.py) 自動產生本節：

```bash
verify-status-summary.py --dir /path/to/project
# 預設輸出 markdown，直接嵌入 phase-report
```

**輸出範例**（T-009 MVP 階段實測，3 個 task-report 全部 `⏭️ 跳過`）：

````markdown
### 視覺驗收分布（T-009 新增，2026-06-16）

> 自動掃描 `../report/*.md` 的 task-report frontmatter，彙整 `verify_status` 分布。

#### 整體統計

| 指標 | 值 |
|------|---|
| 總任務數 | 3 |
| 視覺驗收啟用數 | 3 |
| ✅ 通過 | 0 (0/3%) |
| ❌ 失敗 | 0 (0/3%) |
| ⏳ 人工（待驗收）| 0 (0/3%) |
| ⏭️ 跳過（驗收方式=none）| 3 (3/3%) |

#### 分布圖

```mermaid
pie title 視覺驗收結果分布
    "⏭️ 跳過" : 3
```
````

**資料來源**：

| 來源 | 動作 |
|------|------|
| `./report/T-*_執行報告.md` | 讀 frontmatter 的 `verify_status`（4 種 enum）|
| `./report/T-*_分析報告.md` | 同上（標 ⏸️ 暫停的任務可能有 verify_status）|
| 沒有 `verify_status` 的報告 | 視為 `⏭️ 跳過`（驗收方式 = none 或舊版報告）|

**4 種 verify_status**（與 `task-report.schema.json` 一致，T-004 派工定義）：

| 值 | 觸發時機 |
|----|---------|
| `✅ 通過` | dispatch 步驟 8.5 退出碼 0 |
| `❌ 失敗` | dispatch 步驟 8.5 退出碼 1（斷言失敗）|
| `⏳ 人工` | 派工單驗收方式 = `manual` |
| `⏭️ 跳過` | 派工單驗收方式 = `none`，或 report 為舊版（無 verify_status 欄位）|

**降級行為**：無 `report/` 目錄或無 task-report → 標記為「無資料」，本節可省略。

---

## 六、TODOs（建議 {NextMonth} 月底前處理）

### 高優先級

- [ ] ...

### 中優先級

- [ ] ...

### 低優先級

- [ ] ...

---

## 七、相關文件

| 文件 | 說明 |
|------|------|
| ... | ... |

---

**報告生成時間**: {YYYY-MM-DD HH:MM}
**下次審視**: {NextWeekDate}

```text
---

## Step 4：產出確認

### 4-1 驗證報告已寫入

```bash
ls -la openspec/PROGRESS_REPORT_*.md 2>/dev/null || ls -la PROGRESS_REPORT_*.md 2>/dev/null
```text
### 4-2 告知 /compact 狀態

```text⚠️ /compact 命令說明：

Claude Code CLI 中不存在 /compact 命令，無法自動執行對話上下文壓縮。

如需保留核心摘要供下次使用，可採用以下替代方案：

1. 手動 MEMO：由我（Claude）直接整理一份 MEMORY.md 摘要
2. 剪貼複製：將本報告的「核心摘要」區塊复制到下次對話
3. 外部工具：使用 Claude Code 的 /expire-sessions 或手動管理對話歷史

是否需要我現在幫你建立 MEMORY.md？
```text
---

## Self Contract

> 本區段是 `skill-orchestration` 編排層（公開版未收錄，見 [skills/REFERENCE.md §9](../REFERENCE.md#9-skill-契約)）用來理解本 skill 的**正式契約**。
> 規範來源：[REFERENCE §9 Skill 契約](../REFERENCE.md#9-skill-契約)。
> 修改契約時請同步更新本區段與 REFERENCE.md。

### Input Contract

| 參數 | 型別 | 預設 | 必填 | 說明 |
|------|------|------|------|------|
| `covers_period` | string | `auto` | 否 | 涵蓋期間（`auto` = 自動從 git log 推算、`{start}~{end}` = 手動指定）|
| `output_dir` | path | `openspec/` | 否 | 報告輸出目錄（若不存在則放根目錄）|
| `handoff_from` | string | — | 否 | 上游 step id（從 `skill-orchestration` 編排時傳入）|
| `repo_path` | path | `.` | 否 | git repo 路徑（多 repo 場景）|
| `include_task_summary` | bool | `true` | 否 | 是否包含「五之二、任務執行彙總」|

### Output Contract

| 產出 | 類型 | 強制性 | 說明 |
|------|------|--------|------|
| `openspec/PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md` | `phase-report` | 必要 | 階段進度報告 |
| `PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md`（fallback）| `phase-report` | 條件 | `openspec/` 不存在時放根目錄 |

### State Mutation

| 檔案 | 動作 | 觸發時機 |
|------|------|---------|
| `openspec/PROGRESS_REPORT_*.md` | 建立（單檔） | 每次觸發 |
| 不修改任何既有檔案 | — | — |

### Execution Constraints

| 欄位 | 值 | 理由 |
|------|-----|------|
| `readonly` | `true` | 只讀 git log 與已修改檔案清單，不修改任何既有檔案，僅新增獨立報告檔 |
| `is_background` | `true` | 從既有 git 歷史彙整成報告，無需中途人工決策，可排程於階段結束時自動觸發 |
| `model` | `fast` | 多為格式化與摘要既有 task-report 內容，非深度判斷任務，可用較低階模型 |

### Handoff Status

| 值 | 觸發條件 | 後續處置 |
|----|---------|---------|
| `ok` | 報告成功寫入磁碟 | 進入下個 step / end |
| `failed` | 磁碟空間不足、權限錯誤 | 依 `on_failure` 處置（預設 `abort`）|

### Failure Modes

| 等級 | 情境 | 處置 |
|------|------|------|
| **F1 致命** | 當前目錄非 git repo 且 `repo_path` 仍讀取失敗 | 整個 skill 失敗 → `failed` |
| **F2 步驟失敗** | `openspec/` 建立失敗、磁碟寫入失敗 | 整個 skill 失敗 → `failed` |
| **F3 部分失敗** | 無法聯網取得 framework 最新版本 | 報告中標註「⚠️ 版本對標失敗」，但仍產出 → `ok` with warning |
| **F3 部分失敗** | `./report/` 不存在 | 「五之二、任務執行彙總」章節標註「無資料」 → `ok` with warning |

### Example Invocation

最小呼叫（由 `skill-orchestration` 產生）：

```yaml
請執行 `create-report` skill，傳入以下 inputs：
covers_period: auto
output_dir: openspec/
include_task_summary: true
```

完整 handoff 範例：

```json
{
  "step_id": "aggregate-report",
  "skill": "create-report",
  "status": "ok",
  "started_at": "2026-06-04_1700",
  "completed_at": "2026-06-04_1730",
  "artifacts": [
    {
      "path": "openspec/PROGRESS_REPORT_2026-06-04_1730.md",
      "type": "phase-report"
    }
  ],
  "exposes": {
    "report_path": "openspec/PROGRESS_REPORT_2026-06-04_1730.md",
    "tasks_covered": 5
  },
  "errors": [],
  "warnings": ["框架版本對標失敗，使用本地快取版本"]
}
```

---

## 產出檢查清單

- [ ] 確認 openspec 目錄位置與報告檔名
- [ ] git log 有無抓到歷史（並正確處理 non-git repo）
- [ ] 版本對照表包含所有使用中的 framework
- [ ] 安全性建議有標注等 level（🔴⚠️🟡）
- [ ] TODOs 有區分高/中/低優先級
- [ ] **本階段若有使用 dispatch-task-execution**：填寫「五之二、任務執行彙總」章節（含任務狀態統計、重試/原地打轉案例、派工單快照）
- [ ] 報告已成功寫入磁碟
- [ ] 已告知 /compact 無法執行並提供替代方案
