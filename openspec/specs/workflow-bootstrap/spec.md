# workflow-bootstrap Specification

## Purpose

定義 `bootstrap/install.sh`（及其呼叫的 `herdr/deploy.sh` 與安裝之 `scripts/hooks/pre-push`）的冪等部署契約，涵蓋預設離線與 `--with-vendors` 模式、Claude 與 Vendor skill symlink 建立與衝突保護、全域 hook 副本部署與日期備份、`settings.json` 護欄註冊唯讀檢查、`git clean` 防護墊片、Herdr 多代理範本部署與退役檔清理、`CLAUDE.md` `@import` 維護、Codex skill symlink 與 `AGENTS.md` SHA-256 受管區塊、repo git hooks（`post-merge` 與 `pre-push` 稽核）安裝、`workspace.yaml` 首次建立不覆寫，以及退出碼契約。

## Requirements

### Requirement: CLI Modes and Offline Default

`bootstrap/install.sh` SHALL 預設以離線模式執行（不傳參數時不呼叫網路還原腳本），並支援 `--with-vendors` 參數於新機器上先執行各 vendor 的還原腳本再建立 symlink；傳入未知參數須回傳 `exit 2`。

#### Scenario: 預設離線執行
- **WHEN** 不帶參數執行 `./bootstrap/install.sh`
- **THEN** 腳本不執行任何 vendor `restore.sh`，尚未還原的 vendor 僅列入待辦清單提示

#### Scenario: 使用 --with-vendors 還原第三方技能
- **WHEN** 執行 `./bootstrap/install.sh --with-vendors`
- **THEN** 腳本依序執行每個 `vendor/*/vendor.env` 指定的還原腳本（預設 `restore.sh`），再建立對應 symlink；單一 vendor 還原失敗時記錄於失敗清單並繼續完成其餘部署步驟

#### Scenario: 傳入未知參數
- **WHEN** 傳入非 `--with-vendors` 的參數
- **THEN** 腳本輸出用法至 stderr 並立即回傳 `exit 2`

### Requirement: Skill Symlink Creation and Scoped Enumeration

`install.sh` SHALL 僅枚舉本 repo `skills/*/` 中包含 `SKILL.md` 的目錄，於 `~/.claude/skills/<name>` 建立指向目前實際磁碟路徑的絕對路徑 symlink，絕不 glob 目標目錄 `*` 或動到本機專屬技能。

#### Scenario: 新機器首次部署與冪等重跑
- **WHEN** `~/.claude/skills/<name>` 尚未存在時執行 `install.sh`
- **THEN** 建立指向 `${REPO_ROOT}/skills/<name>` 的絕對路徑 symlink
- **WHEN** 再次執行 `install.sh` 且 symlink 已指向正確路徑
- **THEN** 腳本保持該 symlink 不動且無錯誤

#### Scenario: Repo 搬移後更新指向
- **WHEN** repo 目錄路徑改變（例如外接硬碟掛載點變更）後重跑 `install.sh`
- **THEN** 既有 symlink 以 `ln -sfn` 更新至新的實際路徑

#### Scenario: 本機專屬技能不受影響
- **WHEN** `~/.claude/skills/` 存在未收錄於本 repo `skills/` 的本機專屬技能目錄
- **THEN** `install.sh` 不讀取、不修改亦不刪除該目錄

### Requirement: Symlink Conflict Detection

`install.sh` SHALL 於 `~/.claude/skills/<name>`（涵蓋 repo skill 與 vendor skill）已存在實體檔案或實體目錄（非 symlink）時拒絕覆蓋，將該名稱列入衝突清單並於結尾回報與回傳 `exit 1`。

#### Scenario: 目標路徑為實體目錄或檔案
- **WHEN** `~/.claude/skills/<name>` 在執行 `install.sh` 前已是實體目錄或實體檔案
- **THEN** 腳本保留原檔不修改，於執行過程結束時輸出衝突清單並以 `exit 1` 結束

