# 使用者指南

本文件承接 [README.md](../README.md) 的使用者操作細節，涵蓋最小安裝、選用元件、全域規則與選用模組、本機檔案變更、系統架構、Workflow 自動鏡像、Codex／Antigravity 同步與更新流程。開發環境、測試入口與版本 tag 規則請見 [開發者指南](developer-guide.md)。

## 最小安裝與選用元件

- **最小安裝（Claude Code＋git＋python3）**：`git clone` 後執行 `./bootstrap/install.sh`（離線）；`install.sh` 會建立 skill 連結、維護全域規則 `@import`、部署 hook 腳本，並印出建議的 hook 註冊 JSON。將該 JSON 合併到 `~/.claude/settings.json` 後 hook 才會生效（`install.sh` 不會自動改寫 `settings.json`）；合併後再執行 `./scripts/verify-environment.sh` 驗證（合併前會回報 `E_SETTINGS_MISSING`）。
- **選用元件**（未安裝不影響最小安裝，有需要再啟用）：
  - **Codex**：本機存在 `~/.codex/` 時，`install.sh` 會同步 `~/.agents/skills/` symlink 與 `~/.codex/AGENTS.md` 受管區塊。
  - **Antigravity（`agy`）**：本機存在 `~/.gemini/` 時，`install.sh` 會同步 `~/.agents/skills/` symlink 與 `~/.gemini/GEMINI.md` 受管區塊。
  - **Herdr（`herdr-core` / `hc`）**：多代理派工執行環境（見 [herdr/README.md](../herdr/README.md)）；本機未安裝 `~/.local/bin/hc` 時 `install.sh` 會自動略過，`rd-gemini` 需要 `agy`，未安裝時部署會自動略過。
  - **rtk**：終端輸出壓縮 proxy，設定留在個人 `~/.claude/CLAUDE.md`（例如 `@RTK.md`），不強制安裝。
  - **usage-statusline**：第三方 AGPL 狀態列腳本（見 [third_party/README.md](../third_party/README.md)），未安裝時 `verify-environment.sh` 會略過。
  - **Vendor 第三方 Skills**：執行 `./bootstrap/install.sh --with-vendors` 才會連網還原 `vendor/` 內第三方 skill。
  - **Workflow 自動鏡像（LaunchAgent）**：macOS 選用同步服務，預設不啟用。

## 全域規則與選用模組

`./bootstrap/install.sh` 會透過 `@import` 將核心規則 [rules/CLAUDE.md](../rules/CLAUDE.md) 掛進 `~/.claude/CLAUDE.md`，**會影響你所有專案的 Claude Code 行為**（個別專案可在自己的 `CLAUDE.md` 中覆寫）。

核心 [rules/CLAUDE.md](../rules/CLAUDE.md) 包含：
- **文件輸出標準**：Markdown 檔案連結格式、Mermaid 與獨立圖表的分界、對話解說頁的觸發原則
- **使用者合作偏好與溝通底線**：不提前宣告完成、先正面回答問題、區分已確認與推測，以及「完成」的定義
- **Leader 角色定位**：僅在使用 Herdr `hc` 多代理派工時適用
- **跨 Skill 引用與專案覆寫**：報告類與審查類 skill 的觸發關鍵字路由，以及專案覆寫宣告

個人化工作習慣已拆為四個選用模組（實體位於 `rules/modules/`），**預設不啟用任何模組**：

| 模組名稱 | 檔案 | 行為影響 | 啟用指令 |
|----------|------|----------|----------|
| `zh-tw` | [rules/modules/zh-tw.md](../rules/modules/zh-tw.md) | 強制文件與報告輸出使用繁體中文 | `./bootstrap/install.sh --rule-modules=zh-tw` |
| `dispatch-default` | [rules/modules/dispatch-default.md](../rules/modules/dispatch-default.md) | 將 `dispatch-task-execution` 設為全區預設工作流程（`REQUIRED SKILL`） | `./bootstrap/install.sh --rule-modules=dispatch-default` |
| `rule-enforcement` | [rules/modules/rule-enforcement.md](../rules/modules/rule-enforcement.md) | 啟用規則強制執行公約（5 條必須遵守規則與觸 D 關鍵字）；使用者說出「不要再犯」、「為什麼不遵守規則」等關鍵字時，AI 會執行違規 SOP 並停止對話 | `./bootstrap/install.sh --rule-modules=rule-enforcement` |
| `ponytail` | [rules/modules/ponytail.md](../rules/modules/ponytail.md) | 啟用寫碼前 6 階梯極簡原則，使用捷徑時會在程式碼加入 `ponytail:` 註解 | `./bootstrap/install.sh --rule-modules=ponytail` |

