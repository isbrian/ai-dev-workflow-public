---
title: Skills 參考手冊（Single Source of Truth）
description: dispatch-task-execution 與 create-report 的共用規格集中地：狀態詞彙、命名規範、術語表、frontmatter 規範
type: reference
scope: ~/.claude/skills/
audience: 開發者、PM、Tech Lead、維護者
version: 1.0.0
last_reviewed: 2026-06-03
machine_parsable: true
sources:
  - dispatch-task-execution/SKILL.md
  - create-report/SKILL.md
supersedes: false
---

# Skills 參考手冊

> 本文件是 `dispatch-task-execution` 與 `create-report` 兩份 skill 的**單一真相來源**（Single Source of Truth）。所有共用規格（狀態詞彙、命名、術語、frontmatter、目錄約定）以本檔為準；其他 skill 檔僅保留執行邏輯與簡要引用。

---

## 1. 前言

### 1.1 目的與適用對象

| 角色 | 何時讀本檔 |
|------|----------|
| **新進開發者** | 第一次接觸 skill 生態時，先讀舊版 QUICKSTART.md 上手（該檔未遷入本 repo，見 §1.5），再回頭查本檔細節 |
| **skill 維護者** | 修改任何共用規格（狀態符號、檔名、frontmatter）前必讀本檔，確認不破壞 DRY |
| **Tech Lead** | 審視 PR 是否遵循單一真相來源原則時，依本檔為基準 |
| **機器/工具** | 解析報告 frontmatter、派工單狀態、檔名規則時，以本檔為 schema 來源 |

### 1.2 如何閱讀本文件

- **目錄式閱讀**：每章獨立，可跳讀
- **錨點引用**：所有跨檔引用使用 `#章節編號` 錨點，例如 `REFERENCE.md#3-共用狀態詞彙表`
- **機器解析**：每個枚舉表都有穩定錨點（如 `#status-vocabulary`），可被 `grep` / 腳本讀取

### 1.3 與其他文件的關係

```mermaid
flowchart LR
    REF[REFERENCE.md<br/>單一真相來源] -->|引用| DISP[dispatch-task-execution/SKILL.md]
    REF -->|引用| CREP[create-report/SKILL.md]
    DISP -.->|簡要引用| REF
    CREP -.->|簡要引用| REF
    
    style REF fill:#ffe1e1
    style DISP fill:#e1e8f5
    style CREP fill:#e1e8f5
```text
**實線**：本檔定義 → 其他檔引用；**虛線**：其他檔 → 本檔簡要引用。

> 舊版 skill 套件另有 `QUICKSTART.md`（入門）與 `CHANGELOG.md`（整個 skill 生態的變更歷史），
> 兩者**未遷入本 repo**（維護者 2026-09-02 決議，見 [docs/migration.md](../docs/migration.md) 全面斷鏈掃描）。
> 因此本檔不再以連結指向它們，改以文字說明；各 skill 自己的變更歷史放在該 skill 目錄下
> （例如 [dispatch-task-execution/CHANGELOG.md](dispatch-task-execution/CHANGELOG.md)）。

### 1.4 維護原則（Single Source of Truth）

| 原則 | 落地做法 |
|------|---------|
| **Pull, not Push** | 各 skill 檔只放「本 skill 執行邏輯」，把共用規格以反向錨點連結引用本檔 |
| **不重複定義** | 同一份完整表格（如 8 列狀態詞彙表）只能出現在本檔一次；其他檔只能放簡要版本或完全引用 |
| **錨點穩定** | 標題命名遵守 `## X.Y 標題` 模式，便於深連結 |
| **衝突解決** | 當 skill 與本檔不一致，以本檔為準；skill 應在下次重構時對齊 |
| **變更留痕** | 修改本檔任何章節，須在對應 skill 的 `CHANGELOG.md` 留一筆（本 repo 的 skill 各自維護自己的 changelog；舊版共用頂層 CHANGELOG.md 未遷入，見 §1.5）|
| **30 天過渡** | 移除條目前須先在該 skill 的 changelog 標 `Deprecated`，30 天後才可移除 |

### 1.5 變更歷史

