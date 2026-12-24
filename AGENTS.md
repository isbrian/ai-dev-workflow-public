# ai-dev-workflow 專案內部規則

此檔案是給在**這個 repo 本身**工作的 Codex 用的內部規則，與 [rules/CLAUDE.md](rules/CLAUDE.md)（匯出給下游專案的全域規則實體內容）用途不同，不要混淆。

本檔與 [CLAUDE.md](CLAUDE.md) 是同一套規則的兩個工具版本（Claude Code／Codex），內容需同步維護；兩者都只是本 repo 的內部規則，不是下游專案的全域規則。

## 分支策略

- **`main`**：只由維護者本人手動處理（merge / push）。Codex 不主動 push 或 merge 到 `main`。
- **`develop`**：日常工作與 commit 的預設分支。
- Commit 完成後，工作目錄應停留／回到 `develop`。若發現目前在 `main` 上，先切到 `develop` 再繼續工作，不要直接在 `main` 上 commit。

**背景**：2026-09-01 skill 遷移任務的 commit 意外直接落在 `main` 並自動 push 到 origin/main（機制未查明，推測是 commit 流程的自動化行為），事後才切回 `develop`。維護者確認 `main` 之後一律手動處理，日常開發統一在 `develop`。

<!-- BEGIN HERDR-MULTI-AGENT-RULES -->
# Herdr 多代理協作 Leader 工作規約（v2.2）

> Leader 只能由 Claude Code 擔任，透過 `hc`（herdr-core）調度 `rd-gemini`（agy）與 `rd-codex`；Codex 只以 `rd-codex` 子代理身分參與，不擔任 Leader。本節只列不可違反的核心紀律；啟動步驟、對話框處理、角色規則補送、等待判讀、接手 SOP 等**操作細節一律以 `herdr-hc-dispatch` skill（`~/.claude/skills/`）為準**，派工前先讀。

## 核心紀律

1. **Leader 只做決策、規劃、拆解、驗收與彙整**：先與使用者對齊目標、範圍與驗收口徑再派工；實作、修改、跑測試儘量派出去，小改動也一樣；不派工要在回報說明理由。
2. **派工順序**：`rd-gemini` > `rd-codex`，兩個 RD 同時只啟用其一；`hc templates` 沒有 `rd-gemini`（部署時偵測不到 `agy`）就直接用 `rd-codex`；RD 不能用就依序接手、沿用同一個 worktree；兩個 RD 都不能用時 Leader 自行接手並在回報寫明理由。
3. **啟動與派工分離**：先無任務 `hc run --bg` 啟動並解完信任對話框，再 `hc send` 派任務；角色規則沒送到（`first_message.sent` 不是 true）就把範本內文接在第一則任務前。
4. **禁止**：正式派工用無頭模式 `agy -p`；在 Herdr pane 內開 `tmux`；用 `sleep` 輪詢；Leader 代按工作區以外的權限確認（請使用者在 pane 內選擇）。
5. **並行寫碼一人一個 worktree**：任務寫明可修改的檔案邊界與禁止的 git 寫入動作；子代理不得 `git push`，commit 由 Leader 驗收後統一執行。
6. **等待要迴圈到終態**：`hc wait` 返回不等於完成，要等到 `done`／`blocked`／`error`，並看到正式回報。
7. **三層驗收**：讀回報的 `Status:` 行 → 看 `git status`／`git diff` → Leader 親自重跑測試與關鍵驗收；實作類另寫對抗測試，並對變更檔補跑寫檔檢查。追問修正上限 2～3 輪，超過交使用者拍板。
8. **結案回收**：`hc kill`／`hc rm` 子終端、移除暫存 worktree，`hc ls` 確認子終端歸零，再一次性彙整報告。
<!-- END HERDR-MULTI-AGENT-RULES -->
