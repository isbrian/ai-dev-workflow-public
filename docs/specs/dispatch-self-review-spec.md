# Dispatch 自我審查規格（T-094）

> **版本**：v1.0.0（2026-08-24）
> **狀態**：Phase 1 SOP 文字已整合進 dispatch SKILL.md；Phase 2 自動觸發 hook 待後續工單
> **對應工單**：T-094（`todo/todo.md`，僅存於私有 repo）

## 1. 目標

dispatch-task-execution SOP 進入成熟期（93/93 派工單完成）後，補上「dispatch 完工後自動品質把關」的最後一道關卡——避免 AI 自覺 `✅ 完成` 但程式碼品質不佳的問題。

## 2. SOP（已整合至 dispatch SKILL.md）

> 引用 [skills/dispatch-task-execution/SKILL.md](../../skills/dispatch-task-execution/SKILL.md)「自我審查」章節

### 2-1 觸發時機

**所有任務狀態變為 `✅ 完成`** 之後（dispatch 完工時）。

### 2-2 5 步 SOP

| 步驟 | 動作 | 失敗處置 |
|------|------|---------|
| 1 | **收集 commits** — `git log --oneline -N` 收集本次 dispatch 對應的 N 個 task commit | 無 commits → 跳過審查 |
| 2 | **跑 code-review** — 對每個 commit 執行 `code-review` skill（target_sha=commit, base_sha=commit~1）| 見 verdict 處理 |
| 3 | **彙整 verdict** — 任一 `fail` → 整體 `fail`；全 `warn` → `warn`；全 `pass` → `pass` | |
| 4 | **產出報告** — `.claude/reviews/{dispatch_completed_at}_dispatch-{N}.md` | |
| 5 | **依 verdict 處置**：`pass` → 完成 / `warn` → 完成 + warning 標記 / `fail` → 標記 `⏸️ 暫停（self-review fail）` 等待人工 | |

### 2-3 核心鐵律

**dispatch 完成所有任務 ≠ 工作完成**；必須 self-review verdict 為 pass/warn 才算完成。

## 3. 與收尾驗證（T-089）的差異

| 面向 | 收尾驗證（T-089）| 自我審查（T-094）|
|------|------------------|------------------|
| **層級** | 任務層級 | dispatch 層級 |
| **時機** | 每個任務完成前 | 所有任務完成後 |
| **執行者** | AI 自跑 5 步 SOP | code-review skill / agent |
| **產出** | （無獨立報告，併入 task-report）| `.claude/reviews/{timestamp}_{sha}.md` |
| **失敗處置** | 修正後重試 | 標記 `⏸️ 暫停` 等待人工 |

**兩者互補**：
- 收尾驗證：把關每個任務的「自身驗證」
- 自我審查：把關 dispatch 整體的「品質水位」

## 4. 驗證結果（T-094 Phase 1 demo）

| 項目 | 結果 |
|------|------|
| SOP 文字整合 | ✅ dispatch SKILL.md 行 888-907 |
| demo review | ✅ `.claude/reviews/2026-08-24_1630_32380b5.md`（verdict=pass）|
| 涵蓋率 | ✅ T-090 commit (32380b5) 完整審查 |

## 5. Phase 2（不在本次範圍）

**候選實作**：寫 hook script 自動觸發 self-review

**評估考量**：
- 優點：完全自動化，AI 無需記得手動跑
- 缺點：寫成本高（需整合到 session-end hook 或顯式 dispatch 命令）
- 現狀：Phase 1 SOP 文字已可手動執行（已驗證可行）
- 結論：**YAGNI**，待實際需求出現再開工單

**觸發時機候選**（未來評估）：
- session-end hook
- 顯式 `dispatch-review` 命令
- 整合到 pr-merge workflow（code-review skill 自帶此概念）

## 6. 參考文件

| 文件 | 說明 |
|------|------|
| [skills/dispatch-task-execution/SKILL.md](../../skills/dispatch-task-execution/SKILL.md) | SOP 文字整合處 |
| [skills/code-review/SKILL.md](../../skills/code-review/SKILL.md) | 觸發的 skill |
| `.claude/reviews/2026-08-24_1630_32380b5.md`（僅存於私有 repo） | Phase 1 demo review 報告 |
| `todo/spec/T-094-dispatcher-self-review.md`（僅存於私有 repo） | T-094 規格書 |
| `report/T-094_dispatcher-self-review_*.md`（僅存於私有 repo） | T-094 task-report（執行時產出）|

---

**最後更新**：2026-08-24（T-094 Phase 1 完工）