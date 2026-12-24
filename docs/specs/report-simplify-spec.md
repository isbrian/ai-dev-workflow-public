---
type: spec
name: report-simplify-spec
version: 1.0.0
established: 2026-08-24（T-080）
status: stable
replaces: 4 種報告無差別使用（SESSION / PROGRESS / task / eval）
---

# 報告層次簡化規格（report-simplify-spec）v1.0.0

> **目的**：解決「4 種報告決策疲勞」問題，明確各報告類型的觸發時機與內容差異。
> **適用範圍**：原始私有 repo（其他專案可參考但不強制）
> **取代**：原「任何階段都產 phase-report + SESSION_REPORT + 多份 task-report」的無差別策略

---

## 一、現況問題

| 問題 | 證據 |
|------|------|
| 4 種報告類型並行（SESSION / PROGRESS / task / eval）| 已有 7 份 phase-report + 1 份 SESSION_REPORT + 56 份 task-report |
| 同階段有時 4 種齊發 | 例如 2026-08-23 凌晨階段：phase-report + SESSION_REPORT + 3 份 task-report + 1 份 SESSION_REPORT = 5 份 |
| 使用者必須讀 4 份才知道完整進度 | 報告 ≠ 行動，累積變成 noise |
| 重要決策被埋沒 | 閱讀成本高 → 訊息密度低 |

---

## 二、新規則：3 層級 + 1 觸發式

### 2-1 三層級定義

| 層級 | 產出位置 | 粒度 | 觸發時機 | 內容核心 |
|------|---------|------|---------|---------|
| **task-report** | `reports/tasks/T-XXX_*.md` | Task-level（每任務 1 份）| 派工單每張工單完成時 | 動作、修改、驗收、自我評估 |
| **phase-report** | `reports/phases/PROGRESS_REPORT_*.md` | Phase-level（每月 1 份）| 月底彙整（或累計 ≥ 10 張工單）| 工單彙總、版本對標、技術變更、累計狀態 |
| **session-report** | `reports/tasks/SESSION_REPORT_*.md` | Session-level（每 session 1 份）| **僅在有重要反思時產出** | 踩雷教訓、session 內外判斷、未來建議 |

### 2-2 三層級的觸發矩陣

| 條件 | task-report | phase-report | session-report |
|------|-------------|--------------|----------------|
| 任何工單完成 | ✅ 必產 | — | — |
| 月底 / 累計 ≥ 10 工單 | — | ✅ 必產 | — |
| 重大踩雷（≥ 3 個 bug）| — | — | 🟡 建議產出 |
| 使用者明確反思指示 | — | — | ✅ 必產 |
| 跨 session 複雜交接 | — | — | ✅ 必產 |
| 規則 / 規格變更 | — | ✅ 必產 | — |

### 2-3 「重要反思」判定標準

session-report **只在**以下任一條件成立時產出：

1. **踩雷 ≥ 3 個**：本次 session 出現 3 個或以上 bug / 違規 / 教訓
2. **規則變更**：本次 session 改了 dispatch / hook / verify 規格
3. **跨 session 交接**：本次 session 觸發 context-overrun 需 handoff
4. **使用者明確指示**：使用者明確說「產 session-report」

不符合上述條件 → 只產 task-report 即可，不需 session-report。

---

## 三、報告內容標準化

### 3-1 task-report 必含段落

```markdown
## 一、執行摘要（1-2 句）
## 二、修改檔案清單
## 三、驗收結果（verify_method + verify_status）
## 四、踩雷與反思（optional，建議含 1-3 條）
## 五、相關連結
```

- 篇幅：3-7 KB
- 不需 frontmatter `type: phase-report`，直接 markdown 即可（除非自動解析需要）

### 3-2 phase-report 必含段落

```markdown
## 一、本次階段完成目標
## 二、本次修改檔案清單
## 三、框架版本對照（技術對標）
## 四、技術變更摘要
## 五、效能 / 風險評估
## 五之二、任務執行彙總（搭配 dispatch-task-execution 使用）
## 六、TODOs（建議下個月底前處理）
## 七、相關文件
```

- 篇幅：6-12 KB
- frontmatter 必含 `type: phase-report` + `generated_at` + `covers_period`

### 3-3 session-report 必含段落

```markdown
## 一、Session 性質與持續時間
## 二、修改與更新清單
## 三、踩雷紀錄（重點！3-5 條 + 教訓）
## 四、未來建議（給下次 session 或他人）
## 五、Session 反思（做得好的 / 可改進的 / 使用者指示）
## 六、累計狀態
## 七、Session 結束聲明
```

- 篇幅：5-10 KB
- frontmatter 必含 `type: session-report` + `session_id` + `period`

### 3-4 task-report 內化「本次任務踩雷」

**新規則**：task-report 的「四、踩雷與反思」可作為 session-report 的素材來源。

- session-report 不需重新整理踩雷，只需：
  - 引用多份 task-report 的踩雷段落
  - 補上「跨任務共通模式」分析
  - 加上「教訓」總結

---

## 四、報告生命週期

```mermaid
flowchart LR
    A[工單完成] -->|必產| B[task-report]
    B --> C{月底 or 累計 ≥ 10?}
    C -->|是| D[phase-report roll up]
    C -->|否| A
    D --> E{重要反思?}
    E -->|是| F[session-report]
    E -->|否| G[結束]
    F --> G
```

---

## 五、遷移策略

### 5-1 既有報告處理

| 類型 | 既有數量 | 處理方式 |
|------|---------|---------|
| task-report | 56 份 | 保留，補上「四、踩雷與反思」段落（若缺）|
| phase-report | 7 份 | 保留，不重寫 |
| session-report | 1 份 | 保留（2026-08-23 那份為合理產出，因有重大踩雷）|

### 5-2 從 2026-08-24 起套用新規則

- 2026-08-24 ~ 2026-08-31（週期 1）：觀察 1 週，確認新規則不影響 dispatch 流程
- 2026-08-31 後：正式套用，dispatch skill 觸發時依此 spec 選擇報告類型

### 5-3 dispatch skill 整合

- **T-084（dispatch v1.4.0）** 將整合此 spec：dispatch 觸發時自動依矩陣決定產出哪些報告
- 預期減少 ~50% 報告產出量

---

## 六、與其他規格的關係

| 規格 | 關係 |
|------|------|
| [verify-spec.md](verify-spec.md) | task-report 的驗收段落依此 spec 撰寫 |
| `CLAUDE.md`（原始私有 repo，僅存於私有 repo） | 本專案覆寫規則的延伸 |
| dispatch-task-execution v1.3.3 → v1.4.0 | 整合此 spec 的觸發矩陣 |

---

## 七、升級路徑

### v1.1.0（觀察 1 個月後）

- 依實際使用狀況調整觸發矩陣
- 加入「報告品質自我評估」段落

### v2.0.0（半年後）

- 若 dispatch v1.4.0 整合完成且穩定
- 考慮 AI 自動彙整 phase-report

---

**最後更新**: 2026-08-24（T-080 建立）
**下次審視**: 2026-09-24（1 個月後）
