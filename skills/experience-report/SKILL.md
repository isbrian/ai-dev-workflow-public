---
name: experience-report
description: 把一段工作的「做法、踩雷、注意事項、特別提醒」沉澱成經驗報告，同時產出 Markdown 與零外連的自包含 HTML。觸發詞：「產出報告」「製作報告」「做成報告」「踩雷紀錄」「經驗報告」。分界：要「進度到哪、完成了什麼」用 create-report；要「怎麼做的、踩了什麼、下次注意什麼」用本 skill。
user-invocable: true
metadata:
  version: 1.0.0
  last_reviewed: 2026-09-23
  origin: 2026-09-23 diagram-design 導入，使用者要求把踩雷與提醒固化成可複用流程
---

# 經驗報告

把一段工作的**過程知識**沉澱下來——不是「做完了什麼」，而是「怎麼做的、踩了什麼坑、下次要注意什麼」。

過程都用**繁體中文**溝通。
**開場宣告**：「我用 experience-report skill 產出經驗報告。」

---

## 與其他 skill 的分界

| Skill | 回答的問題 | 時效 |
|-------|-----------|------|
| `dispatch-task-execution` | 這個**任務**做完了嗎 | 隨任務結束 |
| `create-report` | 這個**階段**進度到哪、版本落後嗎 | 隨階段結束作廢 |
| **`experience-report`**（本 skill） | **怎麼做的、踩了什麼、下次注意什麼** | **知識長期有效** |
| `document-generation` | 怎麼產出 PPTX/DOCX/互動儀表板 | — |
| `document-output-standards` | Markdown 該怎麼寫 | — |

**關鍵差異**：進度報告在下一個階段開始時就沒人看了；經驗報告是**半年後接手的人唯一救得回來的東西**。

### 觸發詞撞號時怎麼判

「產出報告」「製作報告」很籠統，可能兩邊都指。判準：

| 使用者想要的 | 走哪個 |
|---|---|
| 「這個月做了什麼」「彙整一下進度」「進度報告」 | `create-report` |
| 「把這次的做法、踩雷、建議做成報告」「經驗報告」「踩雷紀錄」 | **本 skill** |
| 說不清楚 | 問一句：「要的是進度彙整，還是過程經驗與踩雷紀錄？」 |

兩者**可並存**——同一段工作出一份進度報告 + 一份經驗報告，彼此互相連結，不重複內容。

---

## 什麼時候該產出

| 時機 | 為什麼 |
|------|--------|
| 導入新工具／新依賴之後 | 踩雷成本最高的時刻，不記下來下次原價再踩一次 |
| 一段密集的除錯結束 | 過程中的死路與假線索，只有當下記得 |
| 做了架構層決策之後 | 補 ADR 記「決定了什麼」，本報告記「過程中差點做錯什麼」 |
| 使用者說「把這次的做法做成報告」 | 直接觸發 |

**不該產出的時機**：例行的小修小補、沒有非顯而易見結論的工作。寫一份沒有踩雷可記的經驗報告，只是增加雜訊。

---

## SOP

### Step 1：盤點素材

不要憑記憶寫。先把這段工作的實際痕跡撈出來：

```bash
# 這段期間的 commit（需要精確 ref 狀態時用 rtk proxy）
rtk proxy git log --oneline --since="<起始日>" 2>&1

# 既有的 task-level / phase-level 報告
ls -la ./report/ 2>/dev/null

# 未 commit 的變更
rtk proxy git status -sb 2>&1
```

同時回顧本次對話中：**失敗的指令、被推翻的假設、使用者的糾正**。這三者是踩雷紀錄的主要來源。

### Step 2：決定報告涵蓋範圍與存放位置

| 情境 | 位置 |
|------|------|
| 有 `./report/` 目錄 | `./report/` |
| 有 `openspec/` 無 `report/` | `openspec/` |
| 都沒有 | 專案根目錄 |

**不要寫進 `.claude/`**——該目錄會被其他 Claude Code 行程當成自己的狀態目錄清理，檔案會從磁碟消失（git 歷史不受影響，但這是意外，不該依賴）。

### Step 3：寫 Markdown

檔名：`EXPERIENCE_REPORT_{YYYY-MM-DD_HHmm}.md`

frontmatter（強制）：

