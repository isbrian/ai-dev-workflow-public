---
type: spec
name: skill-vs-plugin 對照表
target: docs/skill-vs-plugin.md
generated_at: 2026-08-24_1130
task_id: T-082
related: todo/todo.md（僅存於私有 repo）, [./verify-spec.md](verify-spec.md), [./report-simplify-spec.md](report-simplify-spec.md)
---

# skill-vs-plugin 對照表

> **本檔任務**：盤點本地 skill 與已安裝 plugin（superpowers、ralph-loop）的觸發詞，識別重疊與決策建議。
> **產出時機**：T-082（2026-08-24，週期 2 入口）
> **後續動作**：T-087（plugin 套件功能盤點）會基於本表決定 fork / 保留 / 移除

## 一、定義

| 概念 | 觸發方式 | 載入時機 | 來源 |
|------|---------|---------|------|
| **本地 skill** | Skill tool 呼叫名稱（如 `dispatch-task-execution`） | 使用者明確指定 | `~/.claude/skills/{name}/SKILL.md` |
| **Plugin skill** | Skill tool 呼叫名稱（含前綴，如 `superpowers:brainstorming`） | 使用者明確指定 | `~/.claude/plugins/cache/{marketplace}/{plugin}/{version}/skills/{name}/SKILL.md` |
| **Plugin command** | `/command-name`（如 `/ralph-loop:help`） | 使用者輸入 `/` 觸發 | `~/.claude/plugins/cache/{marketplace}/{plugin}/{version}/commands/{name}.md` |

### 觸發詞前綴規則

| 前綴 | 解析為 |
|------|--------|
| `superpowers:*` | 已安裝的 `superpowers@claude-plugins-official` 套件 skill |
| `ralph-loop:*` | 已安裝的 `ralph-loop@claude-plugins-official` 套件 command |
| 無前綴 | 本地 skill（`~/.claude/skills/{name}/`） |

## 二、統計

| 類型 | 數量 | 來源 |
|------|------|------|
| 本地 skill | 55 | `~/.claude/skills/*/SKILL.md` |
| Plugin skill（superpowers） | 17 | `claude-plugins-official/superpowers/5.0.6/skills/*` |
| Plugin command（superpowers, deprecated）| 3 | `commands/brainstorm.md`、`execute-plan.md`、`write-plan.md`（v5.0.6 起已標 deprecated，指向對應 skill） |
| Plugin command（ralph-loop） | 3 | `commands/help.md`、`cancel-ralph.md`、`ralph-loop.md` |
| **總觸發詞** | **78** | — |

> **2026-09-22 重新盤點**：本地 skill 實測為 55（前值 50 已落後）。差異來源：漏列 `aspnet-core-patterns`、`control-plane-drift-diagnose`、`html-report`、`verification-before-completion` 共 4 個；誤列 `openspec` 1 個（該目錄僅含一份 audit report，無 `SKILL.md`，非有效 skill）；本次新增 `document-generation`、`ui-design-zh` 2 個。
> 盤點指令：`find -L ~/.claude/skills -maxdepth 2 -name SKILL.md -type f | wc -l`
> ⚠️ plugin 側（17 + 3 + 3）本次未重新驗證，沿用前值。

```mermaid
pie title skill / plugin 觸發詞分布（總 78）
    "本地 skill" : 55
    "superpowers skill" : 17
    "superpowers command (deprecated)" : 3
    "ralph-loop command" : 3
```

> **工單描述對照**：T-082 原描述寫「60 skill × 4 plugin 觸發詞」——2026-09-22 盤點為 72 個 skill（55 本地 + 17 plugin）+ 6 個 plugin command（3 deprecated + 3 ralph-loop）。本表以實際盤點為準。
> （T-082 當時記錄為 50 本地，該值已於 2026-09-22 校正——見上方重新盤點說明。）

### 2-1 新增／刪除 skill 的必做步驟

本表會漂移，是因為以下步驟沒有寫在任何地方。新增 skill 時**只建 `SKILL.md` 不會生效也不會被記錄**：