#### Scenario: 無衝突發生
- **WHEN** 所有目標路徑皆不存在或為 symlink
- **THEN** 衝突清單為空，不因此觸發 `exit 1`

### Requirement: Vendor Skill Symlink and Restore Handling

`install.sh` SHALL 掃描 `vendor/*/vendor.env`（讀取 `VENDOR_SKILL_NAME`、`VENDOR_SKILL_PATH`、`VENDOR_RESTORE_SCRIPT`），於來源目錄存在時建立或更新 `~/.claude/skills/<VENDOR_SKILL_NAME>` symlink；來源目錄不存在時於離線模式列入待還原清單，於 `--with-vendors` 還原失敗時列入失敗清單並於結尾回傳 `exit 1`。

#### Scenario: Vendor 來源已存在
- **WHEN** `vendor/<name>/<VENDOR_SKILL_PATH>` 存在且目標非實體衝突
- **THEN** 腳本建立或更新 `~/.claude/skills/<VENDOR_SKILL_NAME>` symlink 指向該來源目錄

#### Scenario: 離線模式下 vendor 尚未還原
- **WHEN** 未傳入 `--with-vendors` 且 `vendor/<name>/<VENDOR_SKILL_PATH>` 不存在
- **THEN** 腳本將該 vendor 列入待還原清單並提示使用 `--with-vendors`，不視為致命錯誤（不導致 `exit 1`）

#### Scenario: --with-vendors 模式下單一 vendor 還原失敗
- **WHEN** 傳入 `--with-vendors` 且某個 vendor 的還原腳本回傳非零
- **THEN** 腳本記錄該 vendor 於 `vendor_failed`、繼續完成後續 `@import`／hooks 等步驟，並於結尾輸出失敗清單與回傳 `exit 1`

### Requirement: Global Hook Script Deployment with Dated Backup

`install.sh` SHALL 將本 repo `hooks/` 下所有非 `*.md` 檔案以副本方式冪等部署至 `~/.claude/scripts/` 並賦予執行權限（`chmod +x`）；目標檔案已存在且內容不同時，須先以 `cp -p` 備份至 `~/.claude/backups/hooks/<YYYY-MM-DD>/<rel>` 再覆蓋。

#### Scenario: 首次部署與內容一致重跑
- **WHEN** 目標檔案不存在
- **THEN** 複製檔案至 `~/.claude/scripts/<rel>` 並設定可執行權限
- **WHEN** 目標檔案已存在且 `cmp -s` 逐位元組一致
- **THEN** 保持目標檔案不動且不產生備份

#### Scenario: 既有副本與 repo 內容不同
- **WHEN** `~/.claude/scripts/<rel>` 已存在且內容與 `hooks/<rel>` 不同
- **THEN** 先備份舊檔至 `~/.claude/backups/hooks/<YYYY-MM-DD>/<rel>`，再複製新版並設定可執行權限

### Requirement: Required Hook Registration Read-Only Check

`install.sh` SHALL 於部署全域 hook 腳本後，以唯讀方式檢查 `~/.claude/settings.json` 中的已註冊 hook 路徑與 14 項必要護欄清單（與 `verify-environment.sh` 採用一致的清單與 `covers()` matcher 判定）；發現缺漏時輸出警告與建議合併之 JSON 片段，絕不自動改寫 `settings.json`，且此段警告不得改變 `install.sh` 退出碼。

#### Scenario: 必要護欄皆已正確註冊
- **WHEN** `~/.claude/settings.json` 可解析、所有已註冊腳本路徑存在且可執行（如適用），且涵蓋全部 14 項必要護欄
- **THEN** 不輸出護欄缺漏警告，亦不修改 `settings.json`

#### Scenario: 缺少必要護欄註冊或 settings.json 無法讀取
- **WHEN** `~/.claude/settings.json` 不存在、JSON 格式錯誤、已註冊路徑缺失／不可執行，或缺少任一必要護欄註冊
- **THEN** 腳本輸出警告與建議補齊的 JSON 片段（若為缺漏），明確聲明未改寫 `settings.json`，且不因此使 `install.sh` 回傳非零