> 本檔的完整變更歷史位於**各 skill 自己的 changelog**（例如
> [dispatch-task-execution/CHANGELOG.md](dispatch-task-execution/CHANGELOG.md)）。
> 舊版 skill 套件根目錄的共用 `CHANGELOG.md`（涵蓋整個 skill 生態）**未遷入本 repo**
> （維護者 2026-09-02 決議），因此本檔不指向該檔。

---

## 2. 術語表（Glossary）

### 2.1 角色與文件類型

| 術語 | 英文 | 定義 | 範例 |
|------|------|------|------|
| **派工單** | Dispatch File | 唯一索引所有待執行任務的 Markdown 檔 | 各專案的 `todo/todo.md` |
| **Task ID** | Task Identifier | 任務的唯一識別碼，跨派工單、報告、彙總表全程引用 | `T-001` |
| **規格書** | Spec | 描述單一需求的實作內容，與派工單分離 | `todo/spec/CMS會員整合.md` |
| **排查模板** | Triage Template | 規格書不存在時自動產生的暫用模板，狀態預設為「暫停」 | 見 [dispatch-task-execution/SKILL.md §規格書格式](dispatch-task-execution/SKILL.md) |
| **任務報告** | Task Report | 單一任務的執行結果，含兩種類型 | 見下 |
| **執行報告** | Execution Report | 任務**完成**時產出的報告 | `./report/T-001_*.md` |
| **分析報告** | Analysis Report | 任務**暫停**或**重試達上限**時產出的報告 | `./report/T-003_*.md` |
| **階段進度報告** | Phase Report | 整個開發階段結束後的彙整報告 | `openspec/PROGRESS_REPORT_*.md` |
| **派工** | Dispatch | 讀取派工單並依序執行任務的過程 | Ralph Loop / 對話觸發 |
| **原地打轉** | Stuck in Loop | 任務重試時錯誤訊息 80%+ 相似、無實質進展 | 詳見 §4 |

### 2.2 技能角色

| Skill | 角色 | 產出 |
|-------|------|------|
| [dispatch-task-execution](dispatch-task-execution/SKILL.md) | **Task-level** 派工執行 | 單任務報告（執行/分析） |
| [create-report](create-report/SKILL.md) | **Phase-level** 階段彙整 | 階段進度報告 |
| [experience-report](experience-report/SKILL.md) | **主題級** 過程知識沉澱 | 經驗報告（md + 零外連 html） |
| ralph-loop（外部 plugin skill，非本 repo 目錄）| 自動迭代執行（dispatch 的可選觸發器） | （無獨立產出） |

### 2.3 核心概念

| 概念 | 說明 |
|------|------|
| **重試（Retry）** | 同一任務失敗後的自動重新嘗試，預設上限 3 次 |
| **階段（Phase）** | 一段完整的開發週期（例如「6 月迭代」），由 `create-report` 彙整 |
| **派工單狀態快照** | 階段結束時從 `todo/todo.md` 截取的狀態表，引用於 phase-report |
| **frontmatter** | Markdown 檔首的 YAML 區塊，用於機器解析 metadata |

### 2.4 詞彙對照表（中／英／縮寫）

| 中文 | 英文 | 縮寫 | 出現位置 |
|------|------|------|---------|
| 派工單 | Dispatch File | — | 舊版 QUICKSTART §Phase 1（未遷入本 repo）|
| 任務 | Task | T- | Task ID、報告 |
| 階段 | Phase | — | phase-report |
| 規格書 | Spec | — | todo/spec/ |
| 執行報告 | Execution Report | ER | ./report/ |
| 分析報告 | Analysis Report | AR | ./report/ |
| 階段進度報告 | Phase Progress Report | PPR | openspec/ |
| 原地打轉 | Stuck in Loop | SIL | 識別信號 |
| 重試達上限 | Retry Limit Reached | RLR | 暫停子狀態 |

---

<a id="status-vocabulary"></a>

## 3. 共用狀態詞彙表（Status Vocabulary）

### 3.1 狀態符號定義表

> **本表為 `dispatch-task-execution` 與 `create-report` 共用**，所有報告、派工單、彙總表都應使用統一符號，避免跨報告閱讀斷裂。

| 符號 | 狀態 | 語意 | 使用情境 |
|------|------|------|----------|
| `✅` | 完成 | 已完成且通過驗收 | task 完成、phase 目標達成 |
| `🔄` | 重試中 (n/3) | 實作失敗，正在重試 | 派工單狀態欄 |
| `⏸️` | 暫停 | 任務暫停，需人工介入 | 派工單狀態欄、分析報告標題 |
| `⚠️` | 等待 | 待處理但不阻塞 | 等待 commit、待審視 |
| `❌` | 失敗 | 最終失敗，無法繼續 | phase 報告中標註終態失敗 |
| `🔴` | 高風險 | 需立即處理 | 架構風險、安全漏洞 |
| `⚠️` | 中風險 | 應於下個 sprint 處理 | 技術債 |
| `🟡` | 低風險 | 可延後處理 | 優化建議 |

> ⚠️ **`⚠️` 同時用於「等待」與「中風險」**：靠上下文區分（出現在狀態欄為「等待」，出現在風險表為「中風險」）。

### 3.2 狀態轉換圖

```mermaid
stateDiagram-v2
    [*] --> 待執行
    待執行 --> 排查中: 規格書不存在
    待執行 --> 重試中: 實作失敗
    排查中 --> 暫停: 規格書不足
    重試中 --> 重試中: 重試 < 3 次
    重試中 --> 暫停: 重試 = 3 次 或 原地打轉
    重試中 --> 完成: 實作成功
    排查中 --> 完成: 規格書補齊
    暫停 --> 重試中: 人工解除暫停
    完成 --> [*]
```text
### 3.3 風險等級詞彙

| 符號 | 風險等級 | 處理時間 |
|------|---------|---------|
| `🔴` | 高風險 | 24 小時內 |
| `⚠️` | 中風險 | 下個 sprint |
| `🟡` | 低風險 | 季度檢視 |

### 3.4 各 skill 的引用約定

- [dispatch-task-execution](dispatch-task-execution/SKILL.md)：派工單狀態欄、報告標題使用本表
- [create-report](create-report/SKILL.md)：「五之二、任務執行彙總」與「五、效能/風險評估」章節使用本表
- 舊版 QUICKSTART.md（未遷入本 repo）：情境說明、決策樹節點使用本表

---

<a id="pause-substates"></a>

## 4. 暫停原因子狀態表（Pause Reason Sub-states）

### 4.1 子狀態定義表

當派工單狀態為 `⏸️ 暫停` 時，**必須**於「暫停原因」欄填入以下子狀態之一：

| 子狀態 | 說明 | 處置建議 |
|--------|------|---------|
| `⏸️ 規格書不足` | 規格書內容不足以實作 | 補規格書後改回 `待執行` |
| `⏸️ 重試達上限` | 連續 3 次重試仍失敗 | 人工檢查後改回 `待執行` |
| `⏸️ 原地打轉` | 符合原地打轉識別信號 | 見下方判斷流程 |
| `⏸️ 環境問題` | 編譯/部署環境異常 | 修復環境後重試 |
| `⏸️ 等待人工決策` | 需 PM/Leader 決策才能繼續 | 決策後改回 `待執行` |

### 4.2 子狀態判斷流程

```mermaid
flowchart TD
    A[任務失敗] --> B{重試次數 < 3?}
    B -->|是| C{原地打轉信號?}
    B -->|否| D[⏸️ 重試達上限]
    C -->|符合任一| E[⏸️ 原地打轉]
    C -->|皆否| F[繼續重試]
    A --> G{環境錯誤?}
    G -->|是| H[⏸️ 環境問題]
    A --> I{規格書不足?}
    I -->|是| J[⏸️ 規格書不足]
    A --> K{需 PM 決策?}
    K -->|是| L[⏸️ 等待人工決策]
```text
### 4.3 派工單欄位填寫規則

| 派工單狀態 | 暫停原因欄填法 | 範例 |
|----------|--------------|------|
| `✅ 完成` | `-` | `-` |
| `🔄 重試中 (n/3)` | `-` | `-` |
| `⏸️ 暫停` | **必填**子狀態 | `重試達上限` |
| `⚠️ 等待git commit` | `-` | `-` |
| 待執行 | `-` | `-` |

