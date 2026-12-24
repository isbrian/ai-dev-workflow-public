# Skill 遷移紀錄

更新時間：2026-09-01

依 [2026-09-01-ai-dev-workflow-repo-design.md](superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md) 「Skill 收錄判斷準則」的三題逐一核對 `~/.claude/skills/` 底下所有 skill：

1. 核心工作是否為「讀取專案資訊、產生報告、審查程式碼、管理工單」這類**跨專案通用的開發流程動作**？
2. 是否綁定**特定第三方帳號、API key、個人化檔名或設定**？
3. 是否要求**特定產品專案的目錄結構或技術棧**？

判定規則：2 或 3 命中一律留本機；只有 1 命中且 2、3 都不命中才進 repo。

## 已遷入 `skills/`（22 個）

內容已用 `rsync` 複製進 repo（保留原始檔案，尚未刪除 `~/.claude/skills/` 內的來源目錄，見下方「尚未執行」）。

| Skill | Q1 | Q2 | Q3 | 備註 |
|-------|:--:|:--:|:--:|------|
| code-review | 是 | 否 | 否 | 通用程式碼審查流程 |
| create-report | 是 | 否 | 否 | phase-level 進度報告產出 |
| dispatch-task-execution | 是 | 否 | 否 | 派工單執行核心流程；本 repo 全域預設 skill |
| document-coauthoring | 是 | 否 | 否 | 文件共筆流程 |
| document-output-standards | 是 | 否 | 否 | 文件輸出格式規範 |
| domain-modeling | 是 | 否 | 否 | 通用語言／領域模型建立 |
| dual-review | 是 | 否 | 否 | 雙 AI 對抗審查流程 |
| grill-me | 是 | 否 | 否 | 訪談式計畫強化 + 自動寫派工單 |
| grill-with-docs | 是 | 否 | 否 | 訪談 + ADR/術語表建檔 |
| grilling | 是 | 否 | 否 | 通用訪談壓力測試流程 |
| integrating-grill-workflow | 是 | 否 | 否 | grill-me 系列的專案整合流程，本身不綁定特定專案 |
| karpathy-guidelines | 是 | 否 | 否 | 通用編碼行為準則 |
| memory-compress | 是 | 否 | 否 | MEMORY.md 瘦身，Claude Code 通用機制 |
| pr-merge | 是 | 否 | 否 | 通用 PR/分支合併 SOP |
| prompt-blueprint | 是 | 否 | 否 | 通用 prompt 設計框架 |
| prompting-best-practices | 是 | 否 | 否 | 通用 prompting 知識 |
| prompting-review | 是 | 否 | 否 | 通用 prompt 審查 |
| prompting-template | 是 | 否 | 否 | 通用 prompt 範本引導 |
| rewrite-regression-checklist | 是 | 否 | 否 | 通用重構差分驗證 |
| tech-stack-decision | 是 | 否 | 否 | 通用技術選型框架 |
| verification-before-completion | 是 | 否 | 否 | 通用「完成前驗證」鐵律 |
| webapp-testing | 是 | 否 | 否 | Playwright 通用測試工具組，本地化版本不含特定範例網站 |

## 留在本機（`~/.claude/skills/`，未遷入）

