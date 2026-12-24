# 開發者指南

本文件承接 [README.md](../README.md) 的開發、驗證、測試與版本契約細節，適用於維護本 repo 或提交 PR 的開發者。一般安裝與日常使用請見 [使用者指南](user-guide.md)。

## Python 開發工具環境（T-022）

文件 frontmatter 驗證、Dispatch workspace、Cycle Time 等需第三方 Python 套件的工具，統一使用本 repo 的 Python 3.11 專屬環境。先準備本機 Python 3.11 與 uv 0.9.2 以上版本，再從本 repo 根目錄明確執行：

```bash
env -u VIRTUAL_ENV -u UV_PROJECT -u UV_PROJECT_ENVIRONMENT uv sync --locked --python 3.11 --no-python-downloads --no-build
./scripts/verify-environment.sh --strict-python
.venv/bin/python -B skills/dispatch-task-execution/scripts/dispatch-tools.py test
```

直接與遞移依賴由 `pyproject.toml`、`uv.lock` 管理；`.venv/` 不納入版控。首次同步可能需要網路，已有完整套件快取時可加 `--offline`。若 `.venv` 已存在且來源不明，先確認其用途，不直接覆蓋。

跨專案使用時，請將解譯器與腳本均指定為 ai-dev-workflow 實際根目錄下的絕對路徑，不使用呼叫端專案的虛擬環境。原有單檔 Dispatch UI 標準庫模式仍可使用。

一般 `./scripts/verify-environment.sh` 維持原有系統 Python 與退出碼契約（相容範圍為退出碼與檢查項目；T-022 起額外有兩項可見變更：帶未知或多餘參數會以 exit 2 拒絕、缺 PyYAML 的提示改為指向本節）；`--strict-python` 額外檢查本 repo 的 Python 3.11、隔離性、鎖版一致性及依賴載入，缺失或漂移即回傳非零。嚴格檢查不安裝套件、不下載 Python、不改寫 lockfile 或虛擬環境（唯讀範圍以 `.venv`、`pyproject.toml`、`uv.lock` 為準）。每種失敗都有專屬錯誤代碼（`[E_VENV_MISSING]`、`[E_PY_VERSION]`、`[E_NOT_VENV]`、`[E_VENV_PATH]`、`[E_SITE_PACKAGES]`、`[E_LOCK_MISSING]`、`[E_UV_MISSING]`、`[E_UV_VERSION]`、`[E_UV_CHECK]`、`[E_IMPORT]`）。注意：嚴格檢查會執行 `.venv/bin/python`，來源不明的 `.venv` 請先確認再執行。預設 bootstrap 不會建立此環境；安全 Hooks、Workflow Mirror 與 vendor 繼續使用原有獨立執行環境。

回歸入口：`bash tests/python-environment-test.sh`，須先建立專案鎖版環境並具備離線套件快取；錯誤版本案例另需可用的非 3.11 Python。報表工具的 `task_id`／`id` 相容性：`.venv/bin/python -B tests/report-tools-test.py`（需含 PyYAML 的專案解譯器）。

## 環境驗證與 Hook 行為檢查

`verify-environment.sh` 是唯讀檢查，隨時可執行，用來確認這台機器的環境是否對齊 repo 目前版本。vendor 段除了 symlink，也會檢查 upstream 是否包含 `vendor.env` 的鎖定 commit（`pin outdated`），以及有宣告 `VENDOR_BUNDLE_SHA256` 的 vendor 其預建檔是否被改過（`bundle mismatch`）。

`hooks/` 是**全域 hook 腳本**（`~/.claude/scripts/`）的版控來源：`install.sh` 會部署過去（內容不同先備份），`verify-environment.sh` 會使用 `cmp` 逐位元組比對 hook 副本。**存在性檢查抓不到靜默失效**——2026-10-25 盤點時有三個 hook 腳本存在、設定可解析，實際卻早已不工作（詳見 [hooks/README.md](../hooks/README.md)）。所以行為級驗證要另外跑：

```bash
bash tests/run-all.sh --mode repo   # 隔離 HOME，測試 repo hook 原始碼
```

