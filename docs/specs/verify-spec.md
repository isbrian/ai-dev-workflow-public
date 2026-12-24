---
type: spec
task_id: T-068
generated_at: 2026-08-23_0410
title: 任務驗收機制規格（方案 B：工具輔助）
version: 1.1.0
---

# 任務驗收機制規格（方案 B）

> 來源：T-064 brainstorm 對話結論（`reports/tasks/T-064_brainstorm手動驗證_2026-08-23_0405_執行報告.md`，僅存於私有 repo）
> 適用範圍：原始私有 repo 所有**新增**工單
> 既有工單（63 張）：**不追溯**

---

## 一、派工單新增欄位

在 todo.md 的派工單表格新增 2 欄：

### verify_method（驗收方式）

| 值 | 意義 | 何時用 |
|----|------|--------|
| `none` | 不需驗收 | 純文件 / 文件合併 / 標記型工單 |
| `manual` | 人工驗收 | 視覺檢查 / 對話驗證 / 需人為判斷 |
| `automated` | 自動驗收 | 跑 shell script / 跑測試 / 機制檢查 |
| `browser-use` | 瀏覽器驗收 | 需開瀏覽器截圖或互動（**目前未啟用**，留欄位） |

### verify_status（驗收狀態）

| 值 | 意義 |
|----|------|
| `pending` | 尚未驗收（預設） |
| `passed` | 驗收通過 |
| `failed` | 驗收失敗 |
| `skipped` | 明確跳過（附理由）|

---

## 二、報告固定驗收段格式

每份 `report/T-XXX_*.md` 結尾必含「## 驗收」段，4 欄：

```markdown
## 驗收

| 欄位 | 值 |
|------|---|
| **方式** | manual / automated / none |
| **結果** | passed / failed / skipped |
| **證據** | 截圖路徑 / 指令輸出 / 對話記錄 |
| **簽署** | 簽署者（使用者或 AI）+ 日期 |
```

### 範例

```markdown
## 驗收

| 欄位 | 值 |
|------|---|
| **方式** | manual |
| **結果** | passed |
| **證據** | 4 維度 16 項全數滿意（見報告三、四節）|
| **簽署** | claude + 使用者，2026-08-23 |
```

---

## 三、PostToolUse hook（警告不擋）

`hooks/verify-check-hook.sh` 掛載於 `PostToolUse[Bash]`，hook 規格：

| 項目 | 值 |
|------|---|
| 觸發 | `PostToolUse[Bash]`，偵測到 `git commit` 完成後 |
| 動作 | 呼叫 `verify-check.sh`／`verify-check.py` 掃描 `todo/todo.md` 驗收欄位、結案衛生與 `report/` 報告未來時間 |
| 強度 | **警告不擋**——輸出乾淨（無 `❌`／`⚠️` 且 checker exit 0）時靜默 `exit 0`；checker exit 非 0 或輸出含 `❌`／`⚠️` 標記時，將檢查結果寫至 stderr 並 **`exit 2`** |
| 訊息格式 | `⚠️  驗收或結案衛生提醒（commit 已完成，不阻擋）` + 檢查報告明細 |

### 為何使用 PostToolUse + exit 2

- **讓 Claude 收到警告**：Claude Code 的 PostToolUse hook 在 `exit 0` 時寫到 stderr 的訊息不會傳回給 Claude；改以 `exit 2` 回傳才能確保警告送達 Claude。
- **不會阻擋 commit**：PostToolUse 在 `git commit` 執行完成後才觸發，因此 `exit 2` 只負責回報警告，不會擋下 commit。
- **給使用者與 AI 修正機會**：commit 完成後立即呈現缺漏、結案衛生與未來時間警告，可即時補齊而不干擾提交流程。

---

## 四、既有工單處理

| 工單 | 處理 |
|------|------|
| T-001 ~ T-067 | **不補欄位**（保持現狀） |
| T-068 起 | 必填 verify_method + verify_status |

---

## 五、升級路徑

| 階段 | 動作 |
|------|------|
| v1.0（現在）| 欄位 + 規格 + 工具 + hook |
| v1.1 | hook 升級為擋 commit（維護者確認誤判率低）|
| v2.0 | 整合 browser-use、T-009 視覺驗收、Cycle Time 自動彙整 |

---

## 六、相關工單

| ID | 範圍 | 狀態 |
|----|------|------|
| T-068 | 派工單欄位 + 報告驗收段格式（本文件）| 進行中 |
| T-069 | verify-check.sh 工具 | 待執行 |
| T-070 | PreToolUse hook + 整合驗證 | 待執行 |

---

## 七、與 qa_status 的分工

> T-122（`~/.claude/plans/session-handoff-2026-08-27_1711.md` 缺口 3）新增：`todo.md` 還有第 10 欄 `qa_status`（見 `qa-verification-spec.md`，原始私有 repo 專屬，僅存於私有 repo），跟本文件的 `verify_method`/`verify_status` 並存，容易誤讀成同一件事。這裡把分工寫清楚。

| 欄位 | 本質 | 誰填 | 何時填 |
|------|------|------|--------|
| `verify_method`/`verify_status` | **AI 自我聲明**——「我完成任務當下自己有沒有測過」 | AI 自填 | 任務完成當下 |
| `qa_status` | **第三方實測**——`qa-runner.py` checker + AI 需求符合度判斷，事後獨立跑一次 | `qa-verification` skill 實跑 | 任務完成後（T-121 起自動觸發，見 `qa-verification/SKILL.md`，原始私有 repo 專屬，僅存於私有 repo）|

**判讀原則**：`qa_status` 比 `verify_status` 更可信。兩者不一致時（例如 `verify_status=passed` 但 `qa_status=fail`）以 `qa_status` 為準——`verify_status` 只代表「AI 說它測過」，`qa_status` 是真的執行一次測試/判斷後的結果。

**不是重複，是不同層**：`verify_status` 缺了它，代表任務完成時 AI 完全沒做自我檢查；`qa_status` 缺了它，代表這個改動從沒被第三方獨立驗證過。理想狀態是兩者都有值，不是二選一。

**本次決策**（T-122）：只整併文件分工，不合併兩個欄位、不改 `verify-check.py` 邏輯、不遷移既有資料。理由與升級路徑見 `todo/spec/T-122-verify-qa-fields-integration.md`（僅存於私有 repo）。

---

**規格結束**
