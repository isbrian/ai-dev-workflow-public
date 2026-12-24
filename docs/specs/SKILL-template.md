---
title: SKILL.md 範本（自我包含設計）
type: spec
version: 1.0.0
status: stable
generated_at: 2026-08-25
related_ticket: T-101a
borrowed_from: mattpocock/skills
---

# SKILL.md 範本

> **借鏡來源**：[mattpocock/skills](https://github.com/mattpocock/skills)（234k stars）的「自我包含 SKILL.md」設計哲學
> **適用範圍**：原始私有 repo 內**新建或大幅修改**的 skill
> **不適用範圍**：既有 skill 不主動重寫（YAGNI），僅在以下情境觸發：
> 1. 新建 skill
> 2. 既有 skill 因功能演進需重構（如 dispatch v1.4.0）
> 3. 寫出的 SKILL.md 找不到「使用時機 / 預期產出」段落

---

## 一、設計原則

### 1.1 自我包含（Self-Contained）

每個 `SKILL.md` 必須獨立可讀——**不需要外部文件也能正確觸發與執行**。

| 段名 | 必填 | 用途 |
|------|------|------|
| **目的** | ✅ | 一句話說明此 skill 做什麼 |
| **使用時機** | ✅ | 觸發條件（使用者說什麼 / 模型判斷什麼情境）|
| **執行步驟** | ✅ | Phase-by-phase 流程，每 phase 有明確輸入/輸出 |
| **預期產出** | ✅ | 列出產出檔案 / commit / 報告的位置與命名規則 |
| **問題導向** | ⚪ 選填 | 對比「其他方法為何不足」，強化觸發判斷 |

### 1.2 兩個維度分類（觸發者 × 領域）

| 維度 | 選項 |
|------|------|
| **觸發者** | `user-invoked`（使用者打 `/name`）vs `model-invoked`（AI 自動判斷）|
| **領域** | `engineering`（程式碼）vs `productivity`（一般流程）|

**核心設計**：user-invoked 可呼叫 model-invoked，但**model-invoked 之間不互相呼叫**（避免循環依賴）。

### 1.3 動詞導向命名

| 類型 | 範例 | 說明 |
|------|------|------|
| **動作動詞** | `grill-me` / `grill-with-docs` / `handoff` | 對應觸發動作 |
| **領域術語** | `triage` / `prototype` / `wizard` | 工程師直覺可理解 |
| **功能性產出** | `to-tickets` / `to-spec` | 明確標的 |

> **本專案現況**：50+ skill 多為「功能名」（`dispatch-task-execution` / `create-report`）而非「動詞」。新建 skill 仍可採動詞導向；既有 skill 不強制改名（YAGNI）。

---

## 三、frontmatter 規範

### 3.1 必填欄位

```yaml
---
name: <kebab-case-name>           # 對應目錄名（如 grill-me）
description: <一句話觸發描述>      # 觸發判斷的主要依據
user-invocable: true | false       # 是否可被使用者以 /name 直接呼叫
metadata:
  version: <semver>                # 從 1.0.0 起，重大變更升 major
  status: stable | beta | alpha    # 穩定度標記
  last_reviewed: <YYYY-MM-DD>      # 最後審視日期
---
```

### 3.2 選填欄位

```yaml
---
metadata:
  release_date: <YYYY-MM-DD>       # 首次發布
  codename: <一句話代號>            # 重大版本的代號
  category: <engineering | productivity>
  trigger: <model-invoked | user-invoked | hybrid>
---
```

### 3.3 description 撰寫公約

| 公約 | 範例 |
|------|------|
| ✅ **「Use when...」開頭** | `description: Use when reading dispatch file (todo/todo.md)...` |
| ✅ **明確觸發條件** | `Use when the user asks to read TODO.md for task execution` |
| ✅ **引用 `CONTEXT.md`（僅存於私有 repo）詞彙**（T-101b 起）| `description: Use when reading dispatch file (per project CONTEXT.md §3.1)...` |
| ❌ 避免模糊 | `description: This skill handles tasks`（無法觸發判斷） |
| ❌ 避免太長 | 超過 200 字——模型讀不進去 |

---

## 四、4 大必填段模板

### 4.1 目的（Purpose）

```markdown
## 目的

一句話說明此 skill 做什麼。例如：

> 執行派工單中的任務,逐項處理並產出單一任務的執行/分析報告。
```

### 4.2 使用時機（When to Use）

```markdown
## 使用時機

| 觸發類型 | 條件 | 範例訊息 |
|---------|------|---------|
| **使用者明確** | 使用者打 `/<skill-name>` 或訊息含關鍵字 | "幫我 dispatch T-005" |
| **模型判斷** | 當前 context 出現特定信號 | 派工單有未處理任務 |
| **不該觸發** | 反例——避免誤觸 | 不要在純閱讀時呼叫 |

**核心判斷**：<一句話濃縮觸發決策樹>
```

### 4.3 執行步驟（Execution Steps）

```markdown
## 執行步驟

### Phase 1: <名稱>

**輸入**: <從哪來>
**動作**: <要做什麼>
**輸出**: <產出什麼>

### Phase 2: <名稱>
...

### Phase N: 收尾
- commit / 報告 / 狀態更新
```

> **規範**：每個 phase 必須有「輸入 / 動作 / 輸出」三欄。

### 4.4 預期產出（Expected Output）

```markdown
## 預期產出

| 產出類型 | 路徑 / 命名 | 必填 |
|---------|------------|------|
| 主檔案 | `<path>` | ✅ |
| 報告 | `./report/<T-XXX>_<name>_<timestamp>_執行報告.md` | ✅ |
| 狀態更新 | `<dispatch-file>` 對應行 | ✅ |
| commit | `<branch>` 與 `<commit-hash>` | ⚪ |
```

---

## 五、選填段：問題導向（Problem-Oriented）

> **目的**：對比「其他方法為何不足」,強化觸發判斷的精確度。

```markdown
## 解決的問題

| 失敗模式 | 對應技能 | 為何其他方法不足 |
|---------|---------|----------------|
| 代理做的不是你要的 | `/grill-me` | 直接做會跳過需求確認 |
| 代理太囉嗦 | `/concise` | 沒有結構化簡潔公約 |
| ... | ... | ... |
```

> **借用自** mattpocock/skills 的失敗模式分類。**僅在大型 skill 或容易誤觸的 skill 才需要**——小型 skill 可省略。

---

## 六、命名公約

### 6.1 目錄與檔名

| 公約 | 範例 |
|------|------|
| ✅ kebab-case（小寫 + `-`）| `dispatch-task-execution/` |
| ✅ 名詞或動詞片語 | `create-report/`（功能性）/ `grill-me/`（動作動詞）|
| ❌ 避免底線或空格 | `dispatch_task_execution/` ❌ |
| ❌ 避免駝峰 | `dispatchTaskExecution/` ❌ |

### 6.2 觸發詞與目錄對應

| 目錄名 | 觸發詞 |
|--------|--------|
| `grill-me/` | `/grill-me` |
| `dispatch-task-execution/` | `/dispatch-task-execution` 或 `/dispatch`（如果有別名）|

**frontmatter `name` 必須與目錄名一致**——這是 Claude Code skill loader 的硬性要求。

---

## 七、完整範例：最短可運作 SKILL.md

```markdown
---
name: example-skill
description: Use when the user wants to demonstrate the SKILL.md template structure. Triggered by `/example-skill` or messages containing "show me a skill example".
user-invocable: true
metadata:
  version: 1.0.0
  status: stable
  last_reviewed: 2026-08-25
  category: productivity
  trigger: user-invoked
---

# Example Skill（範例技能）

> **這是 SKILL-template 的範例**——複製後改寫 name / description / phases 即可。

## 目的

展示 SKILL.md 範本的 4 大必填段結構。

## 使用時機

| 觸發類型 | 條件 | 範例訊息 |
|---------|------|---------|
| **使用者明確** | 打 `/example-skill` | `/example-skill` |
| **模型判斷** | 使用者訊息含「skill 範本」 | "給我看 SKILL.md 範本" |
| **不該觸發** | 詢問既有 skill 細節 | "dispatch 怎麼用" |

**核心判斷**：使用者要「建立」或「看」skill 範本時觸發。

## 執行步驟

### Phase 1: 確認需求

**輸入**: 使用者訊息
**動作**: 判斷是要看範本、還是要套範本新建 skill
**輸出**: 明確意圖

### Phase 2: 產出

**輸入**: Phase 1 意圖
**動作**:
- 若是「看範本」→ 顯示本文檔第七節
- 若是「新建」→ 複製本文檔第七節,提示使用者改寫 name/description/phases

**輸出**: 對應檔案或螢幕文字

### Phase 3: 收尾

**輸入**: Phase 2 產出
**動作**: 無（此 skill 不寫檔）
**輸出**: 結束

## 預期產出

| 產出類型 | 路徑 / 命名 | 必填 |
|---------|------------|------|
| 螢幕輸出 | 顯示範本 | ⚪ |
| 新檔案（若使用者要求）| `<使用者指定路徑>/SKILL.md` | ⚪ |
```

---

## 八、既有 skill 對照表

> 本表列出 5 個典型既有 skill 與本範本的差距——作為未來重構的參考,**不立即執行**。

| 既有 skill | 缺「使用時機」段 | 缺「預期產出」段 | 缺「問題導向」 | 重構優先 |
|------------|----------------|----------------|--------------|---------|
| `dispatch-task-execution` | ⚠️ Overview 有但混雜 | ✅ Self Contract 有 | ❌ 無 | 🟢 低（已穩定）|
| `create-report` | ⚠️ 「When to Use」有但簡略 | ✅ Output 有 | ❌ 無 | 🟢 低 |
| `backlog-operations` | ❌ 缺 | ❌ 缺 | ❌ 無 | 🟡 中（曾誤觸）|
| `grill-me` | ❌ 缺（plugin 版）| ❌ 缺 | ❌ 無 | 🟡 中 |
| `codebase-memory` | ⚠️ 簡略 | ❌ 缺 | ❌ 無 | 🟢 低 |

> **原則**：不主動重構；只在「被誤觸」或「使用者明確要求」時啟動重構工單。

---

## 九、與 T-101b（CONTEXT.md）的銜接

T-101b 將建立 `CONTEXT.md` 詞彙表,**在此 SKILL.md 範本應引用之處**：

| 章節 | 引用 |
|------|------|
| frontmatter `description` | 可引用 CONTEXT.md 中的標準術語 |
| 4.2 使用時機 | 觸發詞與 CONTEXT.md 詞彙對齊 |
| 4.4 預期產出 | 命名規則與 CONTEXT.md 一致 |

> **T-101b 完成後**,本範本的 §三 frontmatter 規範應新增「description 必須引用 CONTEXT.md 詞彙」公約。

---

## 十、版本演進

| 版本 | 日期 | 變更 |
|------|------|------|
| 1.0.0 | 2026-08-25 | 初版,借鏡 mattpocock/skills 自我包含設計（T-101a）|

---

**產出時間**:2026-08-25
**對應工單**:`report/T-101a_SKILL-template建立_*.md`（僅存於私有 repo）
**借鏡來源**:[mattpocock/skills](https://github.com/mattpocock/skills)