---
name: prompting-template
description: 依 10 個結構化 Prompt 組成面向，引導使用者組裝可維護的高效 Prompt 範本
metadata:
  version: 1.0.0
  last_reviewed: 2026-12-23
---

> 來源：參考自 Anthropic「Prompting 101」課程，內容為作者自行改寫；詳見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

# 結構化 Prompt 範本建構指引

提供 10 個核心面向的配置原則與可直接套用的模板，協助從零組裝結構清晰、易於迭代維護的 Prompt。

---

## 10 個組成面向與建議位置

| # | 面向 | 負責內容 | 建議位置 |
|---|------|---------|---------|
| 1 | **Task Context** | 角色定位、領域與任務目標 | System Prompt（或 User Prompt 開頭） |
| 2 | **Tone Context** | 回覆口吻與不確定時的保守規則 | System Prompt |
| 3 | **Background Detail** | 跨次呼叫不變的規則、名詞與欄位定義 | System Prompt（利於快取） |
| 4 | **Content** | 本次待處理的動態輸入（文字、紀錄、附件） | User Prompt |
| 5 | **Detailed Instructions** | 有先後順序的處理與核對步驟 | User Prompt（或固定流程放 System Prompt） |
| 6 | **Examples** | 針對邊界案例的輸入輸出示範 | System Prompt |
| 7 | **Reminders** | 防止臆測與重申底線規則 | User Prompt 末尾 |
| 8 | **Output Formatting** | 固定輸出結構、欄位與值域規範 | User Prompt 末尾 |
| 9 | **Prefilled Responses** | API 層級預填回覆開頭以鎖定格式 | API 請求參數（選用） |
| 10 | **Extended Thinking** | 開發調校期透過思考紀錄反查規則缺口 | 開發與測試階段（選用） |

---

## 通用結構模板

```xml
<system_prompt>
  <!-- 1. Task Context：角色與目標 -->
  你是 [專業角色]，負責針對 [輸入對象] 完成 [具體任務與目標]。

  <!-- 2. Tone Context：語氣與保守原則 -->
  回覆請以提供的資料為依據，維持客觀精準。若資訊不足以判定，直接標註「資訊不足」，不自行臆測。

  <!-- 3. Background Detail：靜態規則與結構定義 -->
  <background>
    - 領域定義：[固定不變的業務規則或術語]
    - 輸入欄位：[欄位名稱、型別與常見缺漏說明]
    - 判定標準：[分類或評分依據]
  </background>

  <!-- 6. Examples：關鍵邊界案例（Few-shot） -->
  <examples>
    <example>
      <input>
        [容易誤判的邊界輸入]
      </input>
      <output>
        [符合規範的標準輸出]
      </output>
    </example>
  </examples>
</system_prompt>

<user_prompt>
  <!-- 4. Content：本次動態輸入 -->
  <input_data>
    [貼入本次待處理的資料]
  </input_data>

  <!-- 5. Detailed Instructions：分步驟指令 -->
  <instructions>
    1. 先整理 <input_data> 中的關鍵欄位與事實。
    2. 對照 <background> 規則檢查是否有衝突或資料缺漏。
    3. 綜合上述檢查結果產出最終判定。
  </instructions>

  <!-- 7. Reminders：防呆提醒 -->
  <reminders>
    - 禁止捏造輸入資料中未提及的細節
    - 每項結論須附上對應的資料依據
    - [其他不可違反的底線規則]
  </reminders>

  <!-- 8. Output Formatting：輸出格式規範 -->
  <output_format>
    請將最終結果包覆於 <result> 標籤中，使用 [JSON / Markdown 表格 / 指定格式]，包含欄位：[欄位清單]。
  </output_format>
</user_prompt>
```

> 若使用 API 且需鎖定嚴格格式，可在回應前綴預填（Prefilled Responses）如 `<result>\n{` 以減少多餘開場白。

---

## 設計原則

### 1. 動靜分離
- **System Prompt** 放穩定不變的規則、定義與範例，方便快取與版本控管。
- **User Prompt** 放每次變動的資料與當次任務指示，避免每次重傳大量靜態內容。

### 2. 步驟順序
先要求模型擷取與核對客觀欄位，再進行交叉比對與綜合判斷（例如先讀結構化欄位，再對照補充說明或附件），可顯著降低先入為主的誤判。

### 3. 明確標籤隔離
用 XML 標籤把指令、背景、動態資料與範例分開，能減少長輸入中的指代混淆，也降低動態內容被誤當成指令的風險。

---

## 依任務類型的配置重點

開始套用範本前，先確認任務類型並加強對應區塊：

- [ ] **分類／分流任務** → 強化 Task Context、判定標準（Background Detail）與 Reminders
- [ ] **資訊抽取任務** → 強化欄位定義（Background Detail）、Output Formatting 與缺值處理規則
- [ ] **內容生成任務** → 強化 Tone Context、Examples（風格示範）與輸出結構
- [ ] **多資料來源分析任務** → 強化 Detailed Instructions 的先後檢核順序

---

## 迭代優化循環

```text
初版範本 → 實測代表性樣本 → 蒐集失敗／偏移案例 → 補規則或邊界範例回 System Prompt → 重測
   ↑                                                                                   │
   └───────────────────────────────────────────────────────────────────────────────────┘
```

每次測試發現的異常輸出，都應轉化為明確規則或範例寫回範本，並保留為後續回歸測試案例。
