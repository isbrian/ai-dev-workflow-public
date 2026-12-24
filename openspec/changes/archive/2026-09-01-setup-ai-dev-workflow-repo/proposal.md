## Why

目前的 AI 開發流程（規則、流程類 Skills、SOP）散落在單一機器的 `~/.claude/` 底下，無法在新機器上重建，也沒有版本可追溯。此變更把可複用的部分拆成獨立 Git repo（`ai-dev-workflow`，即本 repo），並提供 bootstrap／驗證機制，讓任何機器都能透過 `git clone` + 一個安裝腳本重建相同的開發流程環境。設計已在 [docs/superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md](../../../../docs/superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md) 定稿並經過兩輪外部審查回饋補強。

## What Changes

- 新增 `rules/CLAUDE.md`：全域規則的實體內容存放位置
- 新增 `skills/` 目錄結構：僅收錄流程類 skill（本次不含實際遷移內容，見 Impact）
- 新增 `bootstrap/install.sh`：冪等腳本，負責建立 `~/.claude/skills/<name>` 絕對路徑 symlink、維護 `~/.claude/CLAUDE.md` 內帶 marker 的 `@import` 行、安裝 `.git/hooks/post-merge`
- 新增 `scripts/verify-environment.sh`：唯讀檢查腳本，驗證 symlink 有效性、`@import` 一致性、git working tree 狀態、workflow 版本狀態（git revision/tag）
- 新增 `scripts/hooks/post-merge`：git pull 後偵測 `skills/` 目錄結構變動（新增/刪除），印出提醒，不自動修改任何 symlink
- 新增 `README.md`：說明 repo 用途與 bootstrap 使用方式
- 新增 `docs/troubleshooting.md`：記錄「repo 搬家／外接硬碟掛載點改變 → 重跑 install.sh」等已知問題

## Capabilities

### New Capabilities

- `workflow-bootstrap`：`install.sh` 建立並自癒 skill symlink、維護 `@import` 行、安裝 git hook；必須冪等、只枚舉 repo 內 `skills/`、遇真實檔案衝突時中止並列清單不覆蓋
- `environment-verification`：`verify-environment.sh` 提供唯讀的環境一致性檢查與 workflow 版本狀態輸出，作為「這台機器是否對齊 repo 版本」的驗證手段
- `post-merge-notification`：git `post-merge` hook 在 `git pull` 後比對 `skills/` 目錄清單差異，僅在新增/刪除 skill 時提醒使用者重跑 `install.sh`，不比對檔案內容、不自動修復

### Modified Capabilities

（無，本 repo 目前無既有 spec）

## Impact

- **受影響範圍**：僅本 repo（`ai-dev-workflow`）新增的 bootstrap 基礎設施；不涉及任何產品程式碼
- **不含**：`~/.claude/skills` 內實際 skill 內容的遷移、`~/.claude/CLAUDE.md` 規則內容的精簡遷出、原始私有 repo `docs/` 規格文件併入——這些留待後續獨立的遷移階段（design.md 中「本次定案範圍外」已列明）
- **相依**：需要目標機器已安裝 bash、git；不支援 Windows（明確排除，見 design.md 錯誤處理章節）