### Requirement: Git Clean Guard Shim Deployment

`install.sh` SHALL 將 `scripts/guards/git-clean-guard.sh` 部署至 `~/.local/bin/git` 並賦予執行權限；若 `~/.local/bin/git` 已被其他非本專案檔案占用（不含 `ai-dev-workflow git-clean-guard` 標記），須拒絕覆蓋並輸出警告。

#### Scenario: 目標不存在或已是本專案墊片
- **WHEN** `~/.local/bin/git` 不存在，或已包含 `ai-dev-workflow git-clean-guard` 標記
- **THEN** 腳本複製最新 `git-clean-guard.sh` 至 `~/.local/bin/git` 並設為可執行

#### Scenario: 目標已被非本專案檔案占用
- **WHEN** `~/.local/bin/git` 已存在且不含 `ai-dev-workflow git-clean-guard` 標記
- **THEN** 腳本不覆蓋該檔案，輸出占用警告並繼續其餘步驟

### Requirement: Herdr Multi-Agent Environment Deployment

`install.sh` SHALL 呼叫 `herdr/deploy.sh` 部署 Herdr 多代理環境（若部署失敗僅印出警告，不中止後續步驟）。`herdr/deploy.sh` SHALL 以副本方式將 `herdr/templates/*.md` 角色範本（`rd-codex.md` 必部署；`rd-gemini.md` 僅在本機具備可執行 `agy` 時部署）經 `__HOME__` 佔位符代換後冪等部署至 `~/.config/herdr-core/templates/`（內容不同時先備份至 `~/.claude/backups/herdr/<YYYY-MM-DD>/`），將 `herdr/bin/*` 複製至 `~/.local/bin/` 並設 `+x`，且備份移除已退役檔（`~/.local/bin/hc-gemini`、舊版退役範本，以及無 `agy` 時已部署的 `rd-gemini.md`）。

#### Scenario: 本機未安裝 herdr-core
- **WHEN** `~/.local/bin/hc`（或 `HC_BIN`）不存在或不可執行
- **THEN** `herdr/deploy.sh` 輸出略過訊息並以 `exit 0` 結束

#### Scenario: 具備 agy 時正常部署範本與清理退役檔
- **WHEN** `herdr-core` 與可執行的 `agy`（透過 `AGY_BIN` 或 `PATH`）皆已安裝
- **THEN** `rd-gemini.md` 與 `rd-codex.md` 皆經 `__HOME__` 代換後寫入 `~/.config/herdr-core/templates/`（變更前先日期備份），`herdr/bin/*` 寫入 `~/.local/bin/` 並設 `+x`，且若 `~/.local/bin/hc-gemini` 存在則先備份至 `~/.claude/backups/herdr/<YYYY-MM-DD>/hc-gemini` 再刪除

#### Scenario: 未偵測到 agy 時略過 rd-gemini 並移除既有範本
- **WHEN** `herdr-core` 已安裝，但未偵測到可執行的 `agy`（含 `AGY_BIN` 指向不存在或不可執行檔）
- **THEN** `herdr/deploy.sh` 輸出略過 `rd-gemini` 說明且不部署 `rd-gemini.md`（仍部署 `rd-codex.md` 與 `herdr/bin/*`）；若 `~/.config/herdr-core/templates/rd-gemini.md` 已存在，則先備份至 `~/.claude/backups/herdr/<YYYY-MM-DD>/rd-gemini.md` 再刪除

#### Scenario: 已部署的舊版退役範本備份移除
- **WHEN** `~/.config/herdr-core/templates/` 殘留 `herdr/deploy.sh` 退役清單中的舊版範本檔案
- **THEN** `herdr/deploy.sh` 將殘留範本備份至 `~/.claude/backups/herdr/<YYYY-MM-DD>/` 後刪除

### Requirement: Rules Import Maintenance

`install.sh` SHALL 於 `~/.claude/CLAUDE.md` 維護唯一一行帶受管標記（`<!-- managed by ai-dev-workflow bootstrap -->`）的 `@import` 指向 `${REPO_ROOT}/rules/CLAUDE.md`：缺失時追加、路徑過期時原地取代、已相符時保持不動，絕不產生重複行。

