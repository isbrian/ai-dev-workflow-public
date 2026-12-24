---
name: document-generation
description: 產製 PPTX / DOCX / XLSX / 互動 HTML「實體檔案」時使用——含中文字體強制規範（PingFang TC 禁用）、pptxgenjs gotcha 清單、三層驗證 SOP。觸發詞：「做簡報」「輸出 PPT / Word / Excel」「產互動儀表板」。分界：報告「內容與檔名」用 create-report，Markdown 寫作規範用 document-output-standards，本 skill 只管「檔案產製與渲染驗證」。
metadata:
  version: 1.0.0
  last_reviewed: 2026-09-22
  source_adr: docs/adr/0001-ai-report-generation-stack.md
---

# 文件產製規範

產製**實體檔案**（`.pptx` / `.docx` / `.xlsx` / 自包含 `.html`）的技術實作規範。

---

## 與其他 skill 的分界

| Skill | 管什麼 | 不管什麼 |
|-------|--------|---------|
| `document-output-standards` | Markdown 文件的**寫作**規範（語言、連結格式、Mermaid） | 二進位檔案產製 |
| `create-report` | 進度報告的**內容組織**與檔名 | 渲染與驗證 |
| `html-report` | JSON IR → **架構／流程／時序圖**的互動 HTML（pan/zoom/trace） | PPTX/Office、資料儀表板 |
| **`document-generation`**（本 skill） | **產製與驗證實體檔案**的技術實作 | 內容該寫什麼 |

可疊加：用 `create-report` 決定內容 → 用本 skill 產出 PPTX → 用 `document-output-standards` 規範隨附的 markdown。

> **與 `html-report` 的分界**：要畫的是**架構圖／流程圖／時序圖**且已有 JSON IR → 用 `html-report`（它 `disable-model-invocation: true`，需主動呼叫）。要的是**資料儀表板或多格式報告** → 用本 skill。

---

## 全域環境（已安裝，user scope）

```bash
# marketplace（已加入 ~/.claude/settings.json）
claude plugin marketplace add anthropics/knowledge-work-plugins
claude plugin marketplace add anthropics/skills

# plugin（已啟用）
claude plugin install data@knowledge-work-plugins              # 資料接入 + 本地圖表 + build-dashboard
claude plugin install example-skills@anthropic-agent-skills    # theme-factory + frontend-design
claude plugin install document-skills@anthropic-agent-skills   # pptx / docx / xlsx / pdf
```

換機或重裝時照上面重建。可用 `/data:build-dashboard`、`/data:write-query` 等 slash command。

### ⚠️ 授權約束

`pptx` / `docx` / `xlsx` / `pdf` 四個 skill 是 **Proprietary**，其 `LICENSE.txt` 禁止「在 Services 外保留副本」「複製」「衍生作品」「散布」。