### 4.4 各 skill 的引用約定

- [dispatch-task-execution](dispatch-task-execution/SKILL.md)：派工單表格的「暫停原因」欄使用本表
- [create-report](create-report/SKILL.md)：「五之二、暫停原因分布」表格使用本表

---

<a id="naming-conventions"></a>

## 5. 報告檔名命名規範（Naming Conventions）

### 5.1 命名元素定義

#### 5.1.1 Task ID 格式

```textT-{三位數序號}
```text
- 範例：`T-001`、`T-002`、`T-123`
- **三位數固定**（不夠用補零），便於排序
- 遞增規則：依派工單新增順序，不重複使用
- 跨派工單、報告、彙總表全程引用

#### 5.1.2 需求名稱規則

- 允許中文、`-`、英數字
- **不**允許：`/`、`\`、`:`、`*`、`?`、`"`、`<`、`>`、`|`、空白
- 與派工單「需求」欄完全一致
- 範例：`CMS會員整合`、`圖庫API重構`

#### 5.1.3 時間戳記格式

```textYYYY-MM-DD_HHmm
```text
- **範例**：`2026-06-03_1430`
- **為何不用 `:`**：`:` 在 shell 中需 escape（Windows、zsh 行為不一致）
- **為何不用 `-` 分隔日期與時間**：避免與日期內 `-` 混淆
- 採 ISO 8601 風格，跨時區一致

#### 5.1.4 報告類型枚舉

| 類型 | 何時使用 | 對應 frontmatter |
|------|---------|-----------------|
| `執行報告` | 任務完成時 | `type: task-report` + `status: ✅ 完成` |
| `分析報告` | 任務暫停/原地打轉時 | `type: task-report` + `status: ⏸️ 暫停` |

### 5.2 各類檔案命名格式

| 類型 | 格式 | 範例 |
|------|------|------|
| 派工單 | `todo/todo.md` | `todo/todo.md` |
| 規格書 | `todo/spec/{需求名稱}.md` | `todo/spec/CMS會員整合.md` |
| 任務執行報告 | `./report/{T-XXX}_{需求名稱}_{YYYY-MM-DD_HHmm}_執行報告.md` | `./report/T-001_CMS會員整合_2026-06-03_1400_執行報告.md` |
| 任務分析報告 | `./report/{T-XXX}_{需求名稱}_{YYYY-MM-DD_HHmm}_分析報告.md` | `./report/T-003_會員整合_2026-06-03_1430_分析報告.md` |
| 階段進度報告 | `openspec/PROGRESS_REPORT_{YYYY-MM-DD_HHmm}.md` | `openspec/PROGRESS_REPORT_2026-06-03_1430.md` |
| 經驗報告 | `./report/EXPERIENCE_REPORT_{YYYY-MM-DD_HHmm}.md`（+ 同名 `.html`） | `./report/EXPERIENCE_REPORT_2026-09-23_2245.md` |

### 5.3 範例對照表

| 元素 | 派工單 | 規格書 | 任務報告 | 階段報告 |
|------|--------|--------|----------|----------|
| Task ID | ✅ | ❌ | ✅ | ❌ |
| 需求名稱 | ✅ | ✅ | ✅ | ❌ |
| 時間戳記 | 更新時間 | 更新時間 | 完成時間 | 報告時間 |
| 報告類型 | ❌ | ❌ | ✅ | ✅ |

### 5.4 命名規則示意圖

```mermaid
flowchart LR
    A[T-XXX] -->|+ 底線| B[T-XXX_需求名稱]
    B -->|+ 底線 + 時間| C[T-XXX_需求名稱_YYYY-MM-DD_HHmm]
    C -->|+ 底線 + 類型| D[T-XXX_需求名稱_YYYY-MM-DD_HHmm_類型.md]
    
    style A fill:#e1f5e1
    style B fill:#e1f5e1
    style C fill:#e1f5e1
    style D fill:#ffe1e1
```text
### 5.5 各 skill 的引用約定

- [dispatch-task-execution](dispatch-task-execution/SKILL.md)：「報告檔名規範」段落引用本檔
- [create-report](create-report/SKILL.md)：「報告檔名規範」段落引用本檔
- 舊版 QUICKSTART.md（未遷入本 repo）：「檔案命名規則速查」表格引用本檔

