## Context

完整背景與逐段推導過程見 [docs/superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md](../../../../docs/superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md)（brainstorming 定稿，已納入兩輪外部審查回饋）。本文件只摘要對實作有直接影響的技術決策。

現況：`~/.claude/skills/` 有 60+ 個 skill 混雜流程類與個人／專案專屬工具；`~/.claude/CLAUDE.md` 是單一機器的全域規則檔；repo 本身放在外接硬碟（`<外接磁碟>/...`），掛載路徑在不同機器上可能不同。

## Goals / Non-Goals

**Goals:**
- 讓 `~/.claude/skills/<流程類 skill>` 與本 repo 的 `skills/<name>` 保持 symlink 同步，repo 為單一真相來源
- 讓 `~/.claude/CLAUDE.md` 透過 `@import` 引用本 repo 的 `rules/CLAUDE.md`，不覆蓋機器專屬內容
- 提供冪等、自癒的 bootstrap（`install.sh`），能在路徑改變（repo 搬家、外接硬碟掛載點變動）後透過重跑修復
- 提供唯讀的環境驗證（`verify-environment.sh`）與 pull 後提醒（`post-merge` hook）

**Non-Goals（本次變更明確排除）：**
- 不遷移 `~/.claude/skills` 內實際 skill 內容
- 不精簡遷出 `~/.claude/CLAUDE.md` 的規則內容
- 不做反安裝腳本、不支援 Windows、不驗證 skill 內容本身的正確性
- 不建自動修復機制（symlink 衝突、失效 symlink 一律交由使用者判斷，不自動覆蓋或刪除）

## Decisions

1. **Symlink 與 `@import` 一律使用絕對路徑，由 `install.sh` 每次執行時自行重新解析並冪等覆寫**（而非相對路徑）。
   理由：repo 位於外接硬碟，掛載點本身就可能變動；relative path 在跨磁碟區的情境下並不比 absolute path 更穩定。真正的穩定性來自「install.sh 自己知道當下真實位置，每次執行都自癒」，而不是路徑寫法本身。
   替代方案考慮過：純 relative path symlink——放棄，因為無法解決「repo 整包搬到不同磁碟區」的根本問題，徒增計算複雜度。

2. **`install.sh` 只枚舉 repo 內 `skills/` 底下的目錄，絕不 glob `~/.claude/skills/*`。**
   理由：避免誤動使用者本機自行放置、且刻意不進 repo 的個人／專案專屬 skill。這是本設計中優先權最高的安全邊界。

3. **`@import` 行以 marker 註解維護（例如 `<!-- managed by ai-dev-workflow bootstrap -->`），可辨識並原地覆寫，而非單純「不存在就 append」。**
   理由：若只判斷「是否存在」，repo 路徑改變後會產生第二行重複的 `@import`，且舊路徑那行永遠不會被清除。

4. **`post-merge` hook 只比對 `skills/` 目錄清單差異（新增/刪除），不比對檔案內容，且只提醒、不自動修復。**
   理由：內容修改透過 symlink 已即時生效，不需要 hook 介入；只有「資料夾結構變動」才需要重跑 `install.sh` 補建/確認 symlink。保持唯讀降低了 hook 出錯時的影響半徑。
   替代方案考慮過：hook 自動跑 `install.sh`——放棄，因為 git hook 自動改動檔案系統（即使是 symlink）在使用者未預期的時間點執行，可預測性較差。

5. **`verify-environment.sh` 額外輸出 workflow 版本狀態（git revision / tag / clean 狀態）**，把 git tag 從「單純紀錄」變成「可查詢的環境契約」。
   理由：多機器情境下，光有 tag 若無法快速查詢「這台機器現在對齊哪一版」，tag 機制形同虛設。

## Risks / Trade-offs

- **[Risk]** 使用者忘記在 skill 新增/刪除後重跑 `install.sh`，導致該機器 `~/.claude/skills/` 與 repo 不同步 → **[Mitigation]** `post-merge` hook 在下次 `git pull` 後主動提醒；`verify-environment.sh` 隨時可手動確認
- **[Risk]** `install.sh` 誤判「真實檔案／目錄」與「舊版 symlink」導致中止過於頻繁 → **[Mitigation]** 明確的衝突處置 SOP（先判斷是否為 symlink，再決定 rm 或備份），寫入 `docs/troubleshooting.md`
- **[Risk]** 個人／專案專屬 skill 未來成長，判斷準則出現邊界模糊案例 → **[Mitigation]** design.md 附帶的三題判準（讀取跨專案通用性 / 帳號綁定 / 目錄結構綁定），且每次判斷結果需記錄進 `docs/migration.md` 留下依據
- **[Trade-off]** 選擇「唯讀 hook + 手動重跑」而非「hook 自動修復」，犧牲了便利性以換取可預測性——這是刻意的設計取捨，非疏漏

## Migration Plan

本變更本身即是「建立基礎設施」，非既有系統的遷移，因此沒有回滾複雜度：
1. 新增 `bootstrap/`、`scripts/`、`rules/`（空殼）、`skills/`（空殼）等目錄與腳本
2. 在一台機器上執行 `install.sh`，用 `verify-environment.sh` 確認符合預期
3. 若需要回退，直接刪除本次新增的檔案並手動清除 `~/.claude/skills/` 下對應 symlink 與 `~/.claude/CLAUDE.md` 內的 `@import` 行即可——不涉及資料遺失風險，因為本變更不搬移任何既有內容

## Open Questions

（無；design.md 中列出的所有懸而未決項目已在 brainstorming 定稿中明確歸類為「本次定案範圍外」，非本變更的實作阻礙）