1. **建 symlink** —— `~/.claude/skills/*` 全是指向本 repo 的 symlink，沒建就不會載入：

   ```bash
   ln -s <專案目錄>/ai-dev-workflow/skills/<name> ~/.claude/skills/<name>
   ```

2. **同步本表** —— §2 統計的「本地 skill」數、「總觸發詞」數、mermaid pie 數值（共三處），以及 §5-1 觸發詞表（依字母序插入）。

3. **驗證一致** —— diff 應為空：

   ```bash
   cd <專案目錄>/ai-dev-workflow
   find -L ~/.claude/skills -maxdepth 2 -name SKILL.md -type f \
     | while read f; do basename "$(dirname "$f")"; done | sort -u > /tmp/a.txt
   sed -n '/### 5-1/,/### 5-2/p' docs/specs/skill-vs-plugin.md \
     | grep -oE '^\| [a-z0-9-]+ \|' | sed 's/^| //; s/ |$//' | sort -u > /tmp/b.txt
   comm -3 /tmp/a.txt /tmp/b.txt
   ```

> ⚠️ 計數必須用 `-name SKILL.md` 過濾，不可直接數目錄——`~/.claude/skills/` 下有 6 個目錄不是 skill：`openspec`、`schemas`、`scripts`、`templates`、`workflows`、`zh-TW`。
> 另 `html-report` 是本地獨立目錄、非 symlink，不在本 repo 內。

## 三、重疊清單

### 3-1 完全同名（同觸發詞會被 plugin 覆蓋）

| 本地 skill | Plugin skill | 解析優先序（依載入時間） | 衝突處置 |
|-----------|------------|------------------------|----------|
| `openspec-apply` | `superpowers:openspec-apply` | 後安裝者勝出 | 衝突 ⚠️ |
| `openspec-archive` | `superpowers:openspec-archive` | 同上 | 衝突 ⚠️ |
| `openspec-proposal` | `superpowers:openspec-proposal` | 同上 | 衝突 ⚠️ |

> **現況觀察**（2026-08-24）：superpowers v5.0.6 安裝於 2026-03-27，本地 skill 為手動維護。實測時兩者皆可呼叫，Claude Code 取**先載入者**。建議統一為本地版（見 §四決策）。

### 3-2 功能重疊（不同名但解決類似問題）

| 本地 skill | 對應 plugin skill | 重疊度 | 差異 |
|-----------|-----------------|--------|------|
| `dispatch-task-execution` | `superpowers:executing-plans`<br/>`superpowers:subagent-driven-development` | 🟡 中 | dispatch 走 `todo/todo.md` 派工；executing-plans 走 plan 檔 |
| `brainstorm` | `superpowers:brainstorming` | 🟢 高 | 兩者皆強調「動手前先發想」；dispatch SOP 主要在 dispatch 中 |
| `code-review` | `superpowers:requesting-code-review`<br/>`superpowers:receiving-code-review` | 🟡 中 | code-review 偏審查端，requesting/receiving 偏流程端 |
| `grilling` / `grill-me` / `grill-with-docs` / `integrating-grill-workflow` | `superpowers:brainstorming` | 🟢 高 | grill 系列為 brainstorming 的本地強化版（4 個子 skill 對應 4 種場景）|
| `document-coauthoring` | `superpowers:brainstorming` | 🟡 中 | document-coauthoring 偏文件共筆；brainstorming 偏設計發想 |

### 3-3 Plugin 獨有（本地未對應）

