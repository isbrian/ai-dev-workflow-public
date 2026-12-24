# environment-verification Specification

## Purpose

定義 `scripts/verify-environment.sh` 的唯讀環境檢查契約，涵蓋專案 Python 嚴格驗證、專案雙生規則一致性、Claude／Vendor／Codex 技能連結與規則同步、全區工單 `workspace.yaml`、全域 hook 腳本與註冊路徑、Herdr 多代理環境、第三方釘版工具、`git clean` 防護墊片、選用工具與 Node.js 路徑健康檢查、工作樹與版本輸出，以及明確的退出碼分類。

## Requirements

### Requirement: Strict Python Environment Verification

`verify-environment.sh` SHALL 提供明確啟用的 `--strict-python` 模式。此模式必須驗證本 repo 專屬 Python 3.11 虛擬環境（`.venv` 非 symlink 且含 `bin/python` 與 `pyvenv.cfg`）、套件隔離性（不得繼承全域 `site-packages`）、`pyproject.toml` 與 `uv.lock` 存在性、`uv` 最低版本（`>= 0.9.2`）、依賴宣告與 lockfile 一致性（`uv sync --check --locked --offline --no-python-downloads --no-build`），以及 `PyYAML` 與 `jsonschema` 可載入性。

#### Scenario: 完整鎖版環境
- **WHEN** 傳入 `--strict-python`，且本 repo 的 `.venv` 使用 Python 3.11、未繼承全域 `site-packages`、`uv` 版本達標且安裝依賴與 `uv.lock` 一致
- **THEN** Python 嚴格檢查通過，workspace 檢查使用本 repo `.venv/bin/python -I -B`，既有安全檢查仍正常執行

#### Scenario: 環境缺失或漂移
- **WHEN** 專案 `.venv` 缺失或為 symlink、Python 版本非 3.11、非虛擬環境、路徑不符、繼承全域 `site-packages`、缺鎖版檔、`uv` 缺失或版本不足、`uv sync --check` 失敗或無法載入必要套件
- **THEN** 腳本輸出對應專屬錯誤代碼（`[E_VENV_MISSING]`、`[E_PY_VERSION]`、`[E_NOT_VENV]`、`[E_VENV_PATH]`、`[E_SITE_PACKAGES]`、`[E_LOCK_MISSING]`、`[E_UV_MISSING]`、`[E_UV_VERSION]`、`[E_UV_CHECK]`、`[E_IMPORT]`），並回傳 `exit 1`，不以全域 Python 掩蓋失敗

#### Scenario: 唯讀與離線驗證
- **WHEN** 執行嚴格模式（包括檢查失敗的情境）
- **THEN** 腳本不建立或同步虛擬環境、不下載 Python 或套件、不改寫 `pyproject.toml` 與 `uv.lock`

#### Scenario: 跨專案呼叫隔離
- **WHEN** 呼叫端位於另一個專案或環境已設定 `VIRTUAL_ENV`、`UV_PROJECT*`、`UV_PYTHON`、`UV_ACTIVE`、`UV_FROZEN`、`UV_INEXACT`
- **THEN** 嚴格模式仍以本 repo 自身的 `.venv` 為目標，且不受呼叫端目前目錄的同名模組或外部虛擬環境變數影響

#### Scenario: 一般模式向下相容
- **WHEN** 未指定 `--strict-python`
- **THEN** 腳本略過專案 Python 嚴格驗證，workspace 檢查改用系統 `python3`，不強制要求 `uv`

#### Scenario: 說明參數與未知參數
- **WHEN** 傳入 `-h` 或 `--help`
- **THEN** 腳本輸出用法並回傳 `exit 0`
- **WHEN** 傳入未知參數或超過一個參數
- **THEN** 腳本輸出錯誤用法至 stderr 並回傳 `exit 2`

### Requirement: Project Twin Rules Consistency Check

`verify-environment.sh` SHALL 檢查專案根目錄的 `CLAUDE.md` 與 `AGENTS.md` 內 `<!-- BEGIN HERDR-MULTI-AGENT-RULES -->` 至 `<!-- END HERDR-MULTI-AGENT-RULES -->` 受管規約區塊是否成對唯一且內容 SHA-256 一致；此項屬於執行路徑／規約失敗條件，不通過時須導致 `exit 1`。

#### Scenario: 雙生規則區塊一致
- **WHEN** 專案根目錄同時存在 `CLAUDE.md` 與 `AGENTS.md`，且兩者皆含唯一成對的 Herdr 規約標記並具備相同 SHA-256
- **THEN** 腳本回報 `ok`，不影響退出碼

