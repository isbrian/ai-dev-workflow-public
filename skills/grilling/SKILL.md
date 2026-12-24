---
name: grilling
description: 對計畫或決策進行徹底訪談。當使用者想要壓力測試他們的想法，或使用任何「grill」觸發語時使用。
metadata:
  version: 2.0.0
  status: stable
  release_date: 2026-08-22
  last_reviewed: 2026-08-22
  changelog: |
    2.0.0 (2026-08-22): Phase 1-5 全數實作完成，包含 auto-append、拆分識別、cycle time 追蹤、規格書自動建立
---

> 來源與授權：改寫自 [mattpocock/skills](https://github.com/mattpocock/skills)，MIT 授權（Copyright (c) 2026 Matt Pocock），經繁體中文翻譯與擴充修改；詳見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

# grilling skill（擴充版）

對這個計畫或決策的每個面向進行徹底訪談，直到我們達成**共同理解**。沿著決策樹的每個分支向下走，逐一解決決策之間的依賴關係。每個問題都要提供我的建議答案。

一次問一個問題，等待您的回饋後才繼續。一次性問多個問題會讓人困惑。

如果某個**事實**可以透過探索環境（檔案系統、工具等）找到，就去查詢，而不是問我。但**決策**是您的——把每個決策都拋給我，等待我的回答。

在我確認我們已達成共同理解之前，不會開始付諸行動。

---

## 核心流程

```mermaid
flowchart TB
    A["grill-me 訪談開始"] --> B["訪談進行中"]
    B --> C{"偵測到需求可拆分？"}
    C -->|是| D["提示拆分"]
    D --> E{"使用者回覆"}
    E -->|"拆分"| F["識別各需求名稱"]
    E -->|"不分"| G["視為單一需求"]
    C -->|否| G
    F --> H["訪談結案"]
    G --> H
    H --> I{"使用者說<br/>確認/結束/寫入"}
    I -->|否| B
    I -->|是| J["auto-append 執行"]
    J --> K["檢查前置條件"]
    K --> L{"通過？"}
    L -->|否| M["提示修正"]
    L -->|是| N["寫入 todo/todo.md"]
    N --> O["建立規格書"]
    O --> P["輸出 summary"]
```

---

## Helper Script

使用 `grill-tools.py` 執行強健的檔案操作：

```bash
grill-tools.py --version        # 顯示版本
```

### 子指令

| 子指令 | 功能 |
|--------|------|
| `parse-session "文字"` | 從對話文字解析需求資訊 |
| `next-id` | 取得下一個 T-XXX ID |
| `append-task --id T-XXX --name "名稱"` | 寫入派工單（atomic write）|
| `create-spec --name "名稱" --template full\|troubleshooting` | 建立規格書 |
| `detect-split "文字"` | 偵測潛在任務拆分 |

詳細說明見下方章節。

---

## Phase 1：auto-append 核心邏輯

### 觸發時機

當使用者在訪談中說出以下語句時，視為「確認」信號：

| 類型 | 觸發語句範例 |
|------|------------|
| 明確確認 | 「好，確認了」「訪談結束」「可以寫入派工單」「就這樣，寫入吧」 |
| 決定性語句 | 「好，就這樣做」「就按這個方向」「確定了」 |
| 結案信號 | 「好，沒問題了」「可以開始了」「付諸行動吧」 |

### 前置條件檢查

| 檢查項目 | 失敗時行為 |
|---------|-----------|
| `todo/todo.md` 是否存在 | 提示使用者：「請先建立 `todo/todo.md`」|
| 是否已有相同需求名稱的 `待執行` 或 `🔄 重試中` 項目 | 提示：「已有相同需求正在進行中，要繼續新增嗎？」 |
| 需求名稱是否已取得 | 若尚未取得需求名稱，中斷並要求確認 |

### 執行流程

```
1. 解析對話中的需求資訊（使用 grill-tools.py parse-session）
2. 決定 T-XXX ID（使用 grill-tools.py next-id）
3. 寫入 todo/todo.md（使用 grill-tools.py append-task）
4. 建立規格書（使用 grill-tools.py create-spec）
5. 輸出 summary
```

---

## Phase 2：規格書自動建立

### 判斷邏輯

根據訪談中取得的資訊充足程度，決定建立哪種模板：

| 資訊充足程度 | 判斷條件 | 建立 |
|-------------|---------|------|
| 充足 | 背景 + 實作方向 + 驗收標準 皆有 | 完整模板 |
| 不足 | 缺少任一項 | 排查模板 |

### 使用 create-spec 子指令

```bash
# 完整模板
grill-tools.py create-spec \
  --name "電子報系統" \
  --template full \
  --background "使用者需要收到定期的電子報" \
  --direction "用Node.js + Express" \
  --criteria "必須能定時發送,必須能追蹤開信率"

# 排查模板
grill-tools.py create-spec \
  --name "電子報系統" \
  --template troubleshooting
```

---

## Phase 3：拆分識別與建議

### 偵測關鍵字

| 關鍵字 Pattern | 建議動作 |
|----------------|---------|
| `獨立的...` | 提示拆成多個 T-XXX |
| `另外...`、`但也要...` | 提示拆成多個 T-XXX |
| 涉及不同模組 | 自動建議拆分 |
| `先做...再說...`、`分兩階段` | 提示分批次 |
| 優先權差異大 | 提示拆分 |

### 使用 detect-split 子指令

```bash
grill-tools.py detect-split "要做電子報系統，另外還有會員系統需要獨立的API"
```

---

## Phase 4：前置條件檢查與錯誤處理

### 錯誤處理矩陣

| 錯誤情境 | 處理方式 |
|---------|---------|
| `todo/todo.md` 不存在 | 提示建立後重試 |
| 已有相同需求名稱 | 提示覆寫/跳過/新增 |
| 寫入失敗（磁碟錯誤）| 輸出錯誤訊息，不更新任何檔案 |
| 規格書建立失敗 | 仍寫入派工單，規格書補建 |

### 防呆設計

- **Atomic write**：先寫 temp 檔，再 rename
- **Dry run 模式**：所有寫入指令支援 `--dry-run`
- **錯誤回傳**：失敗時回傳結構化錯誤訊息

---

## Phase 5：Cycle Time 起始追蹤

### started_at 寫入時機

`started_at` 在 **auto-append 執行時**寫入 `todo/todo.md`。

### 寫入格式

```bash
grill-tools.py append-task \
  --id T-004 \
  --name "電子報系統" \
  --started-at 2026-08-21_1430
```

### 覆寫規則

dispatch-task-execution 接手後，可自行覆寫 `started_at`。

---

## 子指令詳細說明

### parse-session

解析對話文字中的需求資訊：

```bash
grill-tools.py parse-session "要做電子報系統，需要多語言支援，用Node.js實作，必須能定時發送"
```

輸出：
```json
{
  "name": "電子報系統",
  "background": null,
  "direction": "用Node.js實作",
  "criteria": ["必須能定時發送"],
  "confidence": 0.75
}
```

### next-id

取得下一個 T-XXX ID：

```bash
grill-tools.py next-id
# {"next_id": "T-005"}
```

### append-task

寫入任務到派工單（atomic write）：

```bash
grill-tools.py append-task --id T-004 --name "電子報系統" --started-at 2026-08-21_1430
```

支援 `--dry-run` 預覽。

### create-spec

建立規格書：

```bash
grill-tools.py create-spec \
  --name "電子報系統" \
  --template full \
  --background "使用者需要收到定期的電子報" \
  --direction "用Node.js + Express" \
  --criteria "必須能定時發送,必須能追蹤開信率"
```

支援 `--dry-run` 預覽。

### detect-split

偵測任務拆分：

```bash
grill-tools.py detect-split "要做電子報系統，另外還有會員系統"
```

輸出：
```json
{
  "has_split": true,
  "reasons": ["明確提及「獨立的」"],
  "suggestions": ["會員系統"],
  "confidence": 0.75
}
```

---

## 交接給 dispatch-task-execution

grill-me 完成後，告知使用者可以交接：

```
訪談已完成，派工單已寫入。

使用「開始執行」指令，dispatch-task-execution 會接手後續實作。
```

---

## 附錄：Helper Script 安裝

Helper script 位於：

```
~/.claude/skills/grilling/scripts/grill-tools.py
```

確保有執行權限：

```bash
chmod +x ~/.claude/skills/grilling/scripts/grill-tools.py
```
