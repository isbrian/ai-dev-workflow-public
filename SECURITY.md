# 安全性說明（Security Policy）

本文件說明 `ai-dev-workflow` 安裝腳本會修改的本機範圍、完整移除步驟、hook 護欄的安全邊界定位，以及安全漏洞回報方式。

## 1. `bootstrap/install.sh` 會修改哪些本機檔案

執行 `./bootstrap/install.sh` 會在目前使用者家目錄與本 repo 內建立或更新下列項目（預設離線，不連網；加 `--with-vendors` 才會呼叫各 vendor 的 `restore.sh` 連網還原）：

| 目標位置 | 動作 | 觸發條件與保護機制 |
|----------|------|---------------------|
| `~/.claude/skills/<name>` | 建立指向本 repo `skills/` 與已還原 `vendor/` 的 symlink | 永遠執行；只枚舉本 repo 內目錄，絕不 glob `~/.claude/skills/*`；若已有實體檔案／目錄則略過並列為衝突，不覆蓋 |
| `~/.claude/CLAUDE.md` | 維護核心 `@import` 一行（`<!-- managed by ai-dev-workflow bootstrap -->`），加上已啟用的選用模組 `@import` 行（`<!-- managed by ai-dev-workflow bootstrap: module=<名稱> -->`） | 永遠執行；只增刪帶標記的受管行，不修改其餘使用者自訂內容 |
| `~/.claude/scripts/` | 複製 `hooks/` 內所有非 `.md` 腳本並設 `+x` | 永遠執行；既有檔案內容不同時先備份至 `~/.claude/backups/hooks/<日期>/`。**不會自動修改 `~/.claude/settings.json`**（僅唯讀檢查並印出缺漏建議） |
| `~/.claude/workspace.yaml` | 建立範例設定檔 | 僅在檔案不存在時建立；已存在絕不覆寫 |
| `~/.local/bin/git` | 部署 `scripts/guards/git-clean-guard.sh` 墊片 | 僅在 `~/.claude/skills/.git` 存在時部署；目標已被其他程式占用則不覆蓋 |
| `~/.codex/AGENTS.md` | 在檔尾寫入帶 SHA-256 標記的受管區塊（`BEGIN/END ai-dev-workflow rules`，以及存在時帶入 `~/.agents/AGENTS.md`） | 僅在 `~/.codex/` 存在時執行；區塊外內容保留不動 |
| `~/.gemini/GEMINI.md` | 在檔尾寫入帶 SHA-256 標記的受管區塊（`BEGIN/END ai-dev-workflow rules`） | 僅在 `~/.gemini/` 存在時執行；區塊外內容保留不動，並檢查 24,000 bytes 上限 |
| `~/.agents/skills/<name>` | 建立指向本 repo `skills/` 的 symlink | 僅在 `~/.codex/` 或 `~/.gemini/` 存在時執行；既有實體目錄先備份至 `~/.agents/backup/<日期>_bootstrap/` |
| `~/.config/herdr-core/templates/`、`~/.local/bin/agy-helper` | 呼叫 `herdr/deploy.sh` 複製範本與工具（並備份移除舊版 `hc-gemini`） | 僅在 `~/.local/bin/hc` 存在時執行；既有檔案內容不同時先備份至 `~/.claude/backups/herdr/<日期>/` |
| `<repo>/.git/hooks/post-merge`、`<repo>/.git/hooks/pre-push` | 建立指向 `scripts/hooks/` 的 symlink | 本 repo 為標準 `.git/` 目錄時執行；`pre-push` 若已有非本 repo 檔案則不覆蓋 |

選用元件額外影響：
- `./bootstrap/install.sh --with-vendors`：還原 `vendor/` 內第三方 skill（其中 `answer-me-with-html` 會寫入 `~/.answer-me-with-html/config.json`）。
- `scripts/install-workflow-mirror.py --install`（預設不啟用）：部署 `~/Library/LaunchAgents/com.ai-dev-workflow.workflow-mirror.plist` 與 `~/.claude/state/workflow-mirror/`。

### 行為影響