啟用與管理方式：
- **指定模組**：`./bootstrap/install.sh --rule-modules=<逗號清單|all|none>`（例如 `--rule-modules=zh-tw,ponytail` 或 `--rule-modules=all`；可與 `--with-vendors` 併用）。
- **保留與移除**：未帶 `--rule-modules` 重跑 `install.sh` 會保留現有選擇（repo 路徑變更時自動更新）；執行 `./bootstrap/install.sh --rule-modules=none` 會移除全部選用模組。
- **狀態存放**：模組啟用狀態直接記錄在 `~/.claude/CLAUDE.md` 帶標記的 `@import` 行（`<!-- managed by ai-dev-workflow bootstrap: module=<名稱> -->`），不另建狀態檔。
- **Codex／Antigravity 同步**：本機存在 `~/.codex/` 或 `~/.gemini/` 時，`install.sh` 會將核心與已啟用模組串接後，同步寫入 `~/.codex/AGENTS.md`／`~/.gemini/GEMINI.md` 的受管區塊。

## 安裝會修改哪些本機檔案

執行 `./bootstrap/install.sh` 會建立或更新以下路徑（完整說明、安全邊界與手動移除步驟見 [SECURITY.md](../SECURITY.md)）：

| 路徑 | 變更內容 | 備註 |
|------|----------|------|
| `~/.claude/skills/<name>` | 建立指向本 repo `skills/`（與已還原 `vendor/`）的 symlink | 僅枚舉本 repo 內目錄，不碰既有的本機專屬 skill；遇實體目錄不覆蓋 |
| `~/.claude/CLAUDE.md` | 維護核心 `@import` 一行，加上已啟用的選用模組 `@import` 行（皆帶 bootstrap marker） | 保留受管行以外的所有內容 |
| `~/.claude/scripts/` | 部署 `hooks/` 內腳本並設 `+x` | 內容不同時先備份至 `~/.claude/backups/hooks/<日期>/`；**不會**改寫 `~/.claude/settings.json` |
| `~/.claude/workspace.yaml` | 不存在時建立範例檔 | 已存在絕不覆寫 |
| `~/.local/bin/git` | 部署 `git-clean-guard.sh` 防護墊片 | 僅在 `~/.claude/skills/.git` 存在時部署；若已被其他程式占用則不覆蓋 |
| `~/.codex/AGENTS.md`、`~/.agents/skills/` | 寫入受管規則區塊、建立 skill symlink | 僅在本機存在 `~/.codex/` 時執行 |
| `~/.gemini/GEMINI.md`、`~/.agents/skills/` | 寫入受管規則區塊、建立 skill symlink | 僅在本機存在 `~/.gemini/` 時執行 |
| `~/.config/herdr-core/templates/`、`~/.local/bin/agy-helper` | 部署 Herdr 範本與工具 | 僅在本機存在 `~/.local/bin/hc` 時執行 |
| `<repo>/.git/hooks/post-merge`、`<repo>/.git/hooks/pre-push` | 建立指向 `scripts/hooks/` 的 symlink | 僅在本 repo 內建立；既有的非本 repo `pre-push` 不覆蓋 |

## 這是什麼

把原本散落在單一機器 `~/.claude/` 底下的可複用內容（全域規則、流程類 Skills）拆成獨立 repo，讓任何機器都能用 `git clone` + 一個安裝腳本重建相同的開發流程環境。設計背景見 [docs/superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md](superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md)，實作範圍見 [openspec/changes/archive/2026-09-01-setup-ai-dev-workflow-repo/](../openspec/changes/archive/2026-09-01-setup-ai-dev-workflow-repo/)。

**核心 + 專案兩層架構：**

```
~/dev/
├── ai-dev-workflow/   ← 本 repo：全域規則、流程類 Skills、vendor、bootstrap
├── project-A/.ai/     ← 專案覆寫層
└── project-B/.ai/
```

- `skills/` 只收流程類 Skill（開發流程、SOP、QA、報告規範），個人／專案專屬工具留在各機器本機的 `~/.claude/skills/`
- `vendor/` 收**第三方工具類 Skill**——不是我們寫的流程規範，但需要跨機器重建且版本要鎖定。每個 vendor 用 `vendor.env` 宣告安裝方式，`install.sh` 自動處理，不需改腳本
- `rules/CLAUDE.md` 是全域規則的實體內容，`~/.claude/CLAUDE.md` 用 `@import` 引用它

三者的分界：**自己寫的流程規範**進 `skills/`；**第三方工具但要全區共用**進 `vendor/`；**只有這台機器要用的**留在本機 `~/.claude/skills/`，不進版控。