---

<a id="frontmatter-spec"></a>

## 6. frontmatter 規範

### 6.1 通用欄位

| 欄位 | 必填 | 說明 |
|------|------|------|
| `type` | ✅ | 受 frontmatter 契約涵蓋者：`task-report` / `phase-report` / `review`（報告家族）＋ `reference` / `guide` / `meta`（文件家族）。**未納入契約的 type** 見 §6.5.1 |
| `generated_at` | 任務報告/階段報告 | `YYYY-MM-DD_HHmm` 格式 |
| `last_reviewed` | 文件類（非報告） | `YYYY-MM-DD` 格式 |
| `task_id` | 任務報告 | `T-XXX`（現行慣例） |
| `id` | 任務報告（相容別名） | `T-XXX`，與 `task_id` 同義，schema 兩者皆接受 |
| `version` | 文件類（非報告） | `MAJOR.MINOR.PATCH` 語意版本 |

### 6.2 task-report frontmatter

```yaml
---
type: task-report
task_id: T-003
name: CMS會員整合
status: ⏸️ 暫停
retry_count: 3
pause_reason: 重試達上限
generated_at: 2026-06-03_1430
---
```text
`type: task-report` 用於與 `create-report` 產出的 `phase-report` 區分。

| 欄位 | 必填 | 說明 |
|------|------|------|
| `type` | ✅ | 固定 `task-report` |
| `task_id` | ✅（或 `id`） | `T-XXX`，與檔名前綴一致 |
| `name` | 建議 | 需求名稱，與派工單需求欄一致（T-016～T-018 歷史報告未填，schema 相容保留） |
| `status` | 建議 | REFERENCE §3 詞彙表；`⚠️ 等待`＝部分完成、後續子項待續 |
| `generated_at` | ✅ | `YYYY-MM-DD_HHmm` |
| `started_at` / `completed_at` | 建議 | cycle time 起點／終點（早期 T-001～T-014 未填，schema 相容保留） |
| `retry_count` | — | 0～3 |
| `pause_reason` | `⏸️ 暫停` 時必填 | REFERENCE §4 子狀態表 |
| `scope` / `branch` / `spec` / `umbrella` / `progress` | — | 選填：範圍描述／實作分支／規格書路徑／總綱路徑／部分完成的進度說明 |

### 6.3 phase-report frontmatter

```yaml
---
type: phase-report
generated_at: 2026-06-03_1430
covers_period: 2026-05-01 ~ 2026-06-03
dispatch_used: true
task_report_count: 8
---
```text
`type: phase-report` 標記本檔為階段彙整。

### 6.4 review-report frontmatter

```yaml
---
type: review
target_sha: abc1234
base_sha: def5678
verdict: pass
reviewed_at: 2026-06-04_1430
files_changed: 5
---
```text
`type: review` 由 [code-review skill](code-review/SKILL.md) 產出，`verdict` 取值 `pass` / `warn` / `fail`。

### 6.5 驗證工具的 schema 路由規則

`skills/scripts/validate-frontmatter.py` 依**文件自己宣告的 `type`** 選擇 schema，
而不是依所在目錄——`report/` 底下同時有 task-report 與 review 兩種文件，
用目錄當路由會讓非任務報告被套上 task-report schema 而產生假錯誤。

| 判定順序 | 條件 | schema |
|---------|------|--------|
| 1 | 檔名 `SKILL.md` | `skill` |
| 2 | frontmatter `type` ∈ {`task-report`, `phase-report`, `review`} | 對應 schema |
| 3 | 檔名 ∈ {`REFERENCE.md`, `QUICKSTART.md`, `CHANGELOG.md`} | `reference-doc` |
| 4 | 檔名 `PROGRESS_REPORT_*` | `phase-report` |
| 5 | `report/` 底下的 `T-*` 檔案 | `task-report`（type 寫錯時仍要驗得到） |
| 6 | 已知但**未納入契約**的 type（見 §6.5.1） | 跳過，**並在摘要明確列出**（type、份數、原因），不算錯誤 |
| 7 | 其他 | 跳過（不視為錯誤） |

