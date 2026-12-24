# post-merge-notification Specification

## Purpose

定義 `scripts/hooks/post-merge` 的唯讀提醒契約：在 `git pull`／合併完成後，檢查拉取範圍內的 `skills/` 目錄、vendor 宣告與 patch、`rules/CLAUDE.md`、全域 hook 腳本與 Herdr 執行環境變動，同時偵測本機狀態漂移（skill symlink、hook 副本、舊 `~/.claude/skills/` git repo tracked 變動、Herdr 環境落差）與版本契約「必須打 tag」條件，僅輸出行動提醒且不執行任何寫入操作。

## Requirements

### Requirement: Read-Only Hook Behavior

`scripts/hooks/post-merge` SHALL 僅讀取 git 狀態與本機檔案系統資訊並輸出提醒文字；它不得建立、修改或刪除任何 symlink、腳本、設定檔或 git tag，且執行結束一律回傳 `exit 0`。

#### Scenario: 偵測到變動或漂移時維持唯讀
- **WHEN** hook 偵測到拉取差異、本機漂移或應打 tag 條件
- **THEN** hook 僅輸出對應提醒與建議指令，不修改 `~/.claude/`、`~/.codex/`、`~/.config/herdr-core/` 或 repo 內任何檔案與 tag，並以 `exit 0` 結束

#### Scenario: 無任何變動或漂移
- **WHEN** 拉取前後無需提醒的變動且本機狀態皆與 repo 一致
- **THEN** hook 保持安靜不輸出噪音並以 `exit 0` 結束

### Requirement: Directory-Diff Based Skill Change Detection

`post-merge` hook SHALL 以 `git ls-tree --name-only` 比對 `HEAD@{1}:skills` 與 `HEAD:skills` 的頂層項目差異，偵測 skill 目錄的新增或移除，而不以既有 skill 目錄內的檔案內容變更作為此項提醒條件。

#### Scenario: 拉取新增或移除 skill 目錄
- **WHEN** `git pull` 在 `skills/` 下新增或移除目錄
- **THEN** hook 列出 `+ 新增`／`- 移除` 項目並提醒執行 `./bootstrap/install.sh` 同步 symlink

#### Scenario: 僅修改既有 skill 內容
- **WHEN** `git pull` 僅修改既有 skill 目錄內的檔案而未增減 `skills/` 頂層項目
- **THEN** hook 不輸出 skill 目錄結構變動提醒

### Requirement: Vendor, Rules, Hooks, and Herdr Pull-Diff Notifications

`post-merge` hook SHALL 比對 `HEAD@{1}` 至 `HEAD` 的檔案差異，於以下 4 類受管來源有變動時輸出對應的同步與驗證提醒：
1. `vendor/*/vendor.env` 或 `vendor/*/patches/*`
2. `rules/CLAUDE.md`（於 `~/.codex` 或 `~/.gemini` 任一存在時提醒同步對應的 `~/.codex/AGENTS.md`／`~/.gemini/GEMINI.md`）
3. `hooks/` 下非 `hooks/*.md` 的全域 hook 腳本
4. `herdr/` 下排除頂層 `herdr/README.md` 的檔案（涵蓋 `herdr/templates/*.md` 與 `herdr/deploy.sh`）

#### Scenario: Vendor 宣告或 patch 變動
- **WHEN** `HEAD@{1}..HEAD` 修改了 `vendor/*/vendor.env` 或 `vendor/*/patches/*`
- **THEN** hook 列出變動檔案並提醒執行 `./bootstrap/install.sh --with-vendors` 與 `./scripts/verify-environment.sh`

#### Scenario: Rules 變動且本機安裝了 Codex 或 Antigravity
- **WHEN** `~/.codex` 或 `~/.gemini` 任一存在且 `HEAD@{1}..HEAD` 修改了 `rules/CLAUDE.md`
- **THEN** hook 提醒執行 `./bootstrap/install.sh` 同步對應存在的 `~/.codex/AGENTS.md`／`~/.gemini/GEMINI.md`

#### Scenario: Rules 變動但本機未安裝 Codex 與 Antigravity
- **WHEN** `~/.codex` 與 `~/.gemini` 皆不存在且 `HEAD@{1}..HEAD` 修改了 `rules/CLAUDE.md`
- **THEN** hook 不輸出受管規則副本同步提醒

#### Scenario: 全域 hook 腳本變動與純文件排除
- **WHEN** `HEAD@{1}..HEAD` 修改了 `hooks/` 下的非 `.md` 檔案
- **THEN** hook 列出變動腳本並提醒執行 `./bootstrap/install.sh` 與 `./tests/hook-behavior-probe.sh`
- **WHEN** `HEAD@{1}..HEAD` 僅修改 `hooks/*.md`
- **THEN** hook 不輸出全域 hook 腳本變動提醒

#### Scenario: Herdr 執行環境變動與頂層 README 排除
- **WHEN** `HEAD@{1}..HEAD` 修改了 `herdr/templates/*.md` 或 `herdr/deploy.sh`
- **THEN** hook 列出變動檔案並提醒執行 `./bootstrap/install.sh` 同步 Herdr 執行環境
- **WHEN** `HEAD@{1}..HEAD` 僅修改 `herdr/README.md`
- **THEN** hook 不輸出 Herdr 變動提醒