```yaml
---
type: experience-report
generated_at: 2026-09-23_2245
covers_period: 2026-09-23 04:11 ~ 2026-09-23 22:45
subject: diagram-design 導入全區
source_reports: 9          # 參考了幾份既有報告，無則 0
pitfall_count: 20          # 踩雷總數，逼自己數清楚
---
```

必備章節見下方「報告結構」。

### Step 4：產出 HTML

```bash
~/.claude/skills/experience-report/scripts/md2html.sh <報告>.md
```

輸出與輸入同目錄、同檔名、副檔名換成 `.html`。腳本會：

1. **前置擋下遠端圖片** —— `--embed-resources` 會在產檔時真的去下載，等事後才檢查就遲了
2. pandoc 轉檔，內嵌樣式成單一檔案
3. **事後驗證零外連**（fail-closed），檢查前先剝掉 `<pre>`／`<code>`，避免正文討論 `@import` 時誤報

退出碼 0 才算成功。非 0 時檔案會保留供檢查，**不要當成功處理**。

### Step 5：用眼睛看

開 HTML 確認表格沒爆版、中文沒裁切。**轉檔成功不等於排版正確**——這是本 skill 記錄的第一條教訓。

---

## 報告結構

### 必備章節

| # | 章節 | 內容 | 可省略？ |
|---|------|------|---------|
| 1 | **先看這個** | 3 條最重要的結論，放最前面 | ❌ |
| 2 | 做了什麼 | 時間軸、最終落點、commit 清單 | ❌ |
| 3 | 關鍵決策與理由 | 為什麼這樣選，以及**不這樣會怎樣** | ❌ |
| 4 | **踩雷：判斷失誤** | 自己判斷錯的，依嚴重度排序 | ❌ |
| 5 | **踩雷：工具與環境** | 工具的盲區、假陰性、設計約束 | ❌ |
| 6 | **特別提醒** | 用這套之前必須知道的事 | ❌ |
| 7 | 持續性風險與技術債 | 沒解決、且會一直在的 | ⭕ 無則省略 |
| 8 | 待辦 | 分高／中／低優先級 | ⭕ |
| 9 | **可複用的判準** | 抽離出**不限於本次主題**的通則 | ❌ |
| 10 | 相關文件 | 連結表 | ⭕ |
| 11 | 核心摘要 | 純文字區塊，供下次對話直接複製 | ❌ |

### 🔴 第 4 節是這份報告存在的理由

**必須包含自己的判斷失誤，不能只寫工具的問題。**

只記「工具有坑」的報告是在卸責，而且沒有用——下次換個工具照樣踩。真正會重複發生的是**思考方式的錯誤**：憑片段下結論、只測 happy path、把「搬完」當成「做完」。

每一條的格式：

```markdown
### 🔴 4-1 <一句話講清楚失誤是什麼>

**症狀**：當時看到什麼、做了什麼判斷。
**真相**：實際是什麼。
**根因**：為什麼會這樣想。
**教訓**：下次遇到同類情境的判準（要能脫離本次主題也成立）。
```

嚴重度標記：🔴 架構／方向層級　🟡 執行層級　🟢 操作層級

### 第 9 節：可複用的判準

把第 4、5 節的教訓抽成**不提本次主題也讀得懂**的一句話，做成表格。這是整份報告最可能被別的專案引用的部分。

範例（出自本 skill 的起源報告）：

| 判準 | 用在哪 |
|------|--------|
| 換一台全新機器跑 bootstrap，這東西會自己長出來嗎？ | 判斷「納入體系」是否真的完成 |
| 自動檢查全過 ≠ 對的 | 任何有視覺／語意產出的工作 |
| 空的輸出檔 ≠ 沒在執行 | 判斷背景任務狀態 |

---

## 寫作約束

### 不要 Mermaid

pandoc 沒有 mermaid filter，Mermaid 區塊在 HTML 裡會變成一坨程式碼。

經驗報告的內容天然是表格式的（對照、清單、判準），**用表格就夠**。真的需要流程圖時，先確認這份報告是否需要 HTML 版；只要 Markdown 就不受此限。

`ponytail: yagni: 不裝 mermaid-filter | upgrade if: 經驗報告真的需要流程圖且必須有 HTML 版`

### 不要遠端資源