#### Scenario: 規約標記缺漏或內容不一致
- **WHEN** 任一檔案缺少成對的開始／結束標記、標記重複／錯序，或兩檔受管區塊的 SHA-256 不一致
- **THEN** 腳本輸出 `drift: [E_RULE_DRIFT]` 並於結尾回傳 `exit 1`

#### Scenario: 缺少任一雙生規則檔
- **WHEN** 專案根目錄缺少 `CLAUDE.md` 或 `AGENTS.md`
- **THEN** 腳本輸出 `skip` 且不視為錯誤

### Requirement: Symlink Validity Check

`verify-environment.sh` SHALL 取本 repo `skills/*/`（含 `SKILL.md` 者）與 `~/.claude/skills/*` 中指向本 repo `skills/` 的 symlink 之聯集，逐一檢查 `~/.claude/skills/<name>` 狀態並回報 `ok`、`broken` 或 `missing`，絕不自動刪除失效 symlink。

#### Scenario: 所有 skill symlink 有效
- **WHEN** 聯集中每個 skill 在 `~/.claude/skills/<name>` 皆為有效 symlink 且目標存在
- **THEN** 腳本逐項回報 `ok`

#### Scenario: 失效或缺失的 symlink
- **WHEN** 某個指向本 repo 的 symlink 目標已不存在（例如 skill 已自 repo 移除或外接硬碟未掛載），或 repo 新增的 skill 尚未建立 symlink
- **THEN** 腳本分別標示 `broken`（且不刪除該 symlink）或 `missing`（提示執行 `./bootstrap/install.sh`）

### Requirement: Vendor Skills Verification

`verify-environment.sh` SHALL 掃描 `vendor/*/vendor.env`，檢查每個第三方 vendor skill 的本機來源目錄是否已還原、symlink 指向是否正確、git commit 是否包含 `VENDOR_PINNED_COMMIT`，以及預建檔案（若宣告 `VENDOR_BUNDLE_SHA256`）的 SHA-256 是否相符。

#### Scenario: Vendor skill 已還原且釘版與雜湊皆一致
- **WHEN** vendor 來源目錄存在、`~/.claude/skills/<VENDOR_SKILL_NAME>` 指向該來源、git 歷史包含鎖定 commit 且 bundle SHA-256 相符
- **THEN** 腳本回報 `ok` 且無額外告警

#### Scenario: Vendor 尚未還原、symlink 異常或釘版／雜湊漂移
- **WHEN** vendor 來源目錄不存在，或 symlink 指向過期／遭實體檔衝突／缺失，或未包含鎖定 commit，或 bundle SHA-256 與 `vendor.env` 不符
- **THEN** 腳本對應輸出 `not restored`、`stale`、`conflict`、`missing`、`pin outdated` 或 `bundle mismatch` 提醒（屬唯讀提示，不自動修復）

### Requirement: Rules Import Consistency Check

`verify-environment.sh` SHALL 檢查 `~/.claude/CLAUDE.md` 是否包含帶受管標記（`<!-- managed by ai-dev-workflow bootstrap -->`）的 `@import` 行，以及其路徑是否與目前 repo 實際位置一致。

#### Scenario: Import 行與目前 repo 路徑一致
- **WHEN** `~/.claude/CLAUDE.md` 包含指向目前 `REPO_ROOT/rules/CLAUDE.md` 的受管 `@import` 行
- **THEN** 腳本回報 `ok`

#### Scenario: Import 行過期或缺失
- **WHEN** 受管標記存在但路徑不符，或完全找不到受管 `@import` 行
- **THEN** 腳本分別回報 `stale` 或 `missing`，且不修改 `~/.claude/CLAUDE.md`

### Requirement: Codex and Antigravity Environment Synchronization Check

`verify-environment.sh` SHALL 分別針對 `~/.codex`（Codex 段）與 `~/.gemini`（Antigravity 段）執行唯讀檢查：目錄不存在時輸出 `skip`；存在時檢查所有 repo skill 是否已在 `~/.agents/skills/<name>` 正確建立指向本 repo 的 symlink，並比對目標全域規則檔（Codex 為 `~/.codex/AGENTS.md` 內之 `rules/CLAUDE.md` 與存在時的 `~/.agents/AGENTS.md`；Antigravity 為 `~/.gemini/GEMINI.md` 內之 `rules/CLAUDE.md`）的 SHA-256 受管區塊是否與來源檔一致（Antigravity 段另於 `~/.gemini/GEMINI.md` 超過 24,000 bytes 時輸出 `warn`）。