### Requirement: Local Drift Detection

`post-merge` hook SHALL 於每次合併後獨立檢查 4 項本機狀態漂移（不依賴本次 pull 是否改動對應路徑）：
1. **Herdr 環境漂移**：呼叫 `herdr/deploy.sh --check` 偵測範本缺失／落差或退役檔 `~/.local/bin/hc-gemini` 殘留。
2. **Skill symlink 健全度**：當 `~/.claude/skills` 存在時，檢查每支 `skills/*/SKILL.md` 對應之 symlink 是否缺失、指向錯誤、目標不存在或遭實體檔／目錄取代。
3. **全域 hook 副本一致性**：當 `hooks/` 與 `~/.claude/scripts` 皆存在時，以 `cmp -s` 檢查所有非 `*.md` 腳本是否缺失或與 repo 內容不同。
4. **舊 `~/.claude/skills/` git repo tracked 變動**：當 `~/.claude/skills/.git` 存在時，執行 `git status --porcelain --untracked-files=no`，僅針對已追蹤檔案的未提交變動輸出筆數與前 5 筆警告（忽略未追蹤的本機專屬 skill）。

#### Scenario: 本機四項狀態皆與 repo 一致
- **WHEN** Herdr 檢查通過（或未安裝 `hc`）、所有 repo skill symlink 指向正確且目標存在、`~/.claude/scripts/` 副本與 `hooks/` 一致，且舊 `~/.claude/skills/` repo 無 tracked 變動
- **THEN** hook 不輸出任何本機漂移警告

#### Scenario: Herdr 環境有落差或退役檔殘留
- **WHEN** `herdr/deploy.sh --check` 回傳非零（範本不同／缺失或殘留 `~/.local/bin/hc-gemini`）
- **THEN** hook 轉印檢查輸出並提醒執行 `./bootstrap/install.sh` 同步

#### Scenario: Skill symlink 異常或 hook 副本落後
- **WHEN** 任一 repo skill 的 symlink 缺失／指向錯誤／目標不存在／遭實體覆蓋，或任一非 `.md` hook 副本缺失／內容不同
- **THEN** hook 逐項列出異常並提醒執行 `./bootstrap/install.sh` 修復（hook 異常另提醒跑 `./tests/hook-behavior-probe.sh`）

#### Scenario: 舊 skills git repo 存在未提交 tracked 變動
- **WHEN** `~/.claude/skills/.git` 存在且有未提交的 tracked 變動
- **THEN** hook 輸出受影響筆數與最多前 5 筆清單，警告可能影響 symlink；若僅有未追蹤（untracked）檔案則不告警

### Requirement: Version Contract Mandatory Tag Reminder

`post-merge` hook SHALL 檢查目前 live 版本（`HEAD`）與 repo tag 的對齊狀態（支援以 `AI_DEV_WORKFLOW_VERSION_REPO` 覆寫目標 repo 供測試隔離）。當 repo 尚未有任何 tag，或 `HEAD@{1}..HEAD` 觸及任一必打 tag 條件且 `HEAD` 未落在精確 tag 上時，hook 須輸出補打 tag 提醒；純文件變更則保持安靜。

必打 tag 觸發條件包含以下 7 類：
1. 新增／刪除 skill（`--diff-filter=AD`：`skills/*/SKILL.md`、`.agents/skills/*/SKILL.md`）
2. `bootstrap/install.sh` 或 `scripts/verify-environment.sh` 變更
3. `rules/CLAUDE.md` 主檔內容變更
4. Hook 行為變更（`hooks/` 排除 `hooks/*.md`、`scripts/hooks/` 排除 `scripts/hooks/*.md`）
5. Skill 行為契約變更（`--diff-filter=AM`：`skills/` 排除 `**/*.md` 與 `**/*.template`；加上 `--diff-filter=M`：`skills/**/SKILL.md`、`.agents/skills/**/SKILL.md`）
6. 其他流程腳本行為變更（`scripts/` 排除 `**/*.md`、`scripts/hooks/**`、`scripts/verify-environment.sh`）
7. Herdr 執行環境行為變更（`herdr/` 排除 `herdr/README.md`）

#### Scenario: Repo 尚未建立任何 tag
- **WHEN** `HEAD` 找不到任何可達 tag（`git describe --tags --abbrev=0` 為空）
- **THEN** hook 提醒補建初始 tag（例如 `git tag -a v1.0 -m "..."`）

#### Scenario: 觸及必打 tag 條件且 HEAD 不在 tag 上
- **WHEN** `HEAD@{1}..HEAD` 命中上述任一必打條件，且 `HEAD` 沒有精確對應的 tag
- **THEN** hook 列出命中的條件與檔案、顯示最近 tag 與領先 commit 數，並提醒補打 annotated tag

#### Scenario: 觸及必打條件但 HEAD 已在 tag 上，或僅有純文件變動
- **WHEN** `HEAD` 正好位於某個 tag 上，或 `HEAD@{1}..HEAD` 僅修改 `docs/`、`README.md`、`openspec/` 等純文件而未命中任何必打條件
- **THEN** hook 不輸出補打 tag 提醒