圖片一律下載到本機、用相對路徑。理由見 [ADR-0001](../../docs/adr/0001-ai-report-generation-stack.md) 的資料外送硬性門檻——報告可能寄給客戶，開啟時的 IP 與 User-Agent 不該送給第三方。

### 避開 AI 生成感

沿用 `document-generation` 的清單：不要暖奶油底 `#F4F1EA` + 陶土橘 `#D97757`、不要統一圓角的卡片堆疊、不要全大寫 eyebrow 標籤、不要每段都 fade-in。

**結構性元素要用來編碼資訊**：🔴🟡🟢 標嚴重度是資訊，不是裝飾。

---

## Self Contract

> 規範來源：[REFERENCE §9 Skill 契約](../REFERENCE.md#9-skill-契約)。

### Input Contract

| 參數 | 型別 | 預設 | 必填 | 說明 |
|------|------|------|------|------|
| `subject` | string | 自動推斷 | 否 | 報告主題（如「diagram-design 導入」）|
| `covers_period` | string | `auto` | 否 | 涵蓋期間，`auto` 由 git log 推算 |
| `output_dir` | path | 自動偵測 | 否 | 見 Step 2 的位置決策表 |
| `emit_html` | bool | `true` | 否 | 是否同時產出 HTML |
| `source_reports` | path[] | `./report/*` | 否 | 要參考的既有報告 |

### Output Contract

| 產出 | 類型 | 強制性 |
|------|------|--------|
| `{output_dir}/EXPERIENCE_REPORT_{YYYY-MM-DD_HHmm}.md` | `experience-report` | 必要 |
| `{output_dir}/EXPERIENCE_REPORT_{YYYY-MM-DD_HHmm}.html` | `experience-report` | `emit_html: true` 時必要 |

### State Mutation

| 動作 | 說明 |
|------|------|
| 新增報告檔（md + html） | 唯一的寫入動作 |
| 不修改任何既有檔案 | 包含不動派工單、不動程式碼 |

### Execution Constraints

| 欄位 | 值 | 理由 |
|------|-----|------|
| `readonly` | `true` | 只讀 git 歷史與既有報告，僅新增獨立檔案 |
| `is_background` | `false` | 踩雷紀錄依賴**當次對話**的失敗與糾正，換 session 就撈不到了 |
| `model` | `inherit` | 「哪些是判斷失誤、教訓是什麼」是推理任務，降級會退化成流水帳 |

### Handoff Status

| 值 | 觸發條件 |
|----|---------|
| `ok` | md 寫入成功，且（若啟用）`md2html.sh` 退出碼 0 |
| `partial` | md 成功但 HTML 轉檔失敗（缺 pandoc 等）|
| `failed` | md 寫入失敗 |

### Failure Modes

| 等級 | 情境 | 處置 |
|------|------|------|
| **F2 步驟失敗** | 磁碟寫入失敗、權限錯誤 | `failed` |
| **F3 部分失敗** | 找不到 pandoc | 只出 md，警告提示 `brew install pandoc` → `partial` |
| **F3 部分失敗** | 零外連驗證不通過 | 保留檔案、**不刪**，報告位置供人工檢查 → `partial` |
| **F5 契約不符** | 這段工作沒有可記的踩雷 | 不產出空殼報告，直接說明「本次無非顯而易見的結論」 |

### Example Invocation

```yaml
請執行 `experience-report` skill，傳入以下 inputs：
subject: diagram-design 導入全區
covers_period: auto
emit_html: true
```

---

## 產出檢查清單

- [ ] frontmatter 五個欄位齊全（`type` / `generated_at` / `covers_period` / `subject` / `pitfall_count`）
- [ ] 第 1 節「先看這個」不超過 3 條，且每條都能獨立成立
- [ ] **第 4 節有自己的判斷失誤**，不是只有工具的問題
- [ ] 每條踩雷都有「教訓」，且教訓脫離本次主題仍成立
- [ ] 第 9 節「可複用的判準」已抽出
- [ ] 第 11 節核心摘要是純文字，可直接複製到下次對話
- [ ] 沒有 Mermaid 區塊（若需 HTML）
- [ ] 沒有遠端圖片
- [ ] `md2html.sh` 退出碼為 0
- [ ] **已開啟 HTML 用眼睛確認排版**