## Git Hooks（post-merge 與 pre-push）

此外，`post-merge` hook 會在 `git pull` 後唯讀檢查本機狀態（symlink 是否健全、hook 副本
是否落後、若 `~/.claude/skills/` 本身是 git repo 則檢查其工作樹是否乾淨、live 版本與 repo tag 是否對得上），
把「本機已偏離 repo」變成看得到
的事實——這是 2026-10-25～11-25 護欄靜默失效卻無人知情的主因。驗證見
[tests/post-merge-drift-check-test.sh](../tests/post-merge-drift-check-test.sh)。此測試會修改測試用 symlink、hook 副本及 Git 分支，必須在乾淨的隔離 clone 與臨時 HOME 執行，不得直接使用正式環境。

`pre-push` hook（[scripts/hooks/pre-push](../scripts/hooks/pre-push)）會在每次 `git push` 時將時間、remote、refs、工作目錄、關鍵環境變數與最多 6 層程序鏈（僅記 `pid` 與 `comm`，不記指令列參數）附加寫入 `$(git rev-parse --git-common-dir)/push-audit.log`（所有 worktree 共用）。任何失敗皆靜默略過並 exit 0，絕不阻擋推送；若 `.git/hooks/pre-push` 已存在且非指向本檔的 symlink，`install.sh` 會印警告而不覆蓋。

## Git 安全墊片（git-clean-guard）

只有當 `~/.claude/skills/` 本身是 git repo（例如舊版佈局，工作樹含未追蹤的本機 skill 與指向本 repo 的 symlink）時，`install.sh` 才會部署 git 安全墊片到 `~/.local/bin/git`（[scripts/guards/git-clean-guard.sh](../scripts/guards/git-clean-guard.sh)）；一般使用者不會部署。該墊片用來防止 `git clean -fdx` 無視 `.gitignore` 刪除未追蹤的本機 skill 與 symlink：只在「受保護的 `~/.claude/skills/` repo ＋ `git clean` ＋ 非 dry-run」時擋下並 exit 1，其他 git 呼叫原樣轉交。`verify-environment.sh` 同樣只在該條件成立時檢查墊片是否已部署（不見 → 報 missing 並 exit 1；否則略過）。

## third_party 釘版