#### Scenario: Import 行缺失
- **WHEN** `~/.claude/CLAUDE.md` 不含受管標記行
- **THEN** 腳本於檔尾追加一行指向目前 `rules/CLAUDE.md` 的受管 `@import` 行

#### Scenario: Import 行存在但路徑過期
- **WHEN** `~/.claude/CLAUDE.md` 已含受管標記行但路徑與目前 `REPO_ROOT` 不符
- **THEN** 腳本原地取代該行路徑而不新增第二行

#### Scenario: Import 行已與目前路徑一致
- **WHEN** 受管 `@import` 行已指向目前 `REPO_ROOT/rules/CLAUDE.md`
- **THEN** 腳本不修改 `~/.claude/CLAUDE.md`

### Requirement: Codex and Antigravity Skill Symlinks and Managed Rule Blocks

`install.sh` SHALL 於 `~/.codex` 或 `~/.gemini` 任一存在時，將本 repo 所有 skill（`skills/*/SKILL.md`）以 symlink 同步至 `~/.agents/skills/<name>`（若該路徑已有實體檔案或目錄，先備份至 `~/.agents/backup/<YYYY-MM-DD>_bootstrap/<name>` 再替換為 symlink）。當 `~/.codex` 存在時，於 `~/.codex/AGENTS.md` 維護以來源檔 SHA-256 標記的受管區塊（涵蓋 `rules/CLAUDE.md` 與存在時的 `~/.agents/AGENTS.md`）；當 `~/.gemini` 存在時，於 `~/.gemini/GEMINI.md` 維護 `rules/CLAUDE.md` 的 SHA-256 受管區塊（寫入後若超過 Antigravity 單檔規則上限 24,000 bytes 則印出警告），兩檔案之區塊外內容皆保持不變。

#### Scenario: 本機未安裝 Codex 與 Antigravity
- **WHEN** `~/.codex` 與 `~/.gemini` 皆不存在
- **THEN** 腳本略過 `~/.agents/skills/`、Codex 與 Antigravity 同步步驟

#### Scenario: 僅安裝 Antigravity（無 `~/.codex`）
- **WHEN** `~/.gemini` 存在且 `~/.codex` 不存在
- **THEN** 腳本仍將 repo skills symlink 至 `~/.agents/skills/<name>`，並將 `rules/CLAUDE.md` 同步至 `~/.gemini/GEMINI.md` 受管區塊，不建立 `~/.codex/`

#### Scenario: 目標路徑已有實體 skill 副本
- **WHEN** `~/.codex` 或 `~/.gemini` 存在且 `~/.agents/skills/<name>` 為實體檔案或目錄
- **THEN** 腳本將原檔移至 `~/.agents/backup/<YYYY-MM-DD>_bootstrap/<name>` 備份，並建立指向本 repo 的 symlink

#### Scenario: 受管區塊 SHA-256 變更與未變更
- **WHEN** 來源檔 SHA-256 與 `~/.codex/AGENTS.md` 或 `~/.gemini/GEMINI.md` 對應受管區塊標記不同（或區塊尚未建立）
- **THEN** 腳本以新內容與新 SHA-256 替換或追加該受管區塊，且保留區塊外所有既有文字
- **WHEN** 來源檔 SHA-256 與既有受管區塊標記相同
- **THEN** 腳本略過重寫對應目標檔

### Requirement: Repository Git Hooks Installation (post-merge and pre-push)