#### Scenario: 本機未安裝 Codex 或 Antigravity
- **WHEN** `~/.codex` 或 `~/.gemini` 目錄不存在
- **THEN** 對應段落輸出 `skip` 並略過該工具檢查

#### Scenario: Skill symlink 與受管區塊一致
- **WHEN** `~/.codex`（或 `~/.gemini`）存在、所有 repo skill 在 `~/.agents/skills/` 皆指向本 repo，且對應全域規則檔受管區塊的 SHA-256 與來源檔一致
- **THEN** 腳本於對應段落回報 `ok`

#### Scenario: Symlink 未連結或受管區塊過期／缺失
- **WHEN** 任一 repo skill 在 `~/.agents/skills/` 未指向本 repo，或 `~/.codex/AGENTS.md`／`~/.gemini/GEMINI.md` 缺少受管區塊／SHA-256 與來源檔不符
- **THEN** 腳本對應輸出 `not-linked`、`stale` 或 `missing` 並提示執行 `./bootstrap/install.sh`

### Requirement: Global Workspace Configuration Verification

`verify-environment.sh` SHALL 檢查 `~/.claude/workspace.yaml` 存在性與 `PyYAML` 可用性；若兩者皆備，須透過 `dispatch-tools.py services --workspace-file ~/.claude/workspace.yaml --json` 逐一驗證每個登錄 repo 的本機路徑存在性、讀取錯誤與派工單檔案存在性。

#### Scenario: Workspace 設定與各 repo 狀態正常
- **WHEN** `~/.claude/workspace.yaml` 存在、`PyYAML` 可載入，且 `dispatch-tools.py services` 列出之 repo 路徑與派工單皆存在
- **THEN** 腳本逐 repo 回報 `ok`

#### Scenario: Workspace 缺失、缺 PyYAML 或 repo 路徑／派工單異常
- **WHEN** `workspace.yaml` 不存在、`PyYAML` 未安裝、某 repo 路徑不存在、發生讀取錯誤、缺少派工單或 `services` 指令執行失敗
- **THEN** 腳本對應輸出 `missing`、`warn` 或 `skip`（嚴格模式 Python 失敗時）提示；此段屬於便利性檢查，不單獨導致一般模式 `exit 1`

### Requirement: Global Hook Script Copy Verification

`verify-environment.sh` SHALL 逐一以位元組比對（`cmp -s`）本 repo `hooks/` 下所有非 `*.md` 檔案與 `~/.claude/scripts/` 對應副本，並提示執行 `./tests/hook-behavior-probe.sh` 進行行為驗證；缺失或內容不同須導致 `exit 1`。

#### Scenario: 全域 hook 副本與 repo 一致
- **WHEN** `hooks/` 下每個非 `.md` 檔案在 `~/.claude/scripts/` 皆存在且內容逐位元組一致
- **THEN** 腳本回報所有檔案 `ok` 並輸出行為驗證提示

#### Scenario: 全域 hook 副本缺失或過期
- **WHEN** 任一非 `.md` hook 檔案在 `~/.claude/scripts/` 不存在或內容與 repo 不同
- **THEN** 腳本輸出 `missing` 或 `stale` 提示執行 `./bootstrap/install.sh`，並於結尾回傳 `exit 1`

### Requirement: Herdr Multi-Agent Environment Verification

`verify-environment.sh` SHALL 呼叫 `herdr/deploy.sh --check` 唯讀驗證 `~/.config/herdr-core/templates/` 下的角色範本（`rd-codex.md`，以及本機具備可執行 `agy` 時的 `rd-gemini.md`，經 `__HOME__` 佔位符代換後比對）、`~/.local/bin/` 下的 Herdr 工具副本（`~/.local/bin/agy-helper`，逐位元組比對且須具 `+x` 可執行權限），以及已退役檔（`~/.local/bin/hc-gemini`、退役清單中的舊版範本，與無 `agy` 時的 `rd-gemini.md`）是否無殘留；異常時須導致 `exit 1`。

#### Scenario: 本機未安裝 herdr-core
- **WHEN** `~/.local/bin/hc`（或 `HC_BIN`）不存在或不可執行
- **THEN** `herdr/deploy.sh --check` 輸出略過說明並回傳 `exit 0`，不影響整體退出碼

#### Scenario: 應部署範本與工具一致且無退役檔殘留
- **WHEN** `herdr-core` 已安裝、符合本機 `agy` 條件之應部署範本與渲染結果一致、`~/.local/bin/agy-helper` 與 repo 正本一致且具 `+x` 權限，且無任何退役檔或無 `agy` 下的 `rd-gemini.md` 殘留
- **THEN** 腳本回報 `ok`，不影響退出碼