| Skill | Q1 | Q2 | Q3 | 命中原因 |
|-------|:--:|:--:|:--:|---------|
| apps-script-data-endpoint | 是 | 是 | - | 綁定 Google Apps Script / Sheets / Drive 特定工具鏈 |
| backlog | 是 | 是 | - | 綁定特定 Backlog 帳號與 API |
| backlog-operations | 是 | 是 | - | 同上，依賴特定 Backlog 帳號的親擔當/狀態轉換規則 |
| cloudflare-api-ops | 是 | 是 | - | 綁定特定 Cloudflare 帳號／zone |
| codebase-memory | 是 | 是 | - | 索引已綁定特定專案（sonobuoy-cms、romancecar） |
| deploy | 是 | - | 是 | SOP 假設 PHP + OPcache 特定技術棧 |
| lofi-spectrum-video | - | 是 | - | 個人影片工具，非開發流程 |
| spectrum-video | - | 是 | - | 個人影片工具，非開發流程 |
| system-design-primer | - | 是 | 是 | 綁定本機特定 codebase（system-design-primer-master） |
| 下游專案 C（react-api-deploy） | 是 | - | 是 | 假設特定 React 專案目錄結構 |
| 下游專案 C（react-frontend-deploy） | 是 | - | 是 | 同上 |
| youtube-upload | 是 | 是 | - | 綁定特定 YouTube 帳號 |
| api-client-design | - | - | 是 | Rust CLI 專案的架構模式文件，綁定特定專案技術棧（實測 `cli-commands-architecture` 內容為 Rust enum/CliAction 等特定實作細節） |
| cli-commands-architecture | - | - | 是 | 同上，Rust CLI REPL/RawMode/Spinner 特定實作 |
| config-architecture | - | - | 是 | 同一組 Rust CLI 專案架構文件 |
| mcp-implementation | - | - | 是 | 同上 |
| oauth-implementation | - | - | 是 | 同上 |
| permission-architecture | - | - | 是 | 同上 |
| plugin-architecture | - | - | 是 | 同上 |
| runtime-tools-architecture | - | - | 是 | 同上 |
| server-daemon-architecture | - | - | 是 | 同上 |
| session-compaction-architecture | - | - | 是 | 同上 |
| skill-orchestration | 是 | - | 是 | 流程本質通用，但強依賴 `~/.claude/skills/{schemas,scripts,templates,workflows}/` 這組本機共用基礎設施（非單一 skill 目錄可獨立搬遷），列為後續獨立遷移項目，本次不動。依賴關係盤點見下方章節 |
| openspec | - | - | - | 無 `SKILL.md`，非有效 skill 目錄，不遷移（內含一份孤兒稽核報告 `SKILL_AUDIT_REPORT_2026-06-04_1831.md`，非功能性檔案） |
| openspec-apply | 是 | - | - | `[overrides superpowers:openspec-apply]`，superpowers 3 階段流程（proposal → apply → archive）的個人覆寫版。2026-09-01 已決議：全機統一改用 opsx 4 階段流程，本 skill 標記 `deprecated: true`，不遷移，保留供歷史參考 |
| openspec-archive | 是 | - | - | 同上，已標記 deprecated |
| openspec-proposal | 是 | - | - | 同上，已標記 deprecated |

### openspec 新舊工具鏈並存問題（2026-09-01 已決議）

深入排查後發現這不是單純的「兩份重複 skill」，而是**兩套不同世代的 OpenSpec 工具鏈**：

| 工具鏈 | 階段 | 來源 | 範圍 |
|--------|------|------|------|
| superpowers 3 階段（`openspec-proposal` → `openspec-apply` → `openspec-archive`） | 提案 → 實作 → 歸檔 | 維護者個人繁中化 + 加嚴驗證覆寫版，存於 `~/.claude/skills/` | 全機所有專案套用 |
| opsx 4 階段（`openspec-explore` → `openspec-propose` → `openspec-apply-change` → `openspec-archive-change`） | 探索 → 提案 → 實作 → 歸檔 | OpenSpec CLI 官方骨架，`openspec init` 類指令直接佈署進本 repo 的 `.claude/skills/` + `.claude/commands/opsx/` | 僅限已跑過初始化的專案 |

技術上兩者不會真的衝突（skill 名稱不同，Claude 都看得到），但排查本 repo 唯一已歸檔的 change（`setup-ai-dev-workflow-repo`）發現其 `.openspec.yaml` 為 `schema: spec-driven` 格式，證實本 repo 實際上已經在用 opsx 那一套。

**決議（維護者 2026-09-01）**：全機統一改用 opsx 4 階段流程。

- `~/.claude/skills/openspec-{apply,archive,proposal}` 三個 SKILL.md 已標記 `deprecated: true` 並在檔案開頭加上警告區塊，不刪除（供歷史參考、尚未遷移的舊專案可繼續運作），但新專案一律用 `/opsx:propose` 等指令
- `skills/document-coauthoring/SKILL.md`、`skills/verification-before-completion/SKILL.md`（本 repo 已遷入的 2 個 skill）內對 `/openspec-proposal`、`/openspec-archive` 的引用已同步改為 `/opsx:propose`、`/opsx:archive`
- 本 repo `.claude/skills/openspec-*-change` 系列維持不動——這是 openspec CLI 自動佈署的官方骨架，不是可搬遷的自建內容，重跑 `openspec init` 之類指令就會重新產生，性質上類似 `node_modules`，不進 `skills/`

### repo 內 `.agents/` 的處置（2026-11-26，T-021 P3-4 決議）