`install.sh` SHALL 於 `${REPO_ROOT}/.git` 目錄存在時安裝本 repo 的 git hooks：
1. `post-merge`：確保 `scripts/hooks/post-merge` 具執行權限，並以 `ln -sfn` 建立 `.git/hooks/post-merge` symlink 指向 `scripts/hooks/post-merge`。
2. `pre-push`：確保 `scripts/hooks/pre-push` 具執行權限；若 `.git/hooks/pre-push` 不存在或已是指向本 repo `scripts/hooks/pre-push` 的 symlink，則建立／維護該 symlink；若 `.git/hooks/pre-push` 已存在且非指向本 repo 的檔案或 symlink，絕不覆蓋，僅輸出警告。
3. 所安裝之 `scripts/hooks/pre-push` 須將每次推送稽核紀錄附加至 `$(git rev-parse --git-common-dir)/push-audit.log`（所有 worktree 共用），對 remote 名稱與 URL 執行 userinfo 帳密遮罩（`scheme://***@host...`），記錄時間戳、工作目錄、指定環境變數（`HC_TERMINAL_ID`、`CLAUDECODE`、`TERM_PROGRAM`、`CODEX_SANDBOX`、`USER`）、最多 6 層父程序鏈（僅記 `comm` 不記參數）與推送 refs，且任何錯誤皆靜默略過並永遠回傳 `exit 0`（絕不阻擋推送）。

#### Scenario: 首次安裝 post-merge 與 pre-push hook
- **WHEN** `${REPO_ROOT}/.git` 為目錄且 `.git/hooks/post-merge`、`.git/hooks/pre-push` 尚未存在
- **THEN** 兩者皆建立 symlink 分別指向 `scripts/hooks/post-merge` 與 `scripts/hooks/pre-push`

#### Scenario: 已存在非本 repo 的 pre-push hook
- **WHEN** `.git/hooks/pre-push` 已存在實體檔或指向其他路徑的 symlink
- **THEN** `install.sh` 不覆蓋該檔、輸出警告提示手動確認，且不影響 `install.sh` 退出碼

#### Scenario: pre-push 執行稽核紀錄與帳密遮罩
- **WHEN** 觸發 `git push` 且 remote URL 含帳密（例如 `https://user:token@example.com/org/repo.git`）
- **THEN** `scripts/hooks/pre-push` 將 URL 遮罩為 `https://***@example.com/org/repo.git` 後附加至 common git dir 下的 `push-audit.log`，並回傳 `exit 0`

#### Scenario: pre-push 寫入失敗不阻擋推送
- **WHEN** `push-audit.log` 無法寫入或 `git rev-parse --git-common-dir` 失敗
- **THEN** `scripts/hooks/pre-push` 靜默略過錯誤並回傳 `exit 0`

### Requirement: Workspace Configuration First-Time Initialization

`install.sh` SHALL 於 `~/.claude/workspace.yaml` 不存在時建立含預設範例結構的初始設定檔；若該檔案已存在，絕不覆寫。

#### Scenario: 首次建立 workspace.yaml
- **WHEN** `~/.claude/workspace.yaml` 不存在
- **THEN** 腳本建立預設範本並提示使用者填入實際專案路徑

#### Scenario: workspace.yaml 已存在
- **WHEN** `~/.claude/workspace.yaml` 已存在
- **THEN** 腳本保持該檔案內容不變

### Requirement: Bootstrap Exit Code Contract

`install.sh` SHALL 以明確退出碼回報部署結果，讓呼叫端可區分參數錯誤、實體衝突／vendor 還原失敗，以及成功（含非致命警告）狀態。

#### Scenario: 部署成功或僅有非致命警告
- **WHEN** 無 symlink 實體衝突且無 vendor 還原失敗（即使存在未還原的 `vendor_todo`、`settings.json` 護欄註冊警告、`herdr/deploy.sh` 失敗、`git-clean-guard` 路徑占用或非本 repo `pre-push` 警告）
- **THEN** 腳本完成所有步驟並回傳 `exit 0`

#### Scenario: 發生實體衝突或 vendor 還原失敗
- **WHEN** `conflicts` 非空或 `--with-vendors` 下 `vendor_failed` 非空
- **THEN** 腳本完成其餘部署步驟、輸出衝突／失敗彙總並回傳 `exit 1`

#### Scenario: 參數錯誤
- **WHEN** 傳入未知參數
- **THEN** 腳本立即回傳 `exit 2`