`third_party/` 是**第三方工具**（非 skill）的釘版來源：實體檔案不進版控，改記錄上游
repo／commit／SHA-256，`verify-environment.sh` 會比對本機安裝的檔案是否仍是釘版版本
（漂移偵測）。目前收錄 `usage-statusline`（Claude Code 的 statusLine 腳本，
上游 [`aqua5230/usage`](https://github.com/aqua5230/usage)，AGPL-3.0）。
詳見 [third_party/README.md](../third_party/README.md)。

## 測試入口

全測請使用 [tests/run-all.sh](../tests/run-all.sh)，不要用萬用字元逐一執行測試腳本：

```bash
bash tests/run-all.sh                 # 預設 --mode repo：臨時 HOME 與隔離 clone
bash tests/run-all.sh --mode live     # 額外測本機部署，會寫入本機 hook 日誌
bash tests/run-all.sh --mode repo --strict  # 環境前置條件不足或 sandbox 限制略過也算失敗
bash tests/run-all.sh --help
```

`repo` 模式以專案原始碼為準，並將 hook 依賴複製到臨時 HOME，避免寫入真實 HOME 的日誌與狀態。需要專案依賴的 Python 套件會依序尋找本工作樹與主 worktree 的 `.venv/bin/python`，皆不存在時不退回系統 `python3`，而是明確略過並提示執行 `uv sync --locked`。當暫存目錄位在 repo 內（影響 `workflow-mirror`、`dispatch-tools`）或環境無法 bind `127.0.0.1`（影響 `dispatch-tools`）時，對應套件也會明確略過。加上 `--strict` 時，上述環境限制與 Python 環境契約套件的略過一律改判失敗。結尾列出通過／失敗／略過套件數（若有略過會附帶提醒行），任一失敗則 exit 1；錯誤參數 exit 2。

| 套件 | 測試內容與執行環境 |
|------|--------------------|
| [hook-behavior](../tests/hook-behavior-probe.sh) | 臨時 HOME，`HOOKS_DIR` 指向 repo hooks |
| [supply-chain](../tests/supply-chain-scan-test.sh) | 明確指定 repo 的供應鏈掃描器 |
| [git-clean-guard](../tests/git-clean-guard-test.sh) | `--repo-only`，所有 clean（含 dry-run、無參數）僅在自建沙盒；本機檢查只讀 |
| [herdr-deploy](../tests/herdr-deploy-test.sh) | 自建臨時 HOME 的部署與漂移測試 |
| [agy-helper](../tests/agy-helper-test.py) | `python3 -B -m unittest`，以假 `hc` 與臨時 git repo／worktree 測試 `herdr/bin/agy-helper` |
| [agents-dir-tracking](../tests/agents-dir-tracking-test.sh) | Codex 端目錄追蹤與雙生規則一致性 |
| [frontmatter-validator](../tests/frontmatter-validator-test.sh) | validator 行為與報告獨立盤點 |
| [hook-registration](../tests/hook-registration-test.sh) | 自建臨時 HOME 的 hook 註冊驗證 |
| [workflow-mirror](../tests/workflow-mirror-test.py) | `python3 -B -I -S`，鏡像隔離測試 |
| [ssd-offline-resilience](../tests/ssd-offline-resilience-test.py) | 模擬 SSD 離線，不卸載真實磁碟 |
| [report-tools](../tests/report-tools-test.py) | 報表工具契約與 ID 相容性 |
| [dispatch-tools](../skills/dispatch-task-execution/scripts/dispatch-tools.py) | `test` 自我測試 |
| [fragile-links](../skills/dispatch-task-execution/scripts/check-fragile-links.py) | `self-test` |
| [grilling](../skills/grilling/scripts/tests.py) | 訪談工具自我測試 |
| [frontmatter 實庫掃描](../skills/scripts/validate-frontmatter.py) | `skills`、`report`、`openspec` 分別計為一套件 |
| [python-environment](../tests/python-environment-test.sh) | 需 `.venv`、uv、離線套件快取與非 3.11 系統 Python |
| [post-merge-drift](../tests/post-merge-drift-check-test.sh) | 自動 clone、臨時 HOME、bootstrap 與含 REFERENCE.md 的舊 repo fixture |
| [pre-push-audit](../tests/pre-push-audit-test.sh) | 獨立 `mktemp -d` bare remote 與 worktree，驗證 pre-push 稽核紀錄、不可寫降級與不含 args |
| [statusline](../tests/statusline-test.sh) | 預設授權閘門輸出 `[SKIP]`，列入略過；明確授權且設定 `ALLOW_THIRD_PARTY_EXEC=1` 才執行第三方程式 |
| live 額外四套件 | 本機 hook（不帶 HOOKS_DIR）、本機供應鏈掃描器、本機 git guard 唯讀部署檢查、[verify-environment](../scripts/verify-environment.sh) `--strict-python` |

post-merge 測試直接呼叫時，必須同時滿足臨時 HOME 與 `AI_DEV_WORKFLOW_ISOLATED_CLONE=1`，否則 exit 2。請交由全測入口建立沙盒，勿在正式 repo 執行。入口使用目前 HEAD 的臨時 clone，並以未追蹤副本執行工作樹中最新的 post-merge 測試，讓未提交的安全修正也能驗證。臨時 HOME 沒有 settings.json，bootstrap 的護欄註冊警告屬預期，不在這個 HOME 執行 verify-environment。

### GitHub Actions CI

[.github/workflows/ci.yml](../.github/workflows/ci.yml) 在 `push`（`develop`、`main`）與 `pull_request`（目標 `develop`、`main`）時觸發，於 `macos-latest` 執行（僅授予 `permissions: contents: read`，所有第三方 Action 均以完整 40 字元 commit SHA 釘版）。CI 會以 `uv sync --locked --python 3.11 --no-build` 建立鎖版環境並設定 Node.js 24，再以一般模式（不加 `--strict`）執行 `bash tests/run-all.sh --mode repo`。

- **CI 涵蓋範圍（`--mode repo`）**：所有不依賴本機 `~/.claude` 與外接磁碟的可攜回歸套件（含 hooks 行為、供應鏈掃描、git-clean-guard、Herdr 部署、Codex 目錄追蹤、frontmatter 驗證與實庫掃描、workflow-mirror、SSD 離線韌性、報表／派工／訪談工具、post-merge 漂移與 pre-push 稽核）。
- **CI 預期略過項目**：`statusline`（預設授權閘門不執行未授權的第三方程式）與 `python-environment`（若 runner 缺少非 3.11 系統 Python 或離線快取條件）在 CI 上可能顯示 `[SKIP]`，屬預期行為。
- **僅限本機執行的測試（`--mode live`）**：`live` 模式額外驗證的四項本機部署套件（不帶 `HOOKS_DIR` 的本機 hook、本機供應鏈掃描器、本機 `git-clean-guard` 唯讀部署檢查、`scripts/verify-environment.sh --strict-python`），以及明確授權後的第三方 `statusline` 測試，皆依賴真實本機環境，只能在本機手動執行。

## Dispatch 自我測試

從 repo 根目錄執行 `python3 skills/dispatch-task-execution/scripts/dispatch-tools.py test`。截至 2026-11-30 本地維護複查，37 項測試全部通過（含新增的需求／規格欄位別名情境）；Skill 主檔與 [skills/dispatch-task-execution/REFERENCE.md](../skills/dispatch-task-execution/REFERENCE.md) 的測試計數已於 T-065 同步為 37 項。

## 版本

採用 git tag 語意化版本（`v1.0`、`v1.1`…）。`verify-environment.sh` 使用 `git describe --tags` 顯示目前版本：HEAD 正好位於 tag 時顯示 tag 名稱，後續提交則顯示如 `v1.4-4-gbe152ff` 的版本描述；無可達 tag 時顯示 `unreleased`。

**必須打 tag**（[設計文件](superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md)）：
新增／刪除 skill（含 `skills/*/SKILL.md` 與 `.agents/skills/*/SKILL.md`）、`install.sh` 或 `verify-environment.sh` 行為變更、`rules/CLAUDE.md` 主檔內容變更。
本 repo 另把下列「同樣的輸入會產生不同結果」的變動一併納入（**2026-11-26 裁決，v1.1 起生效**）：

- **hook 腳本行為變更**（`hooks/`、`scripts/hooks/`）——護欄改了，版本契約不該對它失明。
- **skill 行為契約變更**（`skills/**/SKILL.md` 的修改、`skills/` 下的 schema／腳本等非文件契約檔、
  以及 Codex 端 `.agents/skills/**/SKILL.md` 的修改）——
  skill 的 frontmatter、報告契約、驗證腳本一變，流程版本就變了。
- **其他流程腳本行為變更**（`scripts/` 下其餘腳本，例如 `scripts/guards/` 的 git clean 防護墊片）。
- **Herdr 執行環境行為變更**（`herdr/`，僅排除頂層 `herdr/README.md`）——`herdr/templates/*.md` 是部署正本與角色契約，必須打 tag。

**不打 tag**：純 typo、`README.md`／`docs/` 文件修改、`herdr/README.md` 純說明修改、根目錄 `templates/` 範本調整，
以及 `skills/` 底下的**純文件**（`REFERENCE.md`／`CHANGELOG.md`／`README.md`／`*.template`）——
說明不是契約。

判定準則一句話：**同樣的輸入，在兩個版本會不會產生不同的結果？** 會 → 該打 tag；
只改說明文字 → 不用。

`post-merge` hook 會在合併後比對本次變動是否命中上述「必須打 tag」條件、且 HEAD 不在任何
tag 上，符合就提醒補 tag（唯讀，不會自動建立 tag）。tag 打在 `develop` 系列分支，
`main` 的 tag 由維護者手動處理。
