---
name: ui-design-zh
description: 產出中文網頁 / UI 時使用——中文排版規範（行高、行長、中英混排間距）與 AI 生成感自動檢查。官方 frontend-design skill 是英文導向，其「line length < 80 characters」等建議直接套用中文會出錯，本 skill 補這塊並提供可執行的 slop 檢查。觸發詞：「做網頁」「UI 優化」「設計介面」「前端版面」「排版調整」。
metadata:
  version: 1.0.0
  last_reviewed: 2026-09-22
  source_adr: docs/adr/0001-ai-report-generation-stack.md
---

# 中文 UI 設計規範

---

## 與其他 skill 的分界

| Skill | 管什麼 | 來源 |
|-------|--------|------|
| `frontend-design`（官方） | 設計方法論、視覺方向、避免模板感 | plugin，Apache 2.0 |
| `theme-factory`（官方） | 10 套配色＋字體配對 | plugin，Apache 2.0 |
| **`ui-design-zh`**（本 skill） | **中文排版規範 + AI slop 自動檢查** | 本地 |
| `document-generation` | PPTX / Office 實體檔案產製 | 本地 |

**先讀官方 `frontend-design` 建立設計方向，再用本 skill 處理中文細節與驗收。**

> ⚠️ 官方的排版建議是英文導向，**不可直接套用中文**：
> 它說「line lengths of less than 80 characters」——中文一行 80 字遠超舒適閱讀；
> 它說「serif body text 給更多 line-height」——中文明體與拉丁 serif 的字面率、
> 視覺重心完全不同。詳見下節。

---

## 🔴 中文排版規範

官方 skill 完全沒有涵蓋這塊。

| 項目 | 中文 | 英文（官方建議） | 為什麼不同 |
|------|------|-----------------|-----------|
| **內文行高** | **1.7 ~ 1.8** | 1.4 ~ 1.5 | 中文字面率高、無上下伸部，行距不足會糊成一片 |
| **單行字數** | **30 ~ 40 字**（約 `34em`） | < 80 characters | 中文每字資訊密度高，80 字一行掃視困難 |
| **中英混排** | 中西文間留 **0.25em** | — | 沒有間隙時中英黏連，辨識度大幅下降 |
| **小字字重** | 不低於 **400** | 300 可用 | 中文筆畫多，細字重在 14px 以下會斷裂 |
| **標點** | 全形標點擠壓、避頭尾 | — | 連續全形標點會出現大片空白 |

### 字體

```css
/* HTML 有 fallback 機制，不用白不用 */
font-family: "PingFang TC", "Noto Sans TC", "Microsoft JhengHei", sans-serif;
```

- **HTML**：一定要寫 fallback 清單（Windows 沒有 PingFang，會掉到新細明體）
- **PPT / Office**：格式只存單一字體名，**無 fallback**，且 `PingFang TC` 在產製管線會渲染成空白方框 —— 用 `Heiti TC`，見 `document-generation`

### 行長的實務判斷

純中文頁與中英混排的技術文件，舒適行長差很多：

| 中文密度 | 建議上限 |
|---------|---------|
| ≥ 70%（幾乎純中文） | `48ch` / `36em` |
| 25 ~ 70%（中英混排） | `72ch` / `52em` |
| < 25% | 適用英文標準 |

`check-ui-slop.py` 會自動判斷密度再套用對應閾值。

---

## AI 生成感檢查

官方 `frontend-design` 點名的破綻，可機械判定的部分已做成檢查：

| 類別 | 特徵 |
|------|------|
| 配色 | `#F4F1EA` 暖奶油底、`#D97757` terracotta（**Claude 自己的介面色**）、`#0B0B0B`/`#111` 假黑 |
| SaaS-card kit | 全站單一 `border-radius`、所有卡片同一個 `rgba(0,0,0,.1)` 陰影 |
| 模板套路 | 全大寫 + 字距放寬的 eyebrow、`A · B · C` 中間點串接、按鈕文字尾端加 `→` |
| 動效 | 每個區塊都 fade-and-slide-up 進場 |
| 字體 | `Inter`（官方 `web-artifacts-builder` 明確點名） |

### 指令

```bash
C=~/.claude/skills/ui-design-zh/scripts/check-ui-slop.py

.venv/bin/python "$C" page.html            # ERROR 才回傳 1
.venv/bin/python "$C" --strict page.html   # WARN 也視為失敗
```

**ERROR（硬性）**：缺 `prefers-reduced-motion`、中文字體無 fallback ——這兩項是無障礙與跨平台的硬要求。

**WARN（啟發式）**：其餘為風格判斷。**有意為之的設計可以無視**——例如品牌色剛好接近被點名的色值、或刻意的極簡統一圓角。工具負責提醒，不負責決定。

---

## 正面做法

避開 slop 之後，還要有東西撐起設計：

- **結構性元素用來編碼資訊，不作裝飾**
  例：淘汰項用刪除線 + 紅色左邊框，通過項用綠色——邊框顏色本身攜帶語意，
  而非「讓卡片好看一點」。
- **把大膽用在一個地方**
  讓一個元素成為記憶點，其餘保持克制。
- **數字標記只在內容真的是序列時使用**
  `01 / 02 / 03` 用在非序列內容上是典型的裝飾性誤用。
- **色盲友善**
  資料色用 `data-visualization` skill 的調色盤：
  `#4C72B0` `#DD8452` `#55A868` `#C44E52` `#8172B3` `#937860`
  語意不可只靠顏色，要有符號或文字輔助。

---

## 搭配 theme-factory

`theme-factory` 提供 10 套配色＋字體配對，可直接用於網頁。

**但字體配對全部是 `DejaVu Sans`（英文導向），中文必須替換。**
配色可直接取用，字體一律換成上方的中文 fallback 清單。

---

**選型依據**：[ADR-0001](../../docs/adr/0001-ai-report-generation-stack.md)