schema 檔：`skills/schemas/{task-report,phase-report,review-report,skill-frontmatter,reference-doc}.schema.json`

### 6.5.1 未納入契約的 type（明列，不靜默）

有些文件宣告的 `type` 不對應任何 schema。它們**不是被遺漏**，而是被**明確宣告為不在契約範圍內**。
目前唯一一項：

| type | 現況 | 為什麼不立契約 | 何時該改 |
|------|------|--------------|---------|
| `analysis-report` | 非 skill 產出的唯讀分析工作產物（如專案深度分析、缺口掃描、交叉審查等分析報告，份數不固定、由驗證器動態統計） | **沒有產出者**——沒有任何 skill 宣告這種報告，validator 也不會產生它。為沒有 owner 的文件立 schema，等於立一個沒人維護、會慢慢腐化的契約，與本 repo 要消滅的漂移是同一類問題 | 當「深度分析」被做成一支 skill（或出現其他有產出者的流程）時，再建立 `analysis-report.schema.json`，並把該 type 加進 validator 的 `SCHEMA_BY_TYPE` 與本節表格 |

`validate-frontmatter.py` 遇到這些 type 會跳過（**不算錯誤**，exit code 不受影響），
但會在摘要列出「哪個 type、幾份、為什麼不驗」——避免「不知道有這回事」的靜默狀態。
行為測試見 `tests/frontmatter-validator-test.sh`（12 個斷言：跳過不算錯誤、明列輸出、
契約內缺欄位仍報錯、無 type 的文件維持原行為、`--quiet` 仍列摘要、repo 現況 26/0）。

### 6.6 機器解析範例

```bash
# 列出所有 task-report
grep -l "^type: task-report" ./report/*.md

# 統計暫停任務
grep "^status: ⏸️" ./report/*.md | wc -l

# 找出所有 phase-report
find openspec/ -name "PROGRESS_REPORT_*.md"
```text
---

<a id="directory-structure"></a>

## 7. 目錄與路徑約定

### 7.1 標準目錄結構

```mermaid
flowchart TD
    ROOT[專案根目錄] --> TODO[todo/]
    ROOT --> REPORT[report/]
    ROOT --> OPENSPEC[openspec/]
    ROOT --> SPEC[todo/spec/]
    
    TODO --> TODOMD[todo.md<br/>派工單]
    SPEC --> SP1[CMS會員整合.md]
    SPEC --> SP2[圖庫API.md]
    REPORT --> R1[T-001_CMS_*.md]
    REPORT --> R2[T-003_會員_*.md]
    OPENSPEC --> P1[PROGRESS_REPORT_*.md]
    
    style TODOMD fill:#e1f5e1
    style R1 fill:#e1e8f5
    style R2 fill:#e1e8f5
    style P1 fill:#ffe1e1
```text
### 7.2 報告路徑相對解析規則

| 報告類型 | 引用其他報告的相對路徑 |
|---------|---------------------|
| phase-report（在 `openspec/`） | `../report/{T-XXX}_{需求名稱}_{YYYY-MM-DD_HHmm}_{類型}.md` |
| task-report（在 `report/`） | 不引用其他 task-report |
| 派工單（在 `todo/`） | 不引用報告 |

### 7.3 openspec/ 與 report/ 的責任分工

| 目錄 | 責任 | 寫入者 |
|------|------|--------|
| `todo/` | 派工單、規格書 | 人工 + `dispatch` |
| `report/` | 單任務報告（task-level） | `dispatch-task-execution` |
| `openspec/` | 階段進度報告（phase-level） | `create-report` |

---

## 8. 變更管理

### 8.1 變更類型圖例

| 標記 | 意義 | 範例 |
|------|------|------|
| **Added** | 新增功能、章節、欄位 | 新增「五之二」章節 |
| **Changed** | 修改既有功能、命名 | 派工單單一檔案化 |
| **Deprecated** | 標示即將移除 | 多派工單架構 |
| **Removed** | 已移除 | （暫無） |
| **Fixed** | 修正錯誤 | （暫無） |
| **Security** | 安全性修正 | （暫無） |

### 8.2 變更歷史不重複記錄

本檔不重複記錄變更歷史。修改內容後，於**對應 skill 自己的 changelog** 留一筆
（例如 [dispatch-task-execution/CHANGELOG.md](dispatch-task-execution/CHANGELOG.md)）。
舊版 skill 套件根目錄的共用 `CHANGELOG.md` 未遷入本 repo（維護者 2026-09-02 決議），本檔不指向它。

---

## 9. Skill 契約

> **公開版說明**：公開版未收錄 `skill-orchestration` 編排層本體；本節契約格式保留，供自行實作編排層時對照；各 skill 不依賴編排層即可運作。
>
> 本章節是 `skill-orchestration` 編排層**唯一**的 SSoT（Single Source of Truth）。
> 每份 skill 的 `## Self Contract` 區段都應引用本規範，**不重複定義**。

### 9.1 為何需要契約

讓 `skill-orchestration` 能在**不侵入 skill 內部**的情況下：

- 知道如何呼叫 skill（Input Contract）
- 預期產出什麼（Output Contract）
- 處理失敗（Failure Modes）
- 接收 handoff（Handoff Status）

### 9.2 Self Contract 區段標準格式

每份 skill 的 `SKILL.md` 結尾應有 `## Self Contract` 區段，包含以下 6 個子區段：

| 子區段 | 必填 | 說明 |
|--------|------|------|
| **Input Contract** | 必要 | skill 接受的 inputs（名稱、型別、預設值、必填性）|
| **Output Contract** | 必要 | skill 產出檔案的 glob pattern + 類型 |
| **State Mutation** | 必要 | 對既有檔案的修改動作與觸發時機 |
| **Handoff Status** | 必要 | 回傳值（`ok` / `partial` / `failed`）|
| **Failure Modes** | 建議 | skill 內部可能失敗的情境與處置 |
| **Example Invocation** | 建議 | 最小呼叫範例 + 完整 handoff JSON 範例 |

### 9.3 Input Contract 規範

| 欄位 | 規範 |
|------|------|
| 參數名 | kebab-case（如 `dispatch_file`、`retry_limit`）|
| 型別 | `path` / `string` / `int` / `bool` / `list` |
| 預設值 | 明確標出（即使是空字串）|
| 必填性 | 標 `必填: 是` / `必填: 否` |

### 9.4 Output Contract 規範

| 欄位 | 規範 |
|------|------|
| 產出路徑 | 必須是相對於專案根目錄的路徑（不是絕對路徑）|
| Glob pattern | 使用 `*` / `**` 等標準 glob 語法 |
| 類型 | 對應已存在的 schema（`task-report` / `phase-report` / `workflow-run` / `mixed`）|
| 強制性 | `必要` / `條件`（說明觸發條件）|

### 9.5 Handoff Status 規範

| 值 | 意義 | 後續處置 |
|----|------|---------|
| `ok` | 全部成功 | 進入下個 step |
| `partial` | 部分成功 | 進入下個 step（記 warning）|
| `failed` | 全部失敗或致命錯誤 | 依 `on_failure` 處置 |

### 9.6 既有 Skill 的 Self Contract 索引

> 索引依 `skills/*/SKILL.md` 實際含 `## Self Contract` 章節者列出（2026-11-26 實測 8 支）。