- ✅ 必須經 `claude plugin install` 使用
- ❌ 不得 fork、不得把 SKILL.md 內容抄進自有 repo
- ❌ 不得採用 [tfriedel/claude-office-skills](https://github.com/tfriedel/claude-office-skills)（複製了官方內容，作者已自行加註建議改用官方）

`theme-factory` / `frontend-design` / `build-dashboard` / `data` plugin 為 **Apache 2.0**，可自由 fork 改造。

---

## 🔴 中文字體強制規範

**這是最容易踩且最難察覺的坑。**

| 字體 | 可用性 | 說明 |
|------|--------|------|
| `PingFang TC` | ❌ **禁用於產製管線** | fontconfig 解析不到，轉檔時中文整段渲染為**空白方框**。實測 `fc-list` 看不到它 |
| **`Heiti TC`** | ✅ **預設採用** | macOS 內建正體黑體，`fc-match` 正確解析至 `STHeiti Medium.ttc` |
| `DejaVu Sans` | ⚠️ 僅英文 | **`theme-factory` 十套主題的字體配對全部是這個**，做中文文件必須替換 |

### 必做

1. 用 `theme-factory` 挑主題時，**只取配色，字體一律換掉**
2. PPT/Office 產製用 `Heiti TC`
3. HTML 可用 CSS fallback 清單：`"PingFang TC","Noto Sans TC","Microsoft JhengHei",sans-serif`（瀏覽器有 fallback 機制，PPT 沒有）

> PPT 格式只能儲存**單一字體名**，無 fallback 清單可用。跨平台交付（Windows）仍會 fallback，需個案評估。

---

## pptxgenjs Gotcha

官方 `pptx` skill 的 gotcha 清單以外，**實測另外踩到的 4 個**。前 3 個 `validate.py` 完全抓不到。

### 1. 🔴 資料標籤會被四捨五入（最危險）

pptxgenjs 預設寫入 `formatCode="#,##0"`——**有 `numFmt` 節點，但零小數位**，於是 `4.80` 顯示成 `5`、`3.90` 顯示成 `4`。不會損毀檔案、不會被任何 schema 檢查攔截，卻直接扭曲報告數據。

> 因為預設值「存在但錯誤」，檢查「有沒有 `numFmt`」是抓不到的。
> `verify-deck.py` 的做法是比對**資料是否含小數**與 **formatCode 是否保留小數位**。

```js
// ponytail: dep: pptxgenjs 原生圖表 | upgrade if: 需要 PPT 無原生支援的圖型才改用圖片
s.addChart(pres.ChartType.bar, data, {
  showValue: true,
  dataLabelFormatCode: "0.00",   // ← 必填，否則 4.80 顯示為 5
  dataLabelPosition: "outEnd",   // 非 stacked 才可用；stacked 用 outEnd 會損毀檔案
});
```

### 2. 橫條圖順序由下往上

`barDir: "bar"` 時第一個類別排在**最底**。要讓最優項顯示在最上方，必須**反轉輸入陣列**。

```js
labels: ["D. 最低", "C", "B", "A. 最高"],   // 反轉後 A 才會在最上面
values: [2.9, 3.4, 3.9, 4.8],
```

### 3. 表格 colW 總和超出不會縮放，最右欄直接被切掉

```js
const W = 13.33 - M * 2;                      // LAYOUT_WIDE 可用寬度
const colW = [3.23, 1.8, 1.6, 1.6, 1.6, 2.0];
console.assert(
  Math.abs(colW.reduce((a, b) => a + b, 0) - W) < 0.01,
  `colW 總和 ≠ 可用寬度`                       // ← 加 assert 防回歸
);
```

> ⚠️ **python-pptx 的邊界檢查攔不到這個**——表格 shape 本身在邊界內，溢出發生在內部欄寬總和。自動檢查有盲區。

### 4. 不要用極細矩形畫分隔線

高度 < 0.02" 的填充矩形會被渲染端**加粗並加深**，HTML 的 1px 淺灰線在 PPT 變成深色粗線，破壞跨格式一致性。

```js
// ✅ 用原生 line shape
slide.addShape(pres.ShapeType.line, {
  x: M, y, w: W, h: 0,
  line: { color: "E4E7E9", width: 1 },
});
```

---

## 驗證三件組

**單一工具無法完成驗證，三者必須並用。**

```mermaid
flowchart LR
    A["產出 .pptx"] --> B["validate.py<br/>schema / 關聯 / 圖表結構"]
    B --> C["LibreOffice → PDF → PNG<br/>版面 / 溢出 / 重疊 / 數值"]
    C --> D["qlmanage<br/>中文字體實際渲染"]
    D --> E{"全數通過？"}
    E -->|否| F["修正生成腳本<br/>不手改打包後的 XML"]
    F --> A
    E -->|是| G["交付"]
```

| 工具 | 驗證對象 | 侷限 |
|------|---------|------|
| `validate.py` | OOXML schema、關聯、內容類型、圖表 | **抓不到任何視覺問題** |
| LibreOffice → PDF → PNG | 版面結構、邊界溢出、重疊、圖表數值 | 中文顯示為方框（環境限制） |
| `qlmanage`（macOS 原生） | 中文字體實際渲染 | **僅輸出第一頁** |

### 本 skill 附帶的工具

| 檔案 | 用途 |
|------|------|
| [scripts/verify-deck.py](scripts/verify-deck.py) | **自動檢查上述 4 個 gotcha**——資料標籤格式、表格欄寬溢出、字體黑名單、stacked/outEnd、元素越界 |
| [scripts/render-preview.py](scripts/render-preview.py) | 一次產出 LibreOffice 逐頁版面圖 + qlmanage 原生封面 |
| [scripts/deck-skeleton.js](scripts/deck-skeleton.js) | PPT 生成骨架範本，**正確做法已內建**（複製用，不可原地執行） |

```bash
SK=~/.claude/skills/document-generation/scripts
OFFICIAL=~/.claude/plugins/marketplaces/anthropic-agent-skills/skills/pptx/scripts

# 1. schema 驗證（官方，需 Python 3.10+ 與 defusedxml；系統 python3 常為 3.9）
.venv/bin/python "$OFFICIAL/office/validate.py" out.pptx

# 2. 視覺缺陷驗證（本 skill，validate.py 抓不到的部分）
.venv/bin/python "$SK/verify-deck.py" out.pptx --font-allow "Heiti TC,Menlo"

# 3. 產出預覽圖，用眼睛看
.venv/bin/python "$SK/render-preview.py" out.pptx -o /tmp/preview
```

> ⚠️ **第 1 步與第 2 步互補，都要跑。** 實測 `validate.py` 連續四次回報
> `All validations PASSED` 的檔案，仍有 4 個視覺缺陷，其中資料標籤四捨五入
> 直接扭曲了報告數據。

### 環境需求

| 項目 | 要求 |
|------|------|
| `validate.py` | Python **3.10+**（使用 `match` 語法）+ `defusedxml`。系統 python3 常為 3.9，需另建 venv |
| 版面驗證 | LibreOffice（`brew install --cask libreoffice`） |
| HTML 驗證 | Playwright（`full_page=True` 截圖） |

> LibreOffice 的中文方框即使 `fc-cache -f` 重建後仍存在，這是它自身限制。**檔案本身正確**——用 python-pptx 讀取可確認文字完整。

---

## HTML 互動報表

- 用 `/data:build-dashboard` 產自包含 HTML（內嵌 JSON，瀏覽器直開，無需 server）
- 圖表在瀏覽器端渲染，**不需要 matplotlib**
- 資料量小時（< 50 筆）手寫 CSS + 內嵌 SVG 比引入圖表庫更可控
  <br>`ponytail: native: CSS + inline SVG | upgrade if: 需要互動 tooltip 或資料超過 50 筆，改用 ECharts`

### 避開 AI 生成感

`frontend-design` skill 點名的破綻，產報告時逐項避開：

- ❌ 暖奶油底 `#F4F1EA` + 陶土橘 `#D97757`（這是 Claude 自己的色，一眼被看穿）
- ❌ 統一圓角的 SaaS 卡片堆疊、每張卡同樣的 `rgba(0,0,0,.1)` 陰影
- ❌ 全大寫 eyebrow 標籤、`A · B · C` 中間點串接、按鈕文字後加 `→`
- ❌ 每個區塊都 fade-and-slide-up 進場
- ❌ 只把標題中一個詞變色或變粗
- ✅ **結構性元素用來編碼資訊**：淘汰項用刪除線 + 紅色左邊框，通過項用綠色——不是裝飾

---

## 圖表選擇（有效性）

`data-visualization` skill 的負面規則，比「能畫幾種圖」重要：

| 禁止 | 理由 |
|------|------|
| 3D 圖表 | **Never**。扭曲感知且不增加資訊 |
| 餅圖（≥ 6 類） | 人類比較角度的能力很差。改用長條圖 |
| 雙軸圖 | 會暗示不存在的相關性。用則必須明確標註兩軸 |
| 堆疊長條（多類別） | 中間段無法比較。改用小倍數圖或分組長條 |

排序類一律用**橫向長條圖**並排序——異常值會自己浮現。

---

## 跨格式一致性

同一份報告輸出多種格式時，**用同一組 hex 常數與版面邏輯**，不要各寫各的。

驗收標準：產出後並排比對，**若視覺不一致，「美觀」前提即不成立**，應退回修正而非繼續投入模板化。

---

**選型依據**：[ADR-0001](../../docs/adr/0001-ai-report-generation-stack.md)（含 23 個候選的評分矩陣、AntV 資料外送問題、完整實測紀錄）
