# ADR-0001: AI 報告產出技術棧選型

**狀態**：✅ 接受
**範圍**：🌐 **全域**——plugin 安裝於 user scope（`~/.claude/settings.json`），對所有專案生效
**日期**：2026-09-22
**承認日**：2026-09-22
**決策者**：維護者
**分析者**：Claude
**配套 skill**：[document-generation](../../skills/document-generation/SKILL.md)

---

## 背景

建立一套讓 AI 產出「有效且美觀」報告文件的技術棧。全新專案，無既有實作。

### 需求約束（2026-09-22 確認）

| 面向 | 確認內容 | 對選型的影響 |
|------|---------|-------------|
| **交付格式** | 網頁 HTML（互動）、PPT 簡報、Word / Excel | 四格式並行。**未選 PDF** |
| **資料來源** | Excel/CSV、資料庫 SQL、API 串接、文字為主 | 需統一接入層 |
| **資料外送** | **不可外送，必須本地產圖** | 🔴 硬性淘汰門檻 |
| **產出頻率** | 定期（月報／週報）＋ 一次性並存 | 需「核心模板 + 彈性外掛」架構 |

### 兩個決定性發現

**發現 1：「未選 PDF」推翻了 Typst／Quarto 路線**

Typst（★56k）與 Quarto（★6k）的核心價值是 PDF 排版品質。交付格式為 HTML + Office 時，該優勢完全無法兌現，反而要付出學習 Quarto YAML + Typst DSL 的成本。

**發現 2：AntV 生態踩到硬性門檻**