研究報告若需要品質審查，依 [文件輸出標準的條件式路由](../skills/document-output-standards/SKILL.md#研究與分析報告的品質路由) 選用[研究證據審查](../skills/research-evidence-review/SKILL.md)、[資料分析交付驗證](../skills/analysis-validation/SKILL.md)或[反方研究審查](../skills/counter-thesis-review/SKILL.md)。這些是可跨專案使用的審查流程，不取代產品資料管線或程式驗證。

## 日常重跑與冪等說明

之後日常重跑用 `./bootstrap/install.sh`（不加參數，離線，不還原 vendor upstream；同步 skill symlink、全域規則、hook 副本、Git Clean Guard、適用的 Codex 與 Antigravity 設定、Herdr 三角色執行環境（有裝 herdr-core 才部署，見 [herdr/README.md](../herdr/README.md)）及 post-merge／pre-push hook）。

`install.sh` 是冪等的：把 repo 內 `skills/<name>` 與 `vendor/<name>` 的 skill symlink 到 `~/.claude/skills/<name>`，並在 `~/.claude/CLAUDE.md` 內維護一行 `@import`。重複執行安全；repo 搬家或外接硬碟掛載點改變後，重跑一次即可自動修復（見 [docs/troubleshooting.md](troubleshooting.md)）。

## vendor upstream 說明

**vendor 的 upstream 為何不進版控**：那是第三方 repo（diagram-design 約 29MB），且巢狀 git repo 會讓本 repo 狀態難以管理。改以 `vendor/<name>/patches/` 保存我們的改動，`restore.sh` 負責 clone、pin 到指定 commit、套用 patch、建 venv。`install.sh` **預設不 clone**，以保持 bootstrap 不需網路、可離線執行；只有明確加 `--with-vendors` 才會跑各 vendor 的 `restore.sh`。

## Workflow 自動鏡像（macOS，選用）

T-006 保留 `~/.claude/workflows/` 為唯一編輯與執行來源，`~/.claude/skills/workflows/` 為 Git 鏡像。獨立 LaunchAgent 在登入載入後及每 300 秒執行同步；一般 bootstrap 不會自行啟用此服務。

```bash
# 安裝或更新服務（建議使用本機固定路徑的 Python 3.9+）
python3 -B -I -S scripts/install-workflow-mirror.py --install
# 唯讀檢查服務及部署版本
python3 -B -I -S scripts/install-workflow-mirror.py --status
# 只檢查 workflow 漂移（不修改任何受管資料）
python3 -B -I -S scripts/workflow-mirror.py --check
# 停止目前登入階段的服務，保留部署及同步歷史
python3 -B -I -S scripts/install-workflow-mirror.py --stop
```

安裝與狀態檢查應使用同一 Python 直譯器。部署的 worker、副本雜湊紀錄、同步基準及執行日誌位於 `~/.claude/state/workflow-mirror/`；LaunchAgent 位於 `~/Library/LaunchAgents/com.ai-dev-workflow.workflow-mirror.plist`。worker 使用本機副本，不直接依賴外接 SSD 上的 repo。

同步範圍為第一層 `*.yaml` 與 `README.md`。正常來源更新自動同步；人工修改鏡像、任一側已知檔案缺失、基準損壞均停止覆蓋並回報。同步器不刪除 workflow、不執行 YAML、不自動 Git commit 或 push。`--check` 的退出碼：0 表示已對齊，1 表示待初始化或可安全同步的漂移，2 表示衝突或執行錯誤。

衝突發生時，先停止服務並人工核對兩側內容，確認最終內容後讓兩側一致，再執行同步。不得盲目刪除 baseline.json 或直接以 cp 覆蓋鏡像。永久停用需另外處理 LaunchAgent 的登入載入設定；`--stop` 僅卸載目前服務，不刪除 plist。日誌未設自動輪替，長期異常須人工檢視；當 `sync.stderr.log` 超過 1 MB，或 `sync.stdout.log` 單日增加超過 100 KB 時，再開單加輪替。

單檔更新採原子置換，非跨檔案交易；外部編輯器不受同步器檔案鎖保護，應只編輯真相來源，人工處理鏡像前先停用服務。詳見 T-006 規格書（`todo/spec/T-006-workflows雙目錄自動鏡像.md`，僅存於私有 repo）。

隔離測試：`python3 -B -I -S tests/workflow-mirror-test.py`。

## Codex 端

本機有 `~/.codex/` 時，`install.sh` 會一併同步 Codex（本 repo 為真相來源）：

- **Skill**：`skills/` 下每個 skill 在 `~/.agents/skills/<name>` 建 symlink。若那裡原本是複製檔，先移到 `~/.agents/backup/<日期>_bootstrap/` 再替換。`schemas/`、`scripts/` 不是 skill，不處理（`skill-orchestration` 編排層未收錄於公開版）。
- **全域規則**：Codex **不展開 `@import`**（以 `codex debug prompt-input` 實測），所以把 [rules/CLAUDE.md](../rules/CLAUDE.md) 的內文寫進 `~/.codex/AGENTS.md` 尾端的受管區塊（`BEGIN/END ai-dev-workflow rules`），區塊外的內容不動。改了 `rules/CLAUDE.md` 要重跑 `install.sh`，post-merge hook 會提醒，`verify-environment.sh` 會以 SHA-256 判斷 `stale`。
- **`~/.agents/AGENTS.md`**：不在 Codex 的指令探索路徑內（Codex 只掃描 `~/.agents/skills/`），存在時同樣以受管區塊（`BEGIN/END ~/.agents/AGENTS.md`）帶入 `~/.codex/AGENTS.md`；改了它也要重跑 `install.sh`。
- **repo 內的 `AGENTS.md`**：本 repo 給 **Codex 讀的內部規則**（與 `CLAUDE.md` 同一套規則的 Codex 版，兩者需同步維護），**納入版控**——它是這個 repo 自己的規則，跟 `~/.agents/` 那份無關。
- **repo 內的 `.agents/`**：openspec CLI 自動佈署的 Codex 端骨架，**部分納管**——4 支 opsx 4 階段 skill（`openspec-*-change`）**納入版控**，其餘（`source-command-opsx-*` 等 CLI 產物）列在 `.gitignore`。
  為什麼這樣切：若整個 `.agents/` 忽略，fresh clone 後 Codex 使用者在本 repo 內**不會**有 opsx skill——home 層 `~/.agents/skills/` 只有已棄用的 3 階段版，沒有 `-change` 系列可替代，而本 repo 未記錄 CLI 版本、無法自動重生。納管後兩邊（Codex `.agents/`、Claude `.claude/`）對稱，CLI 漂移也會在 `git status` 現形。
  兩邊是同一套 CLI 產物的副本，**必須同步**：`tests/agents-dir-tracking-test.sh` 會用 `cmp` 逐位元組比對。理由與來源見 [docs/migration.md](migration.md) 與 [`.claude/README.md`](../.claude/README.md)。

驗證以 Codex runtime 為準：`codex debug prompt-input "hi"` 要包含規則全文；`codex app-server` 的 `skills/list(forceReload=true)` 要列出全部 repo skill，且 path 指向本 repo。背景見全區工作流程檢查報告（`report/WORKFLOW_AUDIT_2026-10-24.md`，僅存於私有 repo）。

## Antigravity（`agy`）端

本機有 `~/.gemini/` 時，`install.sh` 會一併同步 Antigravity（涵蓋 Antigravity IDE、Antigravity App、`agy` CLI 與 Gemini CLI）：

- **Skill**：與 Codex 共用 `~/.agents/skills/<name>` symlink（即使本機僅安裝 Antigravity、未裝 Codex，也會建立連結）。
- **全域規則**：Antigravity 將 `~/.gemini/GEMINI.md` 視為免 frontmatter、全區常駐（`always_on`）的全域規則檔，且單純 `@/path` 不會內嵌檔案內容；因此同 Codex 模式將 [rules/CLAUDE.md](../rules/CLAUDE.md) 寫入 `~/.gemini/GEMINI.md` 尾端的 SHA-256 受管區塊（保留區塊外自訂內容，並檢查單檔不超過 Antigravity 24,000 bytes 上限）。改了 `rules/CLAUDE.md` 要重跑 `install.sh`（post-merge hook 會提醒，`verify-environment.sh` 的 `Antigravity` 段會校驗 SHA-256）。

## 更新流程

- 改既有 skill 內容或 `rules/CLAUDE.md`：編輯 → commit → push；其他機器 `git pull` 後 Claude 立即生效；`rules/CLAUDE.md` 有變動時，Codex 與 Antigravity 需重跑 `install.sh` 才會同步（post-merge hook 會提醒）
- 新增／刪除 skill 資料夾：commit → push；其他機器 `git pull` 後需重跑 `install.sh`（`post-merge` hook 會自動提醒）
- **新增 vendor**：建 `vendor/<name>/vendor.env` 與 `restore.sh`，commit → push；其他機器 `git pull` 後跑 `./bootstrap/install.sh --with-vendors`（`post-merge` hook 偵測到 `vendor/*/vendor.env` 或 `patches/` 變動時會提醒）。`install.sh` 讀 `vendor.env` 自動處理，**不需修改腳本**
- **更新 vendor 的上游版本**：見該 vendor 的 `PINNED_COMMIT.md`（rebase → 重新匯出 patches → 更新鎖定 commit → 跑迴歸驗證）