#### Scenario: 範本或工具缺失／落差、缺執行權限、無 agy 殘留 rd-gemini 或殘留已退役檔
- **WHEN** 任一應部署範本缺失或與 repo 渲染結果不同、`~/.local/bin/agy-helper` 缺失／內容不同／缺少 `+x` 權限、無可執行 `agy` 時目標仍殘留 `rd-gemini.md`，或 `~/.local/bin/hc-gemini`／退役清單中的舊版範本仍殘留於本機
- **THEN** 腳本顯示落差／權限落差／殘留項目、提示執行 `./bootstrap/install.sh` 同步，並於結尾回傳 `exit 1`

### Requirement: Pinned Third-Party Tool Verification

`verify-environment.sh` SHALL 以唯讀文字解析（禁止 `source` 執行）讀取 `third_party/*/manifest.env` 的 `NAME`、`TARGET`、`SHA256`、`VERSION`，並以 `/usr/bin/shasum -a 256` 校驗 `~/.claude/<TARGET>` 是否存在且雜湊符合釘版值；缺欄、缺檔或漂移須導致 `exit 1`。

#### Scenario: 第三方釘版工具雜湊相符
- **WHEN** `manifest.env` 具備 `TARGET` 與 `SHA256`，且 `~/.claude/<TARGET>` 存在並具備相符 SHA-256
- **THEN** 腳本回報 `ok` 與版本資訊

#### Scenario: 釘版設定缺欄、檔案缺失或雜湊漂移
- **WHEN** `manifest.env` 缺少 `TARGET` 或 `SHA256`、目標檔案不存在或實測 SHA-256 與釘版值不符
- **THEN** 腳本輸出 `error`、`missing` 或 `drift`，並於結尾回傳 `exit 1`

### Requirement: Global Hook Registration Path and Required List Verification

`verify-environment.sh` SHALL 於 `~/.claude/settings.json` 存在時，使用 `python3`（`shlex` 拆解命令、`re.fullmatch` 比對 matcher，且不執行任何 hook 命令）驗證所有已註冊 `command` 型 hook 指向的腳本存在（直接執行的絕對路徑須具執行權限），並核對 14 項必要護欄註冊清單（`PreToolUse[Bash]`：`git-master-guard.sh`、`destructive-check.js`；`PostToolUse[Bash]`：`measurement-guard.sh`、`verify-check-hook.sh`、`context-monitor.sh`；`PostToolUse[Write]` 與 `PostToolUse[Edit]`：`ja-vocab-check-wrapper.sh`、`check-unicode-safety.js`、`context-monitor.sh`；`Stop[]`：`claims-gate.sh`；`SessionStart[startup]`：`onboarding-auto-detect.sh`；`SubagentStart[]`：`agent-model-note.sh`）；驗證失敗須導致 `exit 1`。

#### Scenario: 所有已註冊路徑有效且 14 項必要護欄皆已註冊
- **WHEN** `~/.claude/settings.json` JSON 格式正確、已註冊腳本皆存在且可執行（如適用），並涵蓋全部 14 項必要護欄事件／matcher／腳本
- **THEN** 腳本逐項回報 `ok`，不影響退出碼

#### Scenario: 路徑不存在、不可執行、缺漏必要註冊或 JSON 無法解析
- **WHEN** 已註冊腳本不存在或不可執行、缺少任一必要護欄註冊（輸出 `[E_HOOK_UNREGISTERED]`），或 `settings.json` 無法解析
- **THEN** 腳本輸出錯誤或缺失項目並於結尾回傳 `exit 1`

#### Scenario: 缺少 settings.json 但已部署 scripts 目錄
- **WHEN** `~/.claude/settings.json` 不存在但 `~/.claude/scripts` 存在
- **THEN** 腳本輸出 `missing: [E_SETTINGS_MISSING]` 並於結尾回傳 `exit 1`

#### Scenario: 尚未部署全域 hook
- **WHEN** `~/.claude/settings.json` 與 `~/.claude/scripts` 皆不存在
- **THEN** 腳本輸出 `skip` 且不視為失敗

### Requirement: Git Clean Guard Verification

`verify-environment.sh` SHALL 檢查 `~/.local/bin/git` 是否為可執行檔且包含 `ai-dev-workflow git-clean-guard` 標記；若本機存在舊版 `~/.claude/skills/.git` repo 且未部署該墊片，須回報 `missing` 並導致 `exit 1`。