[antvis/chart-visualization-skills](https://github.com/antvis/chart-visualization-skills) 的 `chart-visualization/SKILL.md` 實作為：

```bash
curl -X POST https://antv-studio.alipay.com/api/gpt-vis -d '{...資料...}'
```

三個問題：
1. **資料送往第三方伺服器**（阿里／螞蟻集團），違反「不可外送」硬條件
2. 回傳 `resultObj` 是**圖片 URL 而非本地檔案**，長期會失效，定期報告無法存檔
3. 單點依賴，該 API 中斷即全線停擺

其 `infographic-creator`（資訊圖表 DSL）能力獨特，但同樣走外部渲染，一併淘汰。**DSL 設計思路可留作未來自建參考。**

---

## 淘汰門檻篩選

先以硬條件過濾，再對存活者評分——避免硬性風險被加權稀釋。

| 候選 | 資料外送？ | 結果 |
|------|-----------|------|
| AntV chart-visualization / infographic-creator | ❌ 送往 antv-studio.alipay.com | **淘汰** |
| QuickChart MCP | ❌ 送往 quickchart.io | **淘汰** |
| VisActor vchart-mcp-server | ❌ 預設走 hosted export service | **淘汰** |
| 其餘候選 | ✅ 本地渲染 | 進入評分 |

---

## 權重定義

| 維度 | 權重 | 理由 |
|------|------|------|
| **多格式覆蓋** | 30% | 四格式是核心需求，覆蓋不足即無法交付 |
| **學習曲線** | 20% | 需盡快進入產出狀態 |
| **可逆性** | 20% | 全新專案，避免早期鎖死 ⚠️ SOP 必含 |
| **社群／維護** | 20% | 定期報告需長期可用 |
| **成本** | 10% | 候選多為開源，差異小 |

---

## 候選與評分矩陣

| 維度（權重） | A. 官方 Skills 組合 | B. Quarto + Typst | C. 自建 Python Pipeline | D. Evidence (BI-as-code) |
|------------|:---:|:---:|:---:|:---:|
| 多格式覆蓋（30%） | **5** | 3 | **5** | 2 |
| 學習曲線（20%） | **5** | 2 | 2 | 3 |
| 可逆性（20%） | **5** | 4 | 3 | 3 |
| 社群／維護（20%） | 4 ⚠️ | 4 | **5** | 3 |
| 成本（10%） | **5** | **5** | 4 | **5** |
| **加權總分** | **4.80** | 3.40 | 3.90 | 2.90 |

### 評分依據

**A. 官方 Skills 組合**（[anthropics/skills](https://github.com/anthropics/skills) + [anthropics/knowledge-work-plugins](https://github.com/anthropics/knowledge-work-plugins)）
- 多格式 5：`build-dashboard` 出 HTML、`pptx`/`docx`/`xlsx` 出 Office，四格式全覆蓋
- 學習曲線 5：兩行 `claude plugin install`，純 markdown，零程式、零建置
- 可逆性 5：skill 是純文字檔，移除即完全還原；且底層用的就是 pptxgenjs／openpyxl，退回方案 C 是自然延伸而非重寫
- 社群 4（非 5）：⚠️ document-skills 標明「point-in-time snapshot，不再主動維護」且附免責聲明「僅供展示與教育用途」

**B. Quarto + Typst**
- 多格式 3：PDF／HTML 強，PPTX 僅能經 Reveal 轉出且品質受限，**Excel 完全不支援**
- 學習曲線 2：需學 Quarto YAML + Typst 模板語法
- 在「未選 PDF」前提下，最大優勢無法兌現

**C. 自建 Python Pipeline**（pandas + plotly + python-pptx + python-docx + openpyxl + Jinja2）
- 多格式 5、社群 5：全是成熟大套件
- 學習曲線 2：需自寫大量膠水碼，且要自行踩完 OOXML 的坑
- 可逆性 3：自建程式碼是沉沒成本

**D. Evidence**
- 多格式 2：HTML 強，**Office 三格式全無**，不符核心需求

---

## 決策

### 採用方案 A：官方 Skills 組合

**理由**：唯一能以近乎零建置成本同時覆蓋 HTML + PPT + Word + Excel 四格式，且全程本地渲染、不外送資料。

### 分層架構

```mermaid
flowchart TB
    subgraph L1["① 資料接入層（本地）"]
        A1["Excel / CSV<br/>pandas"]
        A2["資料庫<br/>sql-queries / write-query"]
        A3["API 串接<br/>自寫接取"]
        A4["文字內容<br/>markitdown"]
    end

    subgraph L2["② 圖表層（本地渲染，不外送）"]
        B1["data-visualization<br/>matplotlib / seaborn / plotly"]
        B2["validate-data<br/>產出前驗證"]
    end

    subgraph L3["③ 視覺一致層（黏合劑）"]
        C1["theme-factory<br/>10 套主題，跨格式統一"]
        C2["frontend-design<br/>反 AI 生成感原則"]
    end

    subgraph L4["④ 輸出層（四格式）"]
        D1["HTML 互動<br/>build-dashboard"]
        D2["PPT<br/>pptx skill"]
        D3["Word<br/>docx skill"]
        D4["Excel<br/>xlsx skill / pandas"]
    end

    L1 --> L2 --> L3 --> L4
```

### 關鍵設計：`theme-factory` 是跨格式視覺一致的黏合劑

[theme-factory](https://github.com/anthropics/skills/tree/main/skills/theme-factory) 的 description 明確涵蓋 `slides, docs, reportings, HTML landing pages`，提供 10 套配色＋字體配對，附 `theme-showcase.pdf` 供先視覺挑選。

**這是讓 HTML／PPT／Word 三種格式看起來像同一套報告的唯一低成本手段**——選定主題後，同一組 hex 與字體配對套用到所有輸出層。Apache 2.0 授權，可自由修改成公司品牌色。

### 層級細節

| 層 | 元件 | 授權 | 說明 |
|----|------|------|------|
| ① | `data` plugin 的 `sql-queries`、`write-query`、`explore-data`、`data-context-extractor` | Apache 2.0 | 多來源接入 |
| ① | [microsoft/markitdown](https://github.com/microsoft/markitdown) ★186k | MIT | 既有 Office／PDF 轉 Markdown |
| ② | `data-visualization`、`create-viz`、`validate-data` | Apache 2.0 | 本地 Python 產圖 |
| ③ | `theme-factory`、`frontend-design` | Apache 2.0 | 視覺一致與反 AI 感 |
| ④ | `build-dashboard` | Apache 2.0 | 自包含 HTML，無需 server |
| ④ | `pptx`、`docx`、`xlsx` | ⚠️ **Proprietary** | 見下方授權風險 |

---

## 🔴 授權風險與必要的安裝方式約束

`anthropics/skills` 的 `docx` / `pdf` / `pptx` / `xlsx` 四個 skill **不是開源**。其 `LICENSE.txt` 明文禁止：

> - Extract these materials from the Services or **retain copies of these materials outside the Services**
> - **Reproduce or copy** these materials
> - **Create derivative works** based on these materials
> - **Distribute, sublicense, or transfer** these materials to any third party

### 因此有兩條強制規定

| # | 規定 | 理由 |
|---|------|------|
| 1 | **必須經官方 plugin 管道安裝**，不得 fork、複製、或把 SKILL.md 內容抄進自己的 repo | 複製即踩到「reproduce」與「retain copies outside the Services」 |
| 2 | **不得推薦或採用 [tfriedel/claude-office-skills](https://github.com/tfriedel/claude-office-skills)** | 該 repo 複製了官方 skill 內容，同時踩到「copy」與「distribute」。且作者已於 2026-04-01 自行加註建議改用官方 repo |

對照之下，`knowledge-work-plugins` 與 `example-skills`（含 `theme-factory`、`frontend-design`、`build-dashboard`）為 **Apache 2.0**，可自由 fork、改造、納入公司內部模板。

**實務含意**：第 ①②③ 層與 HTML 輸出可完全客製化並納入版控；僅 Office 三格式輸出需依賴官方 plugin，不可客製化分發。

---

## 實作步驟

```bash
# 1. 加入兩個官方 marketplace
claude plugin marketplace add anthropics/knowledge-work-plugins
claude plugin marketplace add anthropics/skills

# 2. 安裝三個 plugin
claude plugin install data@knowledge-work-plugins        # 資料接入 + 本地圖表 + HTML 儀表板
claude plugin install example-skills@anthropic-agent-skills   # theme-factory + frontend-design
claude plugin install document-skills@anthropic-agent-skills  # pptx / docx / xlsx
```

安裝後可用：`/data:build-dashboard`、`/data:write-query`、`/data:analyze` 等 slash command，其餘 skill 自動觸發。

### 建議的首次驗證順序

1. 用 `theme-factory` 挑定一套主題 → 固化成專案的 `docs/theme.md`
2. 拿一份真實資料跑 `/data:build-dashboard` → 驗證 HTML 互動報表
3. 同一份資料 + 同一主題產出 PPT → 驗證跨格式視覺一致性
4. 確認三份產出看起來像同一套報告，再決定是否投資模板化

---

## 後果

### 正面

- 零建置成本，兩行指令即可開始產出
- 全程本地渲染，資料不外送，符合硬性要求
- 第 ①②③ 層為 Apache 2.0，可完全客製化並版控
- `data-visualization` 內建色盲友善調色盤與「**何時不該用某圖表**」負面規則（3D 圖表「Never」、餅圖限 <6 類、雙軸圖警告），直接提升報告的「有效性」而非只有美觀
- `frontend-design` 具體點名 AI 設計的 5 種破綻，可避開一眼被看穿的生成感
- `pptx` skill 內含生產級 gotchas（hex 不可帶 `#`、stacked bar 的 `dataLabelPosition` 用 `outEnd` 會**損毀檔案**、shadow offset 不可為負），這些坑自建要踩很久

### 負面

- Office 三格式依賴 Proprietary skill，且官方標明不再主動維護
- 該 skill 附免責聲明「僅供展示與教育用途」，商業關鍵路徑上需自行驗證
- `theme-factory` 僅 10 套預設主題，公司品牌色需自行擴充（Apache 2.0 允許）
- 不會產生可版控的報告原始碼（相對於 Quarto 的 `.qmd`）；若日後定期報告需要 diff 審查，需另行補模板層

### 刻意不採用

| 項目 | 理由 |
|------|------|
| [VoltAgent/awesome-design-md](https://github.com/voltagent/awesome-design-md) ★117k | 是**品牌網站**風格參考庫（Airbnb／Ferrari／Linear 等），資料密集型報告用不上。`theme-factory` 更直接命中 |
| `canvas-design` skill | 定位是海報／藝術品（明文「90% 視覺、10% 文字」），與報告所需的資訊密度相衝突 |
| Figma MCP / Onlook / tweakcn | 解決的是「設計稿 → 程式碼」，本專案無設計稿來源 |
| Typst / Quarto | 見背景發現 1 |

> Ponytail 階梯檢查：本方案停在**階梯 4（已安裝依賴）**——不自寫渲染層、不自建模板引擎，直接使用官方已封裝的 skill。
> `ponytail: dep: anthropics 官方 skills | upgrade if: document-skills 下架或授權變更，改用方案 C（pptxgenjs / python-pptx / openpyxl 自建）`

---

## 可逆性

| 項目 | 評估 |
|------|------|
| **撤換成本** | **低** |
| **理由** | 所有元件皆為 plugin／markdown，`claude plugin uninstall` 即完全移除，無 schema 遷移、無資料鎖定、無建置產物 |
| **退路明確性** | 高。document-skills 底層即 pptxgenjs／openpyxl，退至方案 C 是延伸而非重寫 |

### 重新評估觸發條件

1. `document-skills` 下架、授權變更，或出現實際商業使用限制 → 轉方案 C
2. 定期報告開始需要 **diff 審查／CI 重建** → 補 Quarto 或 Jinja2 模板層（方案 B 部分回收）
3. 報告需要 PDF 交付 → 重新評估 Typst（方案 B 的優勢屆時才會兌現）
4. `theme-factory` 10 套主題無法滿足品牌需求 → fork 客製（Apache 2.0 允許）

---

## 實作驗證紀錄（2026-09-22）

已依「建議的首次驗證順序」跑完第 1–3 步，資料為本次調研的真實數據。產出檔案位於**另一個 repo**（`<專案目錄>/視覺化驗證專案`，本次選型的實作驗證場）：

```
<專案目錄>/視覺化驗證專案/
├── report/技術選型報告_2026-09-22.html    互動報表
├── report/技術選型報告_2026-09-22.pptx    簡報（6 頁）
└── scripts/build-deck.js                  PPT 生成腳本（含 4 個缺陷的修正與註解）
```

實作規範已萃取為全域 skill：[skills/document-generation](../../skills/document-generation/SKILL.md)。

### 結論：跨格式視覺一致性成立

兩份產出共用同一組 hex 值與版面邏輯，修正下列缺陷後視覺一致。**第 3 步驗收通過。**

### 🔴 視覺 QA 抓到 4 個 schema 驗證抓不到的缺陷

`validate.py` 四次執行全部回報 `All validations PASSED`，但實際渲染後才發現以下問題。**這證明 schema 驗證不能取代視覺 QA。**

| # | 缺陷 | 成因 | 修正 |
|---|------|------|------|
| 1 | **資料標籤扭曲**：4.80 顯示為 `5`、3.90 顯示為 `4` | pptxgenjs 預設數字格式四捨五入到整數 | 明確指定 `dataLabelFormatCode: "0.00"` |
| 2 | 長條圖順序反轉，最優方案 A 排在最底 | `barDir: "bar"` 由下往上排列 | 反轉輸入陣列順序 |
| 3 | 表格最右欄「覆蓋」被切掉 | `colW` 總和 13.83" > 可用寬度 11.83"，pptxgenjs 不會自動縮放 | 重配欄寬並加 `console.assert` 防回歸 |
| 4 | 分隔線在 HTML 是 1px 淺灰，在 PPT 變深色粗線 | 用高度 0.012" 的填充矩形畫線，渲染端會加粗加深 | 改用原生 `ShapeType.line` + `line.width: 1` |

缺陷 1 最嚴重——它不會讓檔案損毀，也不會被任何自動檢查攔截，但**直接扭曲了報告要傳達的數據**。

### ⚠️ 字體：PingFang TC 不可用於產製管線

| 項目 | 結果 |
|------|------|
| `theme-factory` 十套主題的字體配對 | 全為 `DejaVu Sans Bold / DejaVu Sans`，**英文導向，中文報告必須自行替換** |
| PingFang TC | fontconfig 解析不到，LibreOffice 轉檔時中文整段渲染為空白方框 |
| **Heiti TC** | ✅ 採用。macOS 內建正體中文黑體，`fc-match` 正確解析至 `STHeiti Medium.ttc` |

PPT 格式只能儲存單一字體名，無 fallback 清單可用。跨平台交付（Windows）仍會 fallback，需另行評估。

### 環境相依性

| 項目 | 要求 | 本機狀況 |
|------|------|---------|
| `validate.py` | Python **3.10+**（使用 `match` 語法）+ `defusedxml` | 系統 Python 為 3.9.6，另建 `.venv`（3.12） |
| 視覺 QA | LibreOffice（`soffice`） | 已安裝 26.8.0.3 |
| LibreOffice 中文渲染 | — | ⚠️ 即使 `fc-cache -f` 重建後仍顯示方框；**版面結構驗證有效，字體驗證需改用 `qlmanage`（macOS 原生）** |

### 驗證方法組合

單一工具無法完成驗證，需三者並用：

| 工具 | 驗證對象 | 侷限 |
|------|---------|------|
| `validate.py` | OOXML schema、關聯、圖表結構 | 抓不到任何視覺問題 |
| LibreOffice → PDF → PNG | 版面結構、溢出、重疊、圖表數值 | 中文顯示為方框 |
| `qlmanage`（macOS 原生） | 中文字體實際渲染 | 僅輸出第一頁 |
| python-pptx 邊界檢查 | 元素是否超出畫布（6 頁 93 元素，溢出 0） | 抓不到表格內部欄寬溢出 |

> 注意：python-pptx 邊界檢查**未能**攔截缺陷 3——表格 shape 本身在邊界內，溢出發生在表格內部欄寬總和。自動檢查有盲區。

---

## 附錄：候選專案實測數據（2026-09-22）

| 專案 | ★ | 最近推送 | 授權 | 採用 |
|------|---|---------|------|:---:|
| [anthropics/skills](https://github.com/anthropics/skills) | 177,446 | 2026-09-10 | 混合 | ✅ |
| [anthropics/knowledge-work-plugins](https://github.com/anthropics/knowledge-work-plugins) | 25,335 | — | Apache 2.0 | ✅ |
| [microsoft/markitdown](https://github.com/microsoft/markitdown) | 186,150 | 2026-09-21 | MIT | ✅ 選配 |
| [voltagent/awesome-design-md](https://github.com/voltagent/awesome-design-md) | 117,039 | 2026-09-21 | — | ❌ |
| [docling-project/docling](https://github.com/docling-project/docling) | 67,520 | 2026-09-21 | MIT | ⏸ 備用 |
| [typst/typst](https://github.com/typst/typst) | 56,166 | 2026-09-18 | Apache 2.0 | ❌ |
| [microsoft/data-formulator](https://github.com/microsoft/data-formulator) | 17,270 | 2026-09-21 | MIT | ⏸ 備用 |
| [evidence-dev/evidence](https://github.com/evidence-dev/evidence) | 6,950 | 2026-09-18 | MIT | ❌ |
| [quarto-dev/quarto-cli](https://github.com/quarto-dev/quarto-cli) | 6,012 | 2026-09-21 | MIT | ❌ |
| [antvis/mcp-server-chart](https://github.com/antvis/mcp-server-chart) | 4,377 | 2026-08-27 | MIT | ❌ 門檻淘汰 |
| [antvis/chart-visualization-skills](https://github.com/antvis/chart-visualization-skills) | 496 | 2026-09-21 | — | ❌ 門檻淘汰 |
| [tfriedel/claude-office-skills](https://github.com/tfriedel/claude-office-skills) | 830 | 2026-04-01 | ⚠️ 授權疑慮 | ❌ |
| [microsoft/lida](https://github.com/microsoft/lida) | 3,280 | **2024-08-08** | MIT | ❌ 已停更 |
