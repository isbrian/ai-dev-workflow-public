---
name: prompt-blueprint
description: 結構化 prompt 設計。當使用者說「寫 prompt」「prompt 設計」「設計 prompt」「prompt 模板」時使用。四段式：角色+任務+限制+輸出格式。與 prompting-best-practices（心法）/ prompting-template（範本）互補。
metadata:
  version: 1.0.0
---

# /prompt-blueprint skill

從需求反推結構——把模糊需求翻成可重用的 prompt 模板。

---

## 與其他 prompt skill 的分工

| Skill | 角色 |
|-------|------|
| **prompt-blueprint（本）** | 從需求反推結構，產模板 |
| prompting-best-practices | 心法、原則、避免哪些寫法 |
| prompting-template | 範本（已設計好的模板） |

**使用順序**：best-practices（學原則）→ blueprint（本，產結構）→ template（套既有範本）。

---

## 四段式結構

| 段 | 內容 | 範例 |
|----|------|------|
| **角色** | AI 扮演什麼 | 「你是資深後端工程師」 |
| **任務** | 做什麼 | 「幫我設計 REST API」 |
| **限制** | 不能做什麼 | 「不能用 Redis、不要外部依賴」 |
| **輸出格式** | 怎麼呈現 | 「Markdown，含 curl 範例」 |

---

## 流程

```mermaid
flowchart TB
    A["收到模糊需求"] --> B["澄清關鍵詞"]
    B --> C["套四段式"]
    C --> D["產 prompt 草案"]
    D --> E["自驗收：<br/>1. 角色明確？<br/>2. 任務單一？<br/>3. 限制具體？<br/>4. 輸出可驗？"]
    E -->|否| F["修"]
    E -->|是| G["交付"]
    F --> C
```

---

## 必做：自驗收 4 題

| 題 | 通過條件 |
|----|---------|
| 角色明確？ | AI 知道自己是誰 |
| 任務單一？ | 一個 prompt 做一件事 |
| 限制具體？ | 「不能太長」不行，「不能超過 200 字」才行 |
| 輸出可驗？ | 知道什麼是合格、什麼是不合格 |

---

## 範本（5 個行業）

### 範本 1：程式碼生成

```
你是 {資深後端工程師}。
任務：幫我設計 {REST API for X}。
限制：{不能用 Redis}、{API 必須 idempotent}、{不超過 50 行程式碼}。
輸出格式：Markdown，含 curl 範例與 error code 對照表。
```

### 範本 2：文件撰寫

```
你是 {技術文件撰寫者}。
任務：為 {功能 X} 寫使用者手冊。
限制：{用繁中}、{目標讀者是非工程師}、{每節不超過 300 字}。
輸出格式：Markdown，含截圖位置標註。
```

### 範本 3：資料分析

```
你是 {資料科學家}。
任務：分析 {CSV 檔，欄位 A/B/C} 的關聯性。
限制：{不用 ML}、{只用 pandas + matplotlib}、{可重現}。
輸出格式：Markdown，含圖表 base64 內嵌。
```

### 範本 4：bug 排查

```
你是 {系統架構師 + SRE}。
任務：排查 {服務 Y} 的 {記憶體洩漏} 問題。
限制：{不重啟}、{只能用既有 log}、{給 root cause hypothesis}。
輸出格式：Markdown，含排查指令序列 + 預期結果。
```

### 範本 5：決策評估

```
你是 {tech lead}。
任務：評估 {方案 A vs B vs C} 的取捨。
限制：{考慮成本/學習曲線/可逆性}、{給 6 個月視角}、{不要推薦單一方案}。
輸出格式：Markdown 決策矩陣表。
```

---

## ⛔ 常見錯誤

| 錯誤 | 反例 | 正解 |
|------|------|------|
| 角色過度抽象 | 「你是專家」 | 「你是 10 年經驗的 Rails 工程師」 |
| 任務多重 | 「幫我寫 API 並部署」 | 拆成兩 prompt |
| 限制模糊 | 「寫得清楚一點」 | 「每節不超過 300 字，含 1 個程式碼範例」 |
| 輸出無法驗 | 「寫得好」 | 「輸出可執行的 shell script」 |

---

## 觸發關鍵字

| 類型 | 詞 |
|------|-----|
| 直接 | 「寫 prompt」「prompt 設計」「設計 prompt」「prompt 模板」 |
| 間接 | 「這個 prompt 怎麼寫」「我想自動化這個對話」 |

---

## 與其他 skill 協作

| Skill | 協作 |
|-------|------|
| /dispatch-task-execution | 產出的 prompt 可直接派工執行 |
| /tech-stack-decision | 選型類 prompt 用 blueprint 結構化 |
| /prompting-template | 套既有範本加速 |

---

**更新時間**：2026-08-23
**版本**：1.0.0