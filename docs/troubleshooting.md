# Troubleshooting

## repo 搬家 / 外接硬碟掛載點改變

symlink 與 `@import` 都採絕對路徑，`install.sh` 每次執行時會用自己當下的實際位置重新計算並覆寫。**只要 repo 整包搬到新位置，或外接硬碟的掛載路徑改變（例如換一台 Mac 後 volume 名稱不同），重跑一次 `./bootstrap/install.sh` 即可修復**，不需要額外的遷移腳本。

```bash
cd /新的/repo/位置
./bootstrap/install.sh
```

## 外接 SSD 暫時離線

2026-11-27 P3 隔離驗證使用臨時 HOME、模擬磁碟目錄及獨立測試 Git repo，透過重新命名模擬磁碟目錄，使原始 repo 路徑消失。新增離線測試 9/9、既有 Workflow Mirror 測試 27/27 通過。這不是實體 SSD 卸載測試。

| 元件 | 離線行為與限制 |
|---|---|
| Workflow Mirror | 已部署的本機 worker 在本機 workflow 來源與鏡像仍可讀寫時，可繼續同步；衝突時停止，不覆蓋人工修改 |
| Claude / Codex Skill | 指向 SSD 的 symlink 暫時失效；本機專屬 Skill 不受此次路徑消失影響 |
| Claude 全域規則 | 外部 `@import` 來源不可讀；不得假設新工作階段仍載入完整規則 |
| Codex 全域規則 | 本機 AGENTS.md 的已部署內文仍存在；不代表所有外部引用或 Skill 均可用 |
| Hook | 本機部署副本仍可讀；隔離測試確認 Git 主分支守衛的代表性行為，未據此推定所有 Hook 均無其他執行依賴 |
| Git Clean Guard | 本機墊片在隔離舊 skills repo 可阻擋破壞性 clean，保留失效 symlink |
| Bootstrap / verify-environment | 位於 SSD 上的原始入口暫時無法執行 |

### SSD 離線期間的安全操作

- 不清理失效 symlink，不執行破壞性 Git clean，不因路徑暫時失效而重建 Skill 或覆寫本機規則。
- 無法確認規則已載入時，暫停依賴該規則的高風險 Git、部署或全域設定操作。
- Workflow Mirror 的本機唯讀檢查可使用 LaunchAgent 中實際設定的 Python 與 worker 路徑，附加 `--check`，不要誤用 `--sync`。安裝器仍需 SSD 上的 repo。
- 本機排程與副本不代表資料已有異地備份，也不代表實體磁碟卸載期間的行為已驗收。

### SSD 恢復後

1. 確認掛載路徑及 repo 可讀，檢查 Git 工作樹。
2. 若掛載路徑相同，原有 symlink 應可直接恢復；若路徑改變，從正確 repo 位置執行 `./bootstrap/install.sh`，先處理任何實體目錄衝突。
3. 執行 `./scripts/verify-environment.sh`，確認 Skill、規則、Hook 與 workspace 路徑。
4. 檢查 Workflow Mirror LaunchAgent 狀態及 worker 的 `--check` 結果，遇到鏡像衝突時人工處理，不重設同步基準。

隔離回歸入口：`python3 -B tests/ssd-offline-resilience-test.py`。此測試不卸載磁碟、不操作正式 LaunchAgent，且只在臨時 HOME 與測試 repo 執行。

## Symlink 衝突（`~/.claude/skills/<name>` 已存在真實檔案／目錄）

`install.sh` 遇到這種情況會中止該項目的 symlink 建立並列出衝突清單，不會靜默覆蓋。處置步驟：

1. 確認該路徑是「舊版 symlink 殘留」還是「本機真的手動改過的內容」：`ls -la ~/.claude/skills/<name>`，若不是 `l` 開頭（symlink），代表是真實內容。
2. 若確認是舊版殘留：先保留可恢復的備份，經使用者確認後將衝突項目移至垃圾桶或獨立備份目錄，再重跑 `./bootstrap/install.sh`。不要使用 `rm -rf` 清除 Skill 目錄。
3. 若是本機手動改過的內容：先備份 `cp -r ~/.claude/skills/<name> /tmp/skill-backup-$(date +%Y%m%d)/`，確認要保留哪個版本後再手動處理，再重跑 `install.sh`。

## `@import` 解析失敗 / 路徑不一致

`verify-environment.sh` 的 `@import consistency` 區塊若顯示 `stale` 或 `missing`，代表 `~/.claude/CLAUDE.md` 內的 `@import` 行不存在或路徑過期。重跑 `./bootstrap/install.sh` 會自動修復（原地覆寫該行，不會產生重複行）。

## 全區工單介面開不起來（`dispatch-tools.py ui --workspace`）

`ui --workspace` 靠一份 workspace 編排檔決定要開哪些 repo 的派工單。schema 定義見 [skills/dispatch-task-execution/SKILL.md](../skills/dispatch-task-execution/SKILL.md) §`workspace.yaml` schema。

| 症狀 | 原因 | 處置 |
|------|------|------|
| `ERROR: 找不到 workspace.yaml` | 沒有預設檔，也沒設 `WORKSPACE_CONFIG` | 執行 `./bootstrap/install.sh` 會產一份 `~/.claude/workspace.yaml` 範本，填入實際專案路徑 |
| `ERROR: WORKSPACE_CONFIG=… does not exist` | 環境變數指到不存在的檔 | 修正環境變數，或改成指向檔案所在目錄（會自動補 `workspace.yaml`）|
| `ERROR: … YAML 語法錯` / `缺少 repos 清單` / `name 重複` | workspace.yaml 寫錯 | 依 SKILL.md 的 schema 修正；`repos` 每筆要有唯一的 `name` 與 `path` |
| `ERROR: 解析 workspace.yaml 需要 PyYAML` | 呼叫的 Python 缺少 PyYAML | 依下方「Python 開發工具環境」建立鎖版環境，改用本 repo 的 `.venv/bin/python` 執行 Dispatch；單檔 `ui` 仍不需要 PyYAML |
| 介面開了但某個 repo 顯示「路徑不存在」；`services` 印「路徑：…（不存在）」 | `path` 在這台主機不存在：workspace.yaml 是從別台主機複製來的（每台的專案根目錄不同，例如 `~/Documents/專案` 對 `/Volumes/<外接硬碟>/專案`），或外接硬碟沒掛載 | 把 `path` 改成本機路徑（或掛上硬碟），再跑 `dispatch-tools.py services`／`./scripts/verify-environment.sh` 確認每個 repo 都是 `ok` |
| 介面開了但某個 repo 顯示「無派工單」 | 路徑在，但該 repo 沒有 `todo/todo.md`，或 `todo:` 欄的路徑不對 | 用 `dispatch-tools.py services` 檢查每個 repo 的派工單檔位置 |

`workspace.yaml` 是本機設定，**每台主機各一份**、不進版控；從別台主機複製過來後要先改 `path`。

`WORKSPACE_CONFIG` 的查找優先序：`WORKSPACE_CONFIG` env > `~/.claude/workspace.yaml` > `cwd/workspace.yaml`（向上搜尋至 git repo root）。

## Python 開發工具環境

若 validator 缺少 PyYAML／jsonschema、Dispatch workspace 無法解析，或一般模式與嚴格模式的檢查結果不同，先確認實際呼叫的 Python，而非直接安裝全域套件。

從 ai-dev-workflow 根目錄執行：

```bash
env -u VIRTUAL_ENV -u UV_PROJECT -u UV_PROJECT_ENVIRONMENT uv sync --locked --python 3.11 --no-python-downloads --no-build
./scripts/verify-environment.sh --strict-python
.venv/bin/python -B skills/dispatch-task-execution/scripts/dispatch-tools.py services
```

| 嚴格模式症狀 | 處置 |
|---|---|
| 缺少 `.venv` | 依上述方式明確建立專案環境 |
| Python 版本錯誤或繼承全域 site-packages | 確認環境歸屬，保留既有環境備份後重建，不覆蓋來源不明的環境 |
| 缺少 `uv.lock` 或依賴宣告漂移 | 核對 Git 版本與依賴契約，不擅自重新鎖版 |
| 套件缺失、額外套件或版本漂移 | 確認為本 repo 專屬環境後執行鎖版同步 |
| 離線解析或快取不足 | 明確執行同步，必要時使用可信套件來源取得依賴，不停用 TLS 驗證 |

嚴格模式不自動修復環境。一般模式仍使用原有 `python3`，其 PyYAML 提示不代表專案 `.venv` 失效。跨專案呼叫請使用本 repo 解譯器與腳本的絕對路徑；安全 Hooks 與 Workflow Mirror 不切換至此環境。

## 供應鏈掃描器的 Node.js 版本

掃描器需要 **Node.js 18 以上**。T-022 實測發現 PATH 優先選到 Node.js v12.16.1 時，掃描器無法解析 optional chaining 語法，還沒執行就以 exit 1 結束。exit 1 也是「有發現」的退出碼，所以乾淨目錄同樣會被誤判成掃到惡意套件。

T-023 已收斂這個問題：

| 情況 | 現在的行為 |
|------|-----------|
| 用低於 18 的 Node 執行掃描器 | 印出 `[E_NODE_VERSION]` 與目前版本／路徑，**exit 2**（執行錯誤），不再與「有發現」撞碼 |
| 用低於 18 的 Node 跑 `tests/supply-chain-scan-test.sh` | 前置檢查直接 exit 2，不產生看似部分通過的無效結果 |
| `verify-environment.sh` 的「Node.js」段 | 依序列出 PATH 上每個 node 與版本，低於 18 的標 `warn`（便利性檢查，不影響 exit code） |

看到 `[E_NODE_VERSION]` 時，只在當次程序把相容的 Node 排到 PATH 前面，例如 `PATH="/opt/homebrew/bin:$PATH" node ~/.claude/scripts/scan-supply-chain-iocs.js --root .`。v20.20.2 與 v24.22.2 都已實測通過 9/9 供應鏈回歸。

本機的 `/usr/local/bin/node` v12 已在 2026-11-27 退役（維護者指示「還開著的風險：不要留」）。`node`、`npm`、`npx` 改成 symlink，指向 `/opt/homebrew/bin/`；Homebrew 這一層連結的是 **node@24**（Active LTS）。原檔與舊 npm 6 本體都備份在 `~/.claude/backups/node-v12-2026-11-27/`，還原步驟寫在同目錄的 `RESTORE.md`。

> ⚠️ **選版本前要先查 Homebrew formula 的生命週期**：第一版曾指向 node@20，事後才發現它已在 2025-10-28 被標為 deprecated（unsupported），並從 2026-10-28 起 disabled（不能再安裝或升級）。查法：`brew info --json=v2 node@XX` 的 `deprecated`／`disabled` 欄位。已改成 `brew unlink node@20 && brew link --force --overwrite node@24`；node@20 保留安裝但不連結，因為 disabled 的 formula 一旦移除就裝不回來，留著才能還原。

保留 symlink、沒有直接刪除，是因為 `/etc/paths` 把 `/usr/local/bin` 排第一，而且不含 homebrew 和 nvm。`destructive-check.js`、`check-unicode-safety.js` 這兩個 node hook 靠 `#!/usr/bin/env node` 找 node；如果某個程序用最小 PATH 啟動（例如從 GUI 開啟），刪掉 `/usr/local/bin/node` 會讓這兩個 hook exit 127，護欄等於靜默失效。

`verify-environment.sh` 的 Node 段另外檢查**最小 PATH**（`path_helper` 由 `/etc/paths` 和 `/etc/paths.d` 產生的 PATH，沒有 nvm 和 homebrew）實際解析到的 node。這樣即使 nvm 排在前面，`/usr/local/bin/node` 斷掉或過舊也會被列為 `warn`。這裡模擬的是「登入 shell 還沒載入 rc 檔」的環境；launchd 直接啟動的 GUI 程序，PATH 可能更短，不在檢查範圍內。

**換機器（例如另一台 `~/Documents/專案` 主機）**：這個修正沒有寫進 `install.sh`（全域系統設定，維護者 2026-11-27 裁決只寫在文件）。到那台主機先跑 `verify-environment.sh`，Node 段如果出現 `warn`，照同樣作法處理：`brew install node@24`、`brew link --force --overwrite node@24`，再把 `/usr/local/bin/{node,npm,npx}` 改成指向 `/opt/homebrew/bin/` 的 symlink（原檔先備份）。

## 全域護欄未註冊（`[E_HOOK_UNREGISTERED]`／`[E_SETTINGS_MISSING]`）

T-028（v1.14）起，`verify-environment.sh` 的「全域 hook 註冊路徑」段會核對 14 條必要註冊：每支護欄腳本要掛在正確的 event，matcher 也要涵蓋正確的工具。缺任何一條，verify 都會 `exit 1`。來源是 2026-11-27 的 F-1：`git-master-guard.sh` 根本沒有註冊在 `settings.json`，main 的防護等於不存在，但 verify 與行為測試全部是綠的。

| 訊息 | 意思 |
|------|------|
| `missing: [E_HOOK_UNREGISTERED] PreToolUse[Bash] 缺少 git-master-guard.sh` | 該腳本沒有註冊，或掛錯 event，或 matcher 不涵蓋該工具 |
| `missing: [E_SETTINGS_MISSING] 找不到 …/settings.json` | `~/.claude/scripts/` 已部署，但 `settings.json` 不存在，所有護欄都不會被呼叫 |
| `skip: 尚未部署全域 hook` | `settings.json` 與 `scripts/` 都不存在（全新機器或測試用的空白 HOME），不算錯誤 |

**處理步驟**：

1. 執行 `./bootstrap/install.sh`。它會唯讀檢查 `settings.json`，印出缺少哪些項目與建議補上的 JSON，但**不會自動改寫**。
2. `~/.claude/settings.json` 是全域設定：**AI 必須先取得使用者同意**，修改前先備份（慣例：`~/.claude/backups/settings/settings.json.<日期>_<原因>`），再把缺漏項合併進既有的 `hooks`，不要覆蓋其他設定。
3. 重跑 `./scripts/verify-environment.sh`，該段全部 `ok` 才算完成。

**判定規則**：matcher 缺漏、空字串或 `*` 視為涵蓋所有工具，其餘以正規式完整比對工具名（例如 `Write|Edit`）。command 可以是腳本的絕對路徑、`~` 開頭路徑，或 `bash`／`sh`／`zsh`／`node`／`python`／`python3` 加腳本路徑；`env node …`、`npx …` 等寫法目前不認得，會被判成未註冊，請改用上述寫法。

**換機器（例如另一台 `~/Documents/專案` 主機）**：`install.sh` 不同步 `settings.json`，換機後第一次跑 verify 很可能出現這兩個錯誤，屬於預期現象，照上面三步處理即可。

## 失效 symlink（repo 內某個 skill 已被刪除）

`verify-environment.sh` 會列出失效 symlink，但**不會自動刪除**——避免誤刪使用者尚未確認的狀態。確認無誤後手動 `rm ~/.claude/skills/<name>` 即可。

## macOS zsh 語法差異陷阱

macOS 環境下 Claude Code 的 Bash 工具預設以 `zsh` 執行，與 `bash` 在變數後緊接冒號修飾符（`$var:...`）、未引號萬用字元（`NOMATCH`）及變數空白切詞上行為不同。完整實例對照、正確寫法與歷史實證請見 [docs/zsh-known-issues.md](zsh-known-issues.md)。