| Plugin skill | 功能 | 是否需 fork |
|------------|------|------------|
| `superpowers:using-superpowers` | Skill 系統入口規則 | ⏭ 不 fork（純流程性）|
| `superpowers:using-git-worktrees` | Git worktree SOP | ⏭ 不 fork（不常用）|
| `superpowers:test-driven-development` | TDD 嚴格流程 | ⏭ 觀察中（維護者偏 Ponytail 極簡）|
| `superpowers:systematic-debugging` | 系統化除錯 | ⏭ 觀察中 |
| `superpowers:verification-before-completion` | 完成前自驗 | ✅ **建議 fork**（極簡派也該有最低自驗）|
| `superpowers:writing-plans` | 寫 plan 流程 | ⏭ 不 fork（dispatch 已涵蓋）|
| `superpowers:writing-skills` | 寫 skill SOP | ⏭ 觀察中（未來如大量自寫 skill 可 fork）|
| `superpowers:dispatching-parallel-agents` | 平行 agent 派工 | ⏭ 觀察中 |
| `superpowers:finishing-a-development-branch` | 分支收尾 | ⏭ 不 fork（dispatch 涵蓋）|
| `superpowers:requesting-code-review` | 請求審查 | ⏭ 不 fork（code-review 已涵蓋）|
| `superpowers:receiving-code-review` | 接收審查 | ⏭ 不 fork（code-review 已涵蓋）|

### 3-4 本地獨有（plugin 沒有對應）

| 本地 skill | 功能類別 | 是否要收進 plugin |
|-----------|---------|------------------|
| `dispatch-task-execution` | 派工 SOP（核心）| ⏭ 不進（過於本機客製）|
| `create-report` | 進度報告 | ⏭ 不進 |
| `pr-merge` | Auto-Merge 流程 | ⏭ 不進 |
| `dual-review` | 雙 AI 對抗審查 | ⏭ 不進（自創機制）|
| `document-output-standards` | 文件輸出標準 | ⏭ 不進 |
| `webapp-testing` | Playwright 視覺驗收 | ⏭ 不進（環境依賴）|
| `app-*`、`cli-*`、`cloudflare-*`、`config-*`、`deploy`、`memory-*`、`permission-*`、`plugin-*`、`runtime-*`、`server-*`、`session-*`、`skill-*`、`spectrum-video`、`system-design-primer`、`tech-stack-decision`、下游專案 C 部署類、`youtube-upload`、`oauth-implementation`、`mcp-implementation`、`prompt-*`、`grill-*`、`openspec`、`backlog*`、`codebase-memory`、`domain-modeling`、`document-coauthoring`、`karpathy-guidelines`、`lofi-spectrum-video`、`apps-script-data-endpoint`、`api-client-design`、`rewrite-regression-checklist` | 各類業務導向 | ⏭ 全不進（皆為個人/工作流客製）|

## 四、決策建議

### 4-1 衝突項處理（3 組 openspec）

| 觸發詞 | 建議保留 | 理由 |
|--------|---------|------|
| `openspec-apply` | **本地版** | 本地版已整合 dispatch SOP；plugin 版獨立運作。fork 行為不便，採本地覆蓋 |
| `openspec-archive` | **本地版** | 同上 |
| `openspec-proposal` | **本地版** | 同上 |

**操作**：在本地 skill 的 `description` 開頭加 `[overrides superpowers:*]` 標記，提示讀者選擇本地版。

### 4-2 Plugin 獨有項處理

| 動作 | 對象 | 工時 |
|------|------|------|
| ✅ **Fork** | `verification-before-completion` → 整合進 `dispatch-task-execution` 收尾流程 | 0.5h |
| ⏸ **觀察** | test-driven-development、systematic-debugging、writing-skills、dispatching-parallel-agents | 待 1-2 月使用後決定 |
| ⏭ **跳過** | using-superpowers、using-git-worktrees、writing-plans、finishing-a-development-branch、requesting/receiving-code-review（本地已涵蓋）| — |

### 4-3 功能重疊項處理

| 本地 | Plugin | 建議 |
|------|--------|------|
| `dispatch-task-execution` | `superpowers:executing-plans` | **本地優先**（dispatch 是專案核心）|
| `brainstorm` | `superpowers:brainstorming` | **本地優先**（整合 grill-me）|
| `code-review` | `superpowers:requesting-code-review` | **本地優先**（已涵蓋審查端）|
| `grill-*` 系列 | `superpowers:brainstorming` | **本地優先**（4 場景分流）|
| `document-coauthoring` | `superpowers:brainstorming` | **兩者並存**（不同場景）|

## 五、觸發詞彙總表

### 5-1 本地 skill（50）

| Skill | 觸發詞 | 簡述 |
|-------|--------|------|
| api-client-design | `api-client-design` | Multi-provider API client patterns |
| apps-script-data-endpoint | `apps-script-data-endpoint` | Google Apps Script 後端 |
| aspnet-core-patterns | `aspnet-core-patterns` | ASP.NET Core 8 DI / 中介軟體 |
| backlog | `backlog` | Backlog API 操作 |
| backlog-operations | `backlog-operations` | Backlog 規則 |
| brainstorm | `brainstorm` | 實作前發想 |
| cli-commands-architecture | `cli-commands-architecture` | CLI 架構 |
| cloudflare-api-ops | `cloudflare-api-ops` | Cloudflare API |
| code-review | `code-review` | git diff 審查 |
| codebase-memory | `codebase-memory` | 知識圖譜 |
| config-architecture | `config-architecture` | 設定管理 |
| control-plane-drift-diagnose | `control-plane-drift-diagnose` | 派工控制面偏移診斷 |
| create-report | `create-report` | 進度報告 |
| deploy | `deploy` | 部署 SOP |
| dispatch-task-execution | `dispatch-task-execution` | 派工 SOP（核心）|
| document-coauthoring | `document-coauthoring` | 文件共筆 |
| document-generation | `document-generation` | 實體檔案產製（PPTX / HTML）|
| document-output-standards | `document-output-standards` | 文件標準 |
| domain-modeling | `domain-modeling` | 領域模型 |
| dual-review | `dual-review` | 雙 AI 對抗審查 |
| grill-me | `grill-me` | 訪談強化計畫（無文件）|
| grill-with-docs | `grill-with-docs` | 訪談 + 建文件 |
| grilling | `grilling` | 訪談壓力測試 |
| html-report | `html-report` | JSON IR → 互動圖表 HTML（`disable-model-invocation`）|
| integrating-grill-workflow | `integrating-grill-workflow` | grill-me 整合 |
| karpathy-guidelines | `karpathy-guidelines` | LLM coding 行為準則 |
| lofi-spectrum-video | `lofi-spectrum-video` | Lo-Fi 頻譜影片 |
| mcp-implementation | `mcp-implementation` | MCP 模式 |
| memory-compress | `memory-compress` | 記憶瘦身 |
| oauth-implementation | `oauth-implementation` | OAuth 2.0 PKCE |
| openspec-apply | `openspec-apply` | OpenSpec 實作 |
| openspec-archive | `openspec-archive` | OpenSpec 歸檔 |
| openspec-proposal | `openspec-proposal` | OpenSpec 提案 |
| permission-architecture | `permission-architecture` | 權限設計 |
| plugin-architecture | `plugin-architecture` | Plugin 設計 |
| pr-merge | `pr-merge` | Auto-Merge |
| prompt-blueprint | `prompt-blueprint` | Prompt 結構化 |
| prompting-best-practices | `prompting-best-practices` | Prompting 官方知識 |
| prompting-review | `prompting-review` | Prompt 健檢 |
| prompting-template | `prompting-template` | Prompt 模板 |
| rewrite-regression-checklist | `rewrite-regression-checklist` | 重構驗證 |
| runtime-tools-architecture | `runtime-tools-architecture` | Runtime 設計 |
| server-daemon-architecture | `server-daemon-architecture` | Server / Daemon |
| session-compaction-architecture | `session-compaction-architecture` | 對話狀態管理 |
| skill-orchestration | `skill-orchestration` | Skill workflow 編排 |
| spectrum-video | `spectrum-video` | 頻譜影片 |
| system-design-primer | `system-design-primer` | 系統設計分析 |
| tech-stack-decision | `tech-stack-decision` | 技術選型 |
| 下游專案 C API 部署 | `proj-c-react-api-deploy` | API 部署 |
| 下游專案 C 前端部署 | `proj-c-react-frontend-deploy` | 前端部署 |
| ui-design-zh | `ui-design-zh` | 中文排版 + AI slop 檢查 |
| verification-before-completion | `verification-before-completion` | 完成前驗證（`[overrides superpowers:*]`）|
| webapp-testing | `webapp-testing` | Playwright 測試 |
| youtube-upload | `youtube-upload` | YouTube 上傳 |