openspec CLI 依 **agent 目標**決定骨架要佈署到哪裡：Claude 端落在 `.claude/`（skills + `commands/opsx/`），Codex 端落在 `.agents/`（`skills/openspec-*-change` ＋ `skills/source-command-opsx-*`）。兩邊是同一套 CLI 產物——2026-11-26 比對結果：`.agents/skills/openspec-apply-change/SKILL.md` 與 `.claude/skills/openspec-apply-change/SKILL.md` **逐位元組完全相同**（`cmp` 通過），四支 `openspec-*-change` 皆同；`source-command-opsx-*` 則是 CLI 為 Codex 額外產生的 source-command 包裝。

因此處置為（2026-11-26 收斂後定案）：

| 目錄 | 處置 | 理由 |
|------|------|------|
| `.agents/skills/openspec-*-change/`（4 檔） | **納入版控** | 它們是 Codex 端 opsx 4 階段流程的入口。若整個 `.agents/` 忽略，fresh clone 後 Codex 使用者在本 repo 內沒有這 4 支 skill——home 層 `~/.agents/skills/` 只有 2026-09-01 已棄用的 3 階段版，沒有 `-change` 系列可替代，而 repo 未記錄 CLI 版本、無法自動重生 |
| `.agents/skills/source-command-opsx-*`（4 檔） | **不納入版控**，列入 `.gitignore` | CLI 為 Codex 產生的 source-command 包裝，沒有對應的 Claude 端檔案、也不是流程入口；維持忽略可讓 CLI 重跑時不會弄髒工作樹 |
| `.claude/`（8 檔骨架） | **維持納入版控** | 同一套 CLI 骨架在 Claude 端的入口。來源與重生指令記於 [`.claude/README.md`](../.claude/README.md) |

### 兩邊對稱的代價：副本必須同步（2026-11-26）

`.agents/` 與 `.claude/` 底下的 `openspec-*-change` 是**同一套 CLI 產物的兩份副本**
（2026-11-26 實測 blob hash 完全相同）。納管兩邊的代價是：**CLI 重跑若只重生一側，兩份會分歧**。

對策：`tests/agents-dir-tracking-test.sh` 用 `cmp` 逐位元組比對兩側，並同時檢查
「納管的 4 支沒被忽略」「其餘 CLI 產物仍被忽略」「provenance（`generatedBy`）仍可考」
「沒有漏追蹤的殘留」。

### 忽略的代價與收斂過程（保留記錄）

先前把 `.agents/` 整個忽略的理由之一是「Codex 端有 `~/.agents/skills/` 的 symlink 安裝路徑」——
**這句話只對 repo `skills/` 的 24 支 skill 成立**，對 CLI 骨架不成立：`install.sh` 的
`link_repo_skills "${HOME}/.agents/skills"` 只連 repo `skills/*`，CLI 骨架不在其中。
實測 home 層 `~/.agents/skills/`（91 個項目）與 `~/.claude/skills/` 都只有
`openspec`／`openspec-apply`／`openspec-archive`／`openspec-proposal`
——2026-09-01 已棄用的 3 階段版，**沒有 `-change` 系列**。

所以 2026-11-26 最終收斂為「**部分納管**」：把真正是流程入口的 4 支 `-change` 納進版控，
其餘 CLI 產物維持忽略。

**`.claude/reviews/` 不可跟著忽略（歷史背景；現行已改放 `report/`）**：當時 dispatch skill 的自我審查報告產出路徑是
`.claude/reviews/{timestamp}_{sha}.md`，那是流程工作紀錄、不是 CLI 產物。
> **2026-11-30（T-066）現況註記**：`code-review` 與 `dispatch-task-execution` 自我審查報告後續已統一收斂至專案根目錄 `report/`（避開並行行程清理 `.claude/` 的風險），既有舊檔亦已於 T-032 遷入 `report/`；此段僅保留當時不整包忽略 `.claude/` 的決策脈絡。

**另有一個容易混淆的名字**：repo 根目錄的 `AGENTS.md`（本 repo 給 Codex 讀的內部規則，與 `CLAUDE.md` 同一套規則的 Codex 版）**納入版控**；它與 `~/.agents/AGENTS.md`（使用者家目錄下、給 `~/.codex/AGENTS.md` 提供受管區塊來源）完全無關。

**個人／專案專屬工具（設計文件已預先排除，本次未逐一列出细節）**：`backlog`、`backlog-operations`、`cloudflare-api-ops`、下游專案 C 部署類（`react-api-deploy`、`react-frontend-deploy`）、`youtube-upload` 等，與上表结论一致。

**非 skill 的共用基礎設施目錄**（`~/.claude/skills/` 底下與 `skill-orchestration` 配套，非個別 skill）：`schemas/`、`scripts/`、`templates/`、`workflows/`、`zh-TW/`、`docs/`、`CHANGELOG.md`、`ORCHESTRATION.md`、`QUICKSTART.md`、`REFERENCE.md`。這些連同 `skill-orchestration` 一併留待後續獨立評估是否遷移，本次範圍不動。

## skill-orchestration 依賴關係盤點（2026-09-01）

### 依賴圖

```
skill-orchestration（可選、opt-in 的編排層）
├── ORCHESTRATION.md / REFERENCE.md / CHANGELOG.md / QUICKSTART.md   （~/.claude/skills/ 根目錄共用文件）
├── schemas/*.json        （6 個 JSON Schema：workflow、orchestration-run、task-report、phase-report、skill-frontmatter、reference-doc）
├── scripts/*.py + shell wrapper   （14 個共用腳本；shell wrapper 依賴本機 `.venv`，不可移植）
├── templates/*            （install-downstream.sh、pre-commit 範本；目前無任何已遷入 skill 引用）
└── workflows/*.yaml       ⚠️ 真正執行位置是 `~/.claude/workflows/`（在 skills git repo 之外），
                              `~/.claude/skills/workflows/` 只是手動、單向、容易忘記同步的鏡像
                              （見該目錄下 `WORKFLOWS_MIRROR.md`）。此切分的歷史原因記在另一個
                              不相關專案（TEST連續作業）的 memory 裡，屬於既有技術債，不是本次
                              migration 造成的
```

### 澄清一個常見誤判

外部審查（ChatGPT）曾推測 `skill-orchestration` 可能是「其他 skill 偷偷依賴的執行控制平面」。查證後**不成立**：`skill-orchestration/SKILL.md` 自述「薄殼、caller 模式、零破壞 — 不啟用此 skill 即回到 L0 現狀」，且本次遷移全程使用 `dispatch-task-execution`、`create-report` 皆未觸碰 `skill-orchestration`，運作正常。它是可選編排外掛，不是其他 skill 的地基。

### 發現並修正：3 個已遷入 skill 有斷鏈

盤點時發現 `pr-merge`、`code-review`、`create-report` 內部有 `../REFERENCE.md`、`../scripts/{cycle-time,verify-status-summary,validate-frontmatter}.py` 等相對路徑引用，指向 `~/.claude/skills/` 根目錄的共用文件與腳本，遷移時未一併帶過來，造成斷鏈。這 3 個 skill 都不綁定特定帳號或技術棧（純文件規範 + 通用 Python 腳本），符合 Q1 判準，已一併補齊：

| 補入檔案 | 用途 |
|---------|------|
| `skills/REFERENCE.md` | 共用狀態詞彙表、報告檔名規範、frontmatter 規範、Skill 契約模型（SSoT） |
| `skills/scripts/cycle-time.py` | `create-report` 的 Cycle Time 分析輔助腳本 |
| `skills/scripts/verify-status-summary.py` | `create-report` 的視覺驗收分布輔助腳本 |
| `skills/scripts/validate-frontmatter.py` | 驗證 task-report / phase-report / review-report / skill / reference-doc 5 種 frontmatter |
| `skills/schemas/{task-report,phase-report,review-report,skill-frontmatter,reference-doc}.schema.json` | `validate-frontmatter.py` 執行期需要的 5 個 JSON Schema |

`.venv` 依賴的 shell wrapper（`scripts/cycle-time`、`scripts/validate-frontmatter` 等）未migrate——這些是本機虛擬環境的殼，不可移植；改為直接用 `python3 skills/scripts/cycle-time.py` 呼叫。已用 `python3 skills/scripts/validate-frontmatter.py --schema task-report report/T-001_*.md` 實測通過。

### 暫不遷移 skill-orchestration 本體 + workflows/ 的理由

1. **workflows/ 的雙目錄問題是既有技術債**，源頭在另一個不相關專案，牽涉「哪裡是真正執行位置」的既定架構決策，不該在遷移 ai-dev-workflow 的過程中順手繼承一個尚未解決的手動同步風險
2. **opt-in、非必要**：本次證實 `dispatch-task-execution` / `create-report` / `code-review` 完全不需要 `skill-orchestration` 就能運作，遷移優先序低於「先讓已遷入的 skill 能獨立運作」
3. **`.orchestration/` runtime state 與 `workflows/*.yaml` 需要重新設計「誰是真相來源」**才能安全遷移，不是單純複製檔案就能解決

**歷史建議（2026-09-01）**：若未來要遷移，先在原地（`~/.claude/workflows/` vs `~/.claude/skills/workflows/`）解決雙目錄問題，確立單一真相來源後，再整組遷入本 repo；不建議分批遷移（一半在 repo、一半在本機會製造新的雙軌問題，重演 openspec 的教訓）。

### T-006 架構裁決更新（2026-11-26）

使用者選定自動鏡像方案：保留 `~/.claude/workflows/` 為唯一編輯與執行來源，`~/.claude/skills/workflows/` 為單向 Git 鏡像。上方依賴圖的手動同步描述為歷史狀態，現已由本機 launchd 每 300 秒執行的同步器取代。

同步工具納入本 repo 版控，但不搬遷 workflow 範本、skill-orchestration 本體及其共用基礎設施。舊 repo 的 WORKFLOWS_MIRROR.md 保留歷史用途，不修改其 main 分支。新的操作方式以 [README](../README.md) 及 T-006 規格書（`todo/spec/T-006-workflows雙目錄自動鏡像.md`，僅存於私有 repo）為準。

同步器採 SHA-256 三方比對、衝突阻擋、不連帶刪除、不自動提交 Git。使用者仍須人工審閱鏡像變更後才可提交。未來是否遷移完整編排層，另行決策，不再視為 T-006 的必要交付條件。

## 原始私有 repo `docs/` 併入 `docs/` 的整理計畫（2026-09-01）

design.md 原本把這件事列為「本次定案範圍外」。逐一檢視原始私有 repo `docs/` 底下 28 份文件的標題與內容特徵後，分兩層處理：

### Tier 1 — 已遷入 `docs/specs/`（通用規格，支撐已遷入的 skill，無專案綁定，10 份）

| 檔案 | 理由 |
|------|------|
| `dispatch-v1.4-spec.md`、`dispatch-v1.5-spec.md` | `dispatch-task-execution` SKILL.md 已遷入本 repo 且明確引用這兩份「配套規格」，原本的連結指向失效的機器絕對路徑，已一併修正 |
| `dispatch-self-review-spec.md` | dispatch-task-execution「自我審查」章節的配套規格 |
| `verify-spec.md` | `verify-check-hook.sh`（全域 hook）引用的驗收欄位規格 |
| `report-simplify-spec.md` | report 格式規格，支撐 dispatch/create-report |
| `SKILL-template.md` | 通用 skill 撰寫範本 |
| `skill-vs-plugin.md` | 通用 skill vs plugin 決策參考 |
| `browser-use-spec.md` | create-report「視覺驗收分布」章節對應的規格 |
| `memory-auto-cleanup-spec.md`、`memory-cleanup-sop.md` | 支撐已遷入的 `memory-compress` skill |

### Tier 2 — 留在原始私有 repo（專案自己的歷史紀錄／決策／工具綁定，18 份，不遷移）

- 10 份 `integration-*.md`：原始私有 repo 評估是否採納某外部工具的歷史決策紀錄，非通用規格
- `qa-verification-plan.md`、`qa-verification-spec.md`：`qa-verification` skill 是原始私有 repo 專屬（dispatch-task-execution SKILL.md 內明文寫「目前僅限原始私有 repo」）
- `hotfix-flow.md`、`hotfix-flow-analysis-report.md`、`development-flow.md`：綁定該專案的 `git-master-guard.sh` hook；design.md 本就已明確 YAGNI 這三份（見「明確排除」章節）
- `report-directory-migration-review.md`：單一工單 T-130 的歷史交叉檢視紀錄
- `plugin-audit.md`、`workflow-audit-2026-08-26.html`：特定時間點的本機 plugin 盤點快照，非活的規格

### 順帶修正：dispatch-task-execution 的 3 條斷鏈

`skills/dispatch-task-execution/SKILL.md` 內原有 3 條指向 `<專案目錄>/原始私有 repo/...` 絕對路徑的連結：