#### Scenario: 防護墊片已部署
- **WHEN** `~/.local/bin/git` 具執行權限且含 `ai-dev-workflow git-clean-guard` 標記
- **THEN** 腳本回報 `ok`

#### Scenario: 存在舊 skills repo 但未部署防護墊片
- **WHEN** `~/.claude/skills/.git` 存在，但 `~/.local/bin/git` 未部署本專案防護墊片
- **THEN** 腳本輸出 `missing` 並於結尾回傳 `exit 1`

#### Scenario: 本機無舊 skills repo
- **WHEN** 防護墊片未部署且 `~/.claude/skills/.git` 不存在
- **THEN** 腳本輸出 `skip` 且不影響退出碼

### Requirement: Optional Tools and Node.js Path Health Check

`verify-environment.sh` SHALL 檢查選用工具 `rtk` 是否存在於 `PATH`，並依序檢查目前 `PATH` 上所有去重後的 `node` 執行檔版本是否達 `>= 18`；於存在 `/usr/libexec/path_helper` 的系統上，須額外在最小 PATH 環境下檢查 `node` 可用性與主版本是否達 `>= 18`。此類檢查屬便利性提示，不得導致 `exit 1`。

#### Scenario: rtk 與各路徑 Node.js 皆符合條件
- **WHEN** `rtk` 可執行、目前 `PATH` 的 `node`（與最小 PATH 的 `node`，如適用）主版本皆 `>= 18`
- **THEN** 腳本逐項輸出 `ok` 並標註 `PATH` 順位

#### Scenario: rtk 缺失或 Node.js 缺失／低於 18
- **WHEN** `rtk` 未安裝、`PATH` 或最小 PATH 找不到 `node`，或任一 `node` 主版本低於 18
- **THEN** 腳本輸出 `warn` 說明風險與修復建議，但不改變退出碼

### Requirement: Working Tree State Check

`verify-environment.sh` SHALL 於 `${REPO_ROOT}/.git` 目錄存在時檢查 repo 工作樹狀態，回報 `clean` 或 `dirty`。

#### Scenario: 工作樹乾淨
- **WHEN** repo 沒有未提交的變更
- **THEN** 腳本回報 `clean`

#### Scenario: 工作樹有未提交變更
- **WHEN** repo 存在未提交的變更
- **THEN** 腳本回報 `dirty`（提示性質，不導致 `exit 1`）

### Requirement: Workflow Version Status Output

`verify-environment.sh` SHALL 輸出目前 workflow repo 目錄名稱、短版 git revision（`HEAD`）與最近可達 tag；若無可達 tag 須明確輸出 `unreleased`。

#### Scenario: HEAD 有可達 tag
- **WHEN** 目前 `HEAD` 可經由 `git describe --tags` 解析出 tag
- **THEN** 腳本輸出 repo 名稱、短版 revision 與該 tag

#### Scenario: HEAD 無可達 tag
- **WHEN** 目前 `HEAD` 沒有任何可達 git tag
- **THEN** 腳本輸出 repo 名稱、短版 revision 與 `unreleased`

### Requirement: Exit Code Contract

`verify-environment.sh` SHALL 嚴格區分「執行路徑與安全護欄失敗」與「便利性提示」的退出碼契約，使自動化與人工檢查能穩定判定環境健康度。

#### Scenario: 執行路徑或護欄檢查失敗
- **WHEN** 以下任一檢查失敗：專案雙生規則（`rule_bad`）、全域 hook 腳本副本（`hooks_bad`）、第三方釘版工具（`tp_bad`）、全域 hook 註冊路徑與必要清單（`hook_paths_bad`）、`git clean` 防護墊片（`guard_bad`）、Herdr 多代理執行環境（`herdr_bad`），或 `--strict-python` 模式下的專案 Python 檢查（`strict_python_bad`）
- **THEN** 腳本輸出失敗彙總訊息並回傳 `exit 1`

#### Scenario: 僅便利性檢查出現提示
- **WHEN** 所有執行路徑與護欄檢查（以及啟用時的嚴格 Python 檢查）皆通過，但一般模式缺 `PyYAML`、`workspace.yaml` 缺失或 repo 路徑異常、skill／vendor／Codex symlink 提示、`@import` 提示、`rtk` 缺失、`Node.js` 版本告警或工作樹 `dirty`
- **THEN** 腳本完整輸出所有診斷提示並回傳 `exit 0`

#### Scenario: 參數錯誤
- **WHEN** 傳入未知選項或多餘參數
- **THEN** 腳本不執行檢查並立即回傳 `exit 2`
