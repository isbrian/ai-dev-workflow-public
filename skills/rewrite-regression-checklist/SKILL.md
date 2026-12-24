---
name: rewrite-regression-checklist
description: 重構/重寫時的差分驗證工具。盤點舊行為→預測新行為→產 checklist→逐項驗證。當使用者要重構既有功能、重寫模組、評估改動影響時使用。對應 ADR/可逆性評估。協作 /dual-review。
metadata:
  version: 1.0.0
---

# /rewrite-regression-checklist skill

重構 / 重寫前的回歸清單生成器——**把「可能壞掉的地方」寫下來再動手**。

---

## 為什麼用

| 不做這件事 | 會怎樣 |
|------------|--------|
| 改完才發現某個邊角案例沒測到 | 漏上線 |
| 自以為「沒改到那邊」 | 但 import 路徑被連帶改掉 |
| 沒有 baseline 對照 | 「之前可以嗎？」不知道 |

---

## 核心流程

```mermaid
flowchart TB
    A["收到重構/重寫需求"] --> B["盤點舊行為"]
    B --> C["預測新行為"]
    C --> D{"差異有多大？"}
    D -->|小| E["產 checklist<br/>逐項驗證"]
    D -->|大| F["先跑 /dual-review"]
    F --> E
    E --> G["全綠？"]
    G -->|是| H["合併"]
    G -->|否| I["回到 C 重新預測"]
```

---

## 四段式 SOP

### 1. 盤點舊行為（baseline）

| 問題 | 工具 |
|------|------|
| 這個函式/模組被誰呼叫？ | /codebase-memory（callers） |
| 有沒有測試覆蓋？ | `grep -r "describe.*<name>"` |
| 有沒有文件描述行為？ | README、ADR、註解 |
| 對外契約是什麼？ | 型別定義、API doc、OpenAPI |

**產出**：`baseline.md`（舊行為快照）

### 2. 預測新行為（target）

| 問題 | 答案格式 |
|------|---------|
| 新實作會做什麼？ | 條列 |
| 哪些行為不變？ | 條列 |
| 哪些行為改變？ | 條列 |
| 哪些行為消失？ | ⚠️ 高風險 |

### 3. 產 checklist

| 欄位 | 來源 |
|------|------|
| 測項 | 舊行為 × 新行為 對照 |
| 預期結果 | target |
| 風險標記 | ⚠️ 消失的行為 / 🔴 改變的契約 |
| 驗證方式 | 自動測試 / 手動 / 視覺 |

**範本**：

```markdown
## 重構回歸 checklist

| # | 測項 | 預期 | 風險 | 驗證方式 | 狀態 |
|---|------|------|------|---------|------|
| 1 | 輸入 null | 回空陣列 | 🟡 | unit test | ☐ |
| 2 | 並發 100 req | 不 deadlock | 🔴 | load test | ☐ |
| 3 | 舊 API 端點 | 仍 200 | 🔴 | curl | ☐ |
```

### 4. 逐項驗證

- 全綠 → 合併
- 有紅 → 回到步驟 2 重預測，或直接 abort

---

## 觸發關鍵字

| 類型 | 詞 |
|------|-----|
| 直接 | 「重寫 checklist」「重構差分」「回歸清單」「regression」「refactor safety」 |
| 間接 | 「這樣改會壞什麼」「升級會影響誰」「這邊改了其他地方會怎樣」 |

---

## ⛔ 絕對不要做

| 禁忌 | 後果 |
|------|------|
| ❌ 沒做 baseline 就改 | 改完不知道破了什麼 |
| ❌ checklist 只列「happy path」 | 邊角案例一定漏 |
| ❌ 跳過驗證就 merge | 風險回到原點 |
| ❌ 重大改動不走 /dual-review | 一個人盲點 |

---

## 何時不該用

| 情境 | 改用 |
|------|------|
| 全新功能（沒有 baseline）| /prompt-blueprint + /dual-review |
| Bug 修復（小範圍）| 直接修 + 寫回歸測試 |
| 改文案 / UI 微調 | /visual-self-check |

---

## 與其他 skill 協作

| Skill | 協作時機 |
|-------|---------|
| /dual-review | 重大改動（>100 行 / 改契約）必走 |
| /codebase-memory | 步驟 1 查 callers / callees |
| /deploy | merge 前最後一關 |
| /tech-stack-decision | 重構前的「是否該換框架」決策 |

---

## 範例（節錄）

```markdown
## 重構：將 XxxService 從 Callback 改 Promise

### Baseline
- 函式：`XxxService.fetch(cb)`
- callers：`grep "XxxService" --include="*.ts" -r`
- 測試：3 個 unit test
- 文件：README 第 4 節

### Target
- 改為：`XxxService.fetch(): Promise<T>`
- 行為不變：成功 / 失敗 / timeout 三種情境
- 行為改變：錯誤從 `(err, data)` → `throw`
- 行為消失：無

### Checklist
| # | 測項 | 預期 | 風險 | 驗證 | 狀態 |
|---|------|------|------|------|------|
| 1 | 成功情境 | resolve data | 🟢 | unit | ☐ |
| 2 | 失敗情境 | reject error | 🔴 | unit | ☐ |
| 3 | timeout | reject TimeoutError | 🔴 | unit | ☐ |
| 4 | 所有 callers 改寫 | 編譯過 | 🔴 | tsc | ☐ |
```

---

**更新時間**：2026-08-23
**版本**：1.0.0