`install.sh` 會透過 `~/.claude/CLAUDE.md` 的 `@import` 載入全域規則，**會改變 Claude Code 在所有專案的行為**（若本機存在 `~/.codex/` 或 `~/.gemini/`，也會同步寫入對應受管區塊）。個人化規則已拆為四個選用模組（`zh-tw`、`dispatch-default`、`rule-enforcement`、`ponytail`），**預設不啟用**，僅在使用者明確執行 `./bootstrap/install.sh --rule-modules=<清單|all|none>` 時啟用或移除。各模組的具體行為影響與用法見 [docs/user-guide.md — 全域規則與選用模組](docs/user-guide.md#全域規則與選用模組)。

## 2. 如何移除

本專案不提供自動反安裝腳本，所有改動皆可逐項手動還原：

1. **移除 Skill symlinks**：檢查 `~/.claude/skills/` 與 `~/.agents/skills/` 中指向本 repo 的 symlink 並移除（請先以 `readlink` 確認目標在本 repo 路徑下，避免誤刪本機自有 skill）。
2. **移除全域規則引用**：
   - 編輯 `~/.claude/CLAUDE.md`，刪除所有含 `<!-- managed by ai-dev-workflow bootstrap` 標記的行（包含核心 `@import` 行與 `module=` 選用模組行），或先執行 `./bootstrap/install.sh --rule-modules=none` 移除全部模組行後再刪除核心行。
   - 若有使用 Codex／Antigravity，編輯 `~/.codex/AGENTS.md` 與 `~/.gemini/GEMINI.md`，刪除 `<!-- BEGIN ai-dev-workflow rules ... -->` 至 `<!-- END ai-dev-workflow rules -->` 整段受管區塊（以及 `~/.codex/AGENTS.md` 內 `BEGIN/END ~/.agents/AGENTS.md` 區塊，若不需保留）。
3. **移除全域 hooks 與墊片**：
   - 若先前曾手動在 `~/.claude/settings.json` 註冊 hook，先移除對應條目，再移除 `~/.claude/scripts/` 中由本 repo 部署的腳本（若有需要可從 `~/.claude/backups/hooks/` 還原舊版）。
   - 檢查 `~/.local/bin/git` 是否含 `ai-dev-workflow git-clean-guard`，確認後刪除。
4. **移除選用元件（若有安裝）**：
   - Herdr：移除 `~/.config/herdr-core/templates/` 對應範本與 `~/.local/bin/agy-helper`（舊版備份在 `~/.claude/backups/herdr/`）。
   - Workflow 自動鏡像：執行 `python3 -B -I -S scripts/install-workflow-mirror.py --stop`，並視需要刪除 `~/Library/LaunchAgents/com.ai-dev-workflow.workflow-mirror.plist` 與 `~/.claude/state/workflow-mirror/`。
   - Vendor：依各 `vendor/<name>/PINNED_COMMIT.md` 的移除指引清理（如 `~/.answer-me-with-html/`）。
5. **移除 Git hooks 與 repo**：刪除本 repo 內的 `.git/hooks/post-merge`、`.git/hooks/pre-push`，或直接移除整個 clone 下來的 repo 目錄。

## 3. 安全模型：Hook 不是安全邊界

`hooks/` 內的腳本（包括 `git-master-guard.sh`、`destructive-check.js`、`context-monitor.sh`、`check-unicode-safety.js`、`ja-vocab-check.sh`、`claims-gate.sh` 等）定位為**開發流程護欄與防呆機制，不是硬性安全邊界（not a security boundary）**：

- **解析限制與可繞過性**：Shell 指令與正則比對無法窮舉所有語法變形（如別名、間接呼叫、子程序腳本），不能取代真正的存取控制。
- **部分腳本刻意為告警／fail-open**：例如 `destructive-check.js` 只告警不阻擋，`pre-push` 稽核失敗時靜默放行以免阻斷推送。
- **覆蓋範圍限制**：透過子代理、外部終端機或未載入 Claude Code hooks 的流程執行指令時，hook 不會觸發。
- **建議防線**：分支保護請依賴遠端 Git 平台（如 GitHub Branch Protection Rules），執行隔離請依賴作業系統權限、容器或沙盒機制，勿將本 repo 的 hook 視為防禦惡意輸入或未信任程式碼的安全邊界。

## 4. 漏洞回報方式

若發現本專案存在安全漏洞（例如腳本指令注入、路徑穿越、憑證外洩風險或供應鏈問題），**請勿公開開啟 GitHub Issue**。

請使用 **GitHub Private Vulnerability Reporting** 私密回報：

1. 前往本 repository 頁面的 **Security** 分頁。
2. 點選 **Report a vulnerability**（回報漏洞）。
3. 提供受影響的檔案路徑、重現步驟與預期影響範圍。

維護者收到後將儘速確認並協調修補與揭露時程。