- 2 條指向 `dispatch-v1.4-spec.md` / `dispatch-v1.5-spec.md` → 已改為指向 `../../docs/specs/` 下新遷入的檔案
- 1 條指向原始私有 repo 自己的 `CLAUDE.md §三 步驟 5` → 該檔案不屬於 Tier 1（專案專屬 PR 政策文件），已改為純文字說明，不再是失效連結

用 Python 腳本驗證過 `skills/dispatch-task-execution/SKILL.md` 全部連結：修好的 3 條之外，還有 6 條指向 `TEST連續作業`（另一個不相關專案）與 `~/.claude/...` 的連結技術上「解不開」，但這些原作者已用 `[🏠 本地路徑]` 或 `file://` scheme 標記過是本機專屬參考，不是遺漏，本次不動。

## 執行紀錄

1. 複製 22 個符合資格的 skill 內容進 repo `skills/`（`rsync`，排除 `.DS_Store`）
2. `diff -rq` 逐一比對 repo 內容與 `~/.claude/skills/<name>` 原始目錄，確認完全一致
3. 使用者手動移除 `~/.claude/skills/<name>` 的 22 個原始目錄（`rm -rf`，因跨目錄刪除被 Claude Code auto mode 分類器擋下，改由使用者本人執行）
4. 執行 `./bootstrap/install.sh` 建立 22 個 symlink，`./scripts/verify-environment.sh` 驗證全數 `ok`

至此 repo 為這 22 個 skill 的唯一真相來源；`~/.claude/skills/<name>` 皆為指向 repo `skills/<name>` 的 symlink。

## 全面斷鏈掃描（2026-09-02）

用 Python 腳本掃描 `skills/` 底下全部 26 份 `.md`/`.md.template`（排除 http/file/mailto/#錨點/已標記 `[🏠 本地路徑]`/程式碼區塊範例），找到 34 條疑似壞連結，逐一核對後分類：

| 分類 | 數量 | 處置 |
|------|------|------|
| `REFERENCE.md` 指向 `QUICKSTART.md`、頂層 `CHANGELOG.md`（`~/.claude/skills/` 根目錄，描述整個 ~50 個 skill 生態） | 13 | **決議不遷入**（維護者 2026-09-02 確認）：這兩份文件內容涉及大量本 repo 沒有的 skill，遷入會失真；`REFERENCE.md` 自身正文（詞彙表、schema、命名規範）不依賴它們才能理解，維持斷鏈但不影響實用性 |
| ↳ **2026-11-26（T-021 P2-3）**：這 13 個引用**未遷入檔案**（決議不變），但已由連結改為**文字說明**——引用一處不存在的檔案本身就是文件與實作落差。`ralph-loop` 那一條也一併改為文字說明（外部 plugin skill，非本 repo 目錄）。 | — | — |
| `REFERENCE.md` 指向 `skill-orchestration/SKILL.md`、`pr-merge/SKILL.md` 指向 `../skill-orchestration/SKILL.md` | 2 | 已知，對應「暫不遷移 skill-orchestration」的既定決策 |
| `REFERENCE.md` 指向 `ralph-loop/SKILL.md` | 1 | 遷移前既有的文件小瑕疵——`ralph-loop` 是外部 plugin，不是 `~/.claude/skills/` 底下的目錄，連結格式本身寫錯，與本次遷移無關，不修 |
| `dispatch-task-execution/CHANGELOG.md` 內歷史連結（原始私有 repo、`~/.claude/plans/`、TEST連續作業專案） | 13 | changelog 本質是歷史紀錄，舊條目連結隨時間失效是正常現象，不視為 bug |
| `document-output-standards/SKILL.md` 的連結格式範例佔位符（`path/to/file`、`URL`） | 2 | 誤判——教學用的連結格式範例佔位符，不是真連結 |
| `domain-modeling/SKILL.md` 指向 `CONTEXT-FORMAT.md`、`ADR-FORMAT.md` | 2 | 查證原始 `~/.claude/skills/domain-modeling/` 遷移前就只有 `SKILL.md` 一個檔案，這是遷移前既有缺口，不是本次造成，不會憑空生內容補上 |

**結論**：本次遷移沒有造成新的斷鏈；上述 34 條中，真正「因遷移而斷」的只有 T-005 已修正的 3 條（見上）。