| Skill | 位置 | 狀態 |
|-------|------|------|
| `dispatch-task-execution` | [dispatch-task-execution/SKILL.md §Self Contract](dispatch-task-execution/SKILL.md#self-contract) | ✓ 已建立 |
| `create-report` | [create-report/SKILL.md §Self Contract](create-report/SKILL.md#self-contract) | ✓ 已建立 |
| `code-review` | [code-review/SKILL.md §Self Contract](code-review/SKILL.md#self-contract) | ✓ 已建立 |
| `pr-merge` | [pr-merge/SKILL.md §Self Contract](pr-merge/SKILL.md#self-contract) | ✓ 已建立 |
| `research-evidence-review` | [research-evidence-review/SKILL.md §Self Contract](research-evidence-review/SKILL.md#self-contract) | ✓ 已建立 |
| `analysis-validation` | [analysis-validation/SKILL.md §Self Contract](analysis-validation/SKILL.md#self-contract) | ✓ 已建立 |
| `counter-thesis-review` | [counter-thesis-review/SKILL.md §Self Contract](counter-thesis-review/SKILL.md#self-contract) | ✓ 已建立 |
| `experience-report` | [experience-report/SKILL.md §Self Contract](experience-report/SKILL.md#self-contract) | ✓ 已建立 |

---

## 附錄 A：跨文件連結索引

| 引用源 | 目標章節 |
|--------|---------|
| [dispatch-task-execution §共用狀態詞彙表](dispatch-task-execution/SKILL.md) | [§3](REFERENCE.md#3-共用狀態詞彙表status-vocabulary) |
| [dispatch-task-execution §報告檔名規範](dispatch-task-execution/SKILL.md) | [§5](REFERENCE.md#5-報告檔名命名規範naming-conventions) |
| [dispatch-task-execution §報告 frontmatter](dispatch-task-execution/SKILL.md) | [§6](REFERENCE.md#6-frontmatter-規範) |
| [create-report §共用狀態詞彙表](create-report/SKILL.md) | [§3](REFERENCE.md#3-共用狀態詞彙表status-vocabulary) |
| [create-report §報告檔名規範](create-report/SKILL.md) | [§5](REFERENCE.md#5-報告檔名命名規範naming-conventions) |
| [create-report §phase-report frontmatter](create-report/SKILL.md) | [§6.3](REFERENCE.md#63-phase-report-frontmatter) |
| 舊版 QUICKSTART §狀態詞彙速查（未遷入本 repo）| [§3](REFERENCE.md#3-共用狀態詞彙表status-vocabulary) |
| 舊版 QUICKSTART §檔名規則速查（未遷入本 repo）| [§5](REFERENCE.md#5-報告檔名命名規範naming-conventions) |

## 附錄 B：機器解析範例

```bash
# 驗證 frontmatter 結構
yq -e '.type' report/T-001_*.md  # 應輸出 task-report

# 統計本週完成任務
grep -l "^status: ✅" report/*.md | wc -l

# 找出所有原地打轉任務
grep -l "原地打轉" report/*_分析報告.md

# 統計重試次數分布
yq -r '.retry_count' report/*.md | sort | uniq -c
```text
## 附錄 C：詞彙索引（依字母／筆畫）

| 詞彙 | 章節 |
|------|------|
| Analysis Report | [§2.1](REFERENCE.md#21-角色與文件類型) |
| Dispatch File | [§2.1](REFERENCE.md#21-角色與文件類型) |
| Execution Report | [§2.1](REFERENCE.md#21-角色與文件類型) |
| Pause Reason | [§4](REFERENCE.md#4-暫停原因子狀態表pause-reason-sub-states) |
| Phase Report | [§2.1](REFERENCE.md#21-角色與文件類型) |
| Retry | [§2.3](REFERENCE.md#23-核心概念) |
| Spec | [§2.1](REFERENCE.md#21-角色與文件類型) |
| Status Vocabulary | [§3](REFERENCE.md#3-共用狀態詞彙表status-vocabulary) |
| Stuck in Loop | [§2.3](REFERENCE.md#23-核心概念) |
| Task ID | [§5.1.1](REFERENCE.md#511-task-id-格式) |
| Triage Template | [§2.1](REFERENCE.md#21-角色與文件類型) |
| 分析報告 | [§2.1](REFERENCE.md#21-角色與文件類型) |
| 派工 | [§2.3](REFERENCE.md#23-核心概念) |
| 派工單 | [§2.1](REFERENCE.md#21-角色與文件類型) |
| 執行報告 | [§2.1](REFERENCE.md#21-角色與文件類型) |
| 排查模板 | [§2.1](REFERENCE.md#21-角色與文件類型) |
| 階段進度報告 | [§2.1](REFERENCE.md#21-角色與文件類型) |
| 規格書 | [§2.1](REFERENCE.md#21-角色與文件類型) |
| 原地打轉 | [§2.3](REFERENCE.md#23-核心概念) |
| 重試 | [§2.3](REFERENCE.md#23-核心概念) |

---

**文件結束**（非標題，僅作視覺分隔）

- 最後檢視：2026-06-03
- 下次檢視：建議每季（2026-09-03）
- 維護者：依各 skill 自己的 changelog 追蹤變更歷史