### 5-2 Plugin skill（17 + 3 deprecated commands）

| 觸發詞 | 類型 | 對應本地 |
|--------|------|---------|
| `superpowers:brainstorming` | skill | brainstorm（重疊）|
| `superpowers:dispatching-parallel-agents` | skill | — |
| `superpowers:executing-plans` | skill | dispatch-task-execution（重疊）|
| `superpowers:finishing-a-development-branch` | skill | pr-merge（重疊）|
| `superpowers:openspec-apply` | skill | openspec-apply（同名）|
| `superpowers:openspec-archive` | skill | openspec-archive（同名）|
| `superpowers:openspec-proposal` | skill | openspec-proposal（同名）|
| `superpowers:receiving-code-review` | skill | code-review（重疊）|
| `superpowers:requesting-code-review` | skill | code-review（重疊）|
| `superpowers:subagent-driven-development` | skill | dispatch-task-execution（重疊）|
| `superpowers:systematic-debugging` | skill | — |
| `superpowers:test-driven-development` | skill | — |
| `superpowers:using-git-worktrees` | skill | — |
| `superpowers:using-superpowers` | skill | — |
| `superpowers:verification-before-completion` | skill | —（建議 fork）|
| `superpowers:writing-plans` | skill | dispatch-task-execution（重疊）|
| `superpowers:writing-skills` | skill | — |
| `superpowers:brainstorm` (deprecated) | command | brainstorm |
| `superpowers:execute-plan` (deprecated) | command | dispatch-task-execution |
| `superpowers:write-plan` (deprecated) | command | dispatch-task-execution |

### 5-3 ralph-loop commands（3）

| 觸發詞 | 功能 |
|--------|------|
| `ralph-loop:help` | 說明 |
| `ralph-loop:cancel-ralph` | 取消迴圈 |
| `ralph-loop:ralph-loop` | 啟動迴圈 |

## 六、決策流程圖

```mermaid
flowchart TD
    Start([新增 skill / plugin]) --> Check{是否與<br/>現有觸發詞<br/>重疊?}
    Check -->|否| Direct[直接採用]
    Check -->|是| Compare{功能差異?}
    Compare -->|本地更強| Local[保留本地版<br/>標 overrrides]
    Compare -->|plugin 更強| Fork[Fork 到本地<br/>加前綴 superpowers-*]
    Compare -->|功能互補| Both[兩者並存<br/>說明使用時機]
    Direct --> End([完成])
    Local --> End
    Fork --> End
    Both --> End
```

## 七、維護 SOP

### 7-1 新增 skill 前

1. 搜尋 `~/.claude/skills/` 與 `~/.claude/plugins/cache/` 是否有重疊
2. 若重疊，套用 §四 決策
3. 在本表 §五 加新 row

### 7-2 新增 plugin 前

1. 評估是否 fork 為本地 skill（避免依賴外部更新）
2. 若保留 plugin，更新 §3-3 與 §5-2
3. 每月檢視一次 plugin 版本（`installed_plugins.json`）

### 7-3 季度稽核

- 觸發詞 > 100 時啟動分群（如 `core:*`、`util:*`、`domain:*`）
- Plugin 更新後重跑 §3 比對
- 本表 frontmatter `generated_at` 更新

## 八、不會做的事（YAGNI）

- ❌ 不為每個 plugin skill 寫對照說明頁（決策表已足）
- ❌ 不 fork「流程性」skill（using-superpowers、using-git-worktrees）
- ❌ 不在本表加超連結到每個 skill（§五 觸發詞即為導航）
- ❌ 不做 plugin 自動更新檢查（手動每月一次）

---

**最後更新**：2026-08-24（T-082 產出）
**下次審視**：T-087 完成後（套件盤點結論回填 §3-3）
**相關工單**：T-082（產出本表）、T-087（plugin 盤點）、T-084（dispatch v1.4.0 整合 verification-before-completion）
