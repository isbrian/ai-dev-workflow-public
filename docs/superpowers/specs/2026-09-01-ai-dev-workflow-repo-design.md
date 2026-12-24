# ai-dev-workflow Repo 架構設計

**狀態**：架構設計定稿，尚未實作
**日期**：2026-09-01
**範圍**：本次 session 僅討論架構，不進行遷移或實作

## 背景與目的

目前的 AI 開發流程（規則、Skills、SOP、QA、報告規範、Hotfix SOP 等）散落在單一使用者機器的 `~/.claude/` 底下，混雜了：

- 全區規則（`~/.claude/CLAUDE.md`）
- 60+ 個 skill（`~/.claude/skills/`），其中一部分是可跨專案複用的開發流程 skill，另一部分是個人／專案專屬工具
- 大量演進中的規格文件（原始私有 repo 的 `docs/`）

這些內容應被視為一個「Development Operating System」，而非任何單一產品專案的附屬設定。目標是把「可複用的開發作業系統」拆成獨立 Git repo（`ai-dev-workflow`），讓它可以：

1. 用 `git clone` + bootstrap 的方式在新機器上重建
2. 用 git tag 追蹤「這台機器現在跑的是哪一版流程」
3. 與各產品專案的程式碼、與機器專屬狀態明確切開

## 架構（Architecture）

```
~/dev/
├── ai-dev-workflow/          ← 本 repo（Git 版控的「開發作業系統」）
│   ├── rules/CLAUDE.md       ← 全域規則實體內容
│   ├── skills/                ← 只收「流程類」skill
│   ├── templates/
│   ├── bootstrap/install.sh
│   ├── scripts/
│   │   └── hooks/post-merge   ← git hook 原始檔（本身不受 git 追蹤 .git/hooks，故放這裡）
│   └── docs/
│
├── ponytail簡潔程式碼/         ← 維持獨立 repo，不合併，rules/CLAUDE.md 用路徑引用它
│
├── project-A/.ai/             ← 專案覆寫層
└── project-B/.ai/
```

**連動方式：**

- **skills**：bootstrap 時把 `~/.claude/skills/<name>` symlink 到 repo 的 `skills/<name>`（絕對路徑）。repo 是唯一真相來源，改 repo 全機器同步生效。
- **rules**：`~/.claude/CLAUDE.md` 保留為異機專屬短檔，用 `@<repo-path>/rules/CLAUDE.md` 引用 repo 內容（絕對路徑）——與現有的 `@RTK.md` 用法完全一致。
- **個人／專案專屬工具**（youtube-upload、backlog 系列、下游專案 C 部署類 `react-*-deploy`、cloudflare-api-ops 等）留在 `~/.claude/skills` 本機，不進 repo。
- **ponytail**：維持獨立 repo，`rules/CLAUDE.md` 內用現有路徑引用它，不搬內容進來。

新機器要有相同開發流程 = clone repo + 跑 bootstrap，而不是整包搬某個產品專案。機器專屬狀態（`~/.claude/projects/`、API key、session、cache）完全不進這個 repo，完整邊界見下方「Repo 內容 vs 機器專屬內容」對照表。

**路徑穩定性（審查回饋補強）：** repo 目前放在外接硬碟（`<外接磁碟>/...`），掛載點在不同機器上可能不同；symlink 與 `@import` 都採絕對路徑，但**不假設路徑永久不變**——install.sh 每次執行都用自己當下的實際位置（`$(cd "$(dirname "$0")/.." && pwd)`）重新計算並覆寫這兩者，使其冪等自癒。凡是「repo 資料夾搬家」或「外接硬碟掛載點改變」，一律重跑 `install.sh` 修復，不需要額外的遷移腳本。此規則寫入 `docs/troubleshooting.md`。

## 元件（Components）

```
ai-dev-workflow/
├── README.md                 # 這是什麼、怎麼 bootstrap、核心+專案兩層架構說明
├── bootstrap/
│   └── install.sh             # 冪等腳本：symlink skills/*、確認 ~/.claude/CLAUDE.md
│                               # 有 @import 這一行、symlink post-merge hook
├── rules/
│   └── CLAUDE.md               # 全域規則實體內容（Ponytail 階梯、文件輸出標準、
│                                # dispatch/create-report 協作 SOP、規則強制執行公約…）
│                                # 從目前 ~/.claude/CLAUDE.md 搬移實質內容過來
│                                # 維持單檔；若日後超過約 600 行，才另開一輪設計
│                                # 決定是否拆成 rules/dispatch.md 等副檔（現在不拆，YAGNI）
├── skills/
│   └── <name>/                 # 只收流程類：dispatch-task-execution、create-report、
│                                # code-review、qa-verification、pr-merge、deploy、
│                                # tech-stack-decision、rewrite-regression-checklist 等
│                                # （具體收錄清單於遷移階段逐一核對，判準見下方
│                                # 「Skill 收錄判斷準則」，非本次定案範圍）
├── templates/
│   ├── task-report.md          ← 2026-11-26（T-021 P3-3）定案不建，見 templates/README.md
│   ├── phase-report.md         ← 同上
│   └── qa-report.md            ← 同上
├── scripts/
│   ├── verify-environment.sh   # bootstrap 後自檢
│   └── hooks/
│       └── post-merge           # git pull 後的唯讀提醒 hook 原始檔
└── docs/
    ├── architecture.md         # 本文件的精簡版
    ├── migration.md            # 從 ~/.claude 遷移的操作紀錄／checklist
    └── troubleshooting.md      # symlink 失效、@import 解析失敗等已知問題
```

**明確排除（YAGNI）：** `workflows/`（development-flow、hotfix-flow、pr-flow）先不建。這些內容目前以原始私有 repo 的 `docs/*.md` 形式存在且仍在演進，等內容穩定、真的要被多專案共用時再抽成獨立檔案。

## Bootstrap / 更新部署流程（Data Flow）

**新機器建立：**

```
git clone <ai-dev-workflow>  →  ./bootstrap/install.sh  →  ./scripts/verify-environment.sh
```

`install.sh` 職責（必須冪等，且**只枚舉 repo 內 `skills/` 底下的目錄**，絕不 glob `~/.claude/skills/*`——避免誤動使用者本機自行放的個人 skill）：

1. 對 `skills/` 底下每個目錄，在 `~/.claude/skills/<name>` 建立絕對路徑 symlink（用 install.sh 自己當下解析出的 repo 路徑）。若該名稱已存在**真實檔案／目錄**而非 symlink，腳本中止並報告衝突清單，不靜默覆蓋。
2. 在 `~/.claude/CLAUDE.md` 內維護一行帶 marker 註解的 `@import`（例如 `@<repo-path>/rules/CLAUDE.md  <!-- managed by ai-dev-workflow bootstrap -->`）：不存在就追加；存在但路徑不同（repo 搬家、掛載點改變）就原地覆寫該行；不重複新增第二行。
3. 把 `scripts/hooks/post-merge` symlink 到 `.git/hooks/post-merge`（`.git/hooks/` 不受版控，需 bootstrap 時建立）。

**衝突處置 SOP（給使用者的判斷步驟）：** 出現衝突清單時，逐一確認該路徑是「舊版 symlink 殘留」（直接 `rm` 後重跑 install.sh）還是「本機真的手動改過的內容」（先 `cp -r` 備份到 `/tmp/skill-backup-<date>/` 再決定是否用 repo 版覆蓋）。install.sh 不強制要求 `--dry-run` 旗標，但可視實作情況加上，列出即將建立/覆寫的 symlink 清單供使用者確認。

**日常更新（因為用 symlink / @import，「編輯」即「生效」，git 只負責跨機器同步）：**

情境一｜修改既有 skill 內容或 rules/CLAUDE.md 規則內容：

```
編輯（本機立即生效，當場可測） → git commit + push → 其他機器 git pull → 立刻生效，不需重跑 install.sh
```

情境二｜新增一個 skill（repo 新增資料夾）：

```
repo 新增 skills/<new-name>/ 並 push → 其他機器 git pull
→ ~/.claude/skills/<new-name> 尚未建立 symlink
→ 重跑 ./bootstrap/install.sh（冪等，只補新 symlink，不動舊的）
```

情境三｜刪除一個 skill：

```
git rm -r skills/<name> 並 push → 其他機器 git pull
→ ~/.claude/skills/<name> 變成失效 symlink
→ verify-environment.sh 偵測並列出失效 symlink，提示手動 rm（不自動刪除）
```

判斷準則：**只要是「repo 資料夾結構」本身變動（新增/刪除 skill），才需要在其他機器重跑一次 install.sh；純內容修改 pull 完就活。** 新增/刪除 skill 那台機器本身也要在 push 前後自己跑一次 `install.sh`——沒有特殊的「部署端」角色，所有機器一視同仁。

**post-merge hook（`scripts/hooks/post-merge`）：** `git pull` 後自動跑唯讀版的檢查，印出提醒（例如「偵測到新 skill 目錄未建立 symlink：qa-verification，請執行 ./bootstrap/install.sh」），不自動改動 symlink。

判斷「新增/刪除」而非「內容修改」的演算法：比較 `skills/` 這一層的**目錄清單**（不比對檔案內容），例如：

```bash
before=$(git show HEAD@{1}:skills 2>/dev/null | tail -n +3)
after=$(ls skills)
diff <(echo "$before") <(echo "$after")
```

只要目錄清單有差異才提示；純粹改動某個 skill 內部檔案的內容，目錄清單不變，hook 不會誤報。

## 版本控制

採用 git tag 語意化版本（例如 v1.0 基本流程 → v1.1 加 QA → v1.2 加 Report → …）。回溯「這台機器當時用哪版流程」用 `git log --oneline --all` 加 tag 查看，並可從 `verify-environment.sh` 直接讀出（見下方「驗證方式」）。

**必須打 tag：** 新增／刪除 skill、`install.sh` 或 `verify-environment.sh` 行為變更、`rules/CLAUDE.md` 主檔內容變更。
**不打 tag：** 純 typo、`README.md`／`docs/` 文件修改、`templates/` 範本調整。日常這類小修正走一般 commit 即可。

> **2026-11-26 補充（T-021 收尾裁決，`v1.1` 起生效）**
>
> 原條文只管「skill 的增刪」與「兩個腳本的行為」，漏掉「skill 自己的行為契約變了」。
> 實測 `v1.0` 之後的變動：24 支 skill 的 frontmatter、`task-report`／`skill-frontmatter` schema、
> `validate-frontmatter.py` 的判定路由、`dispatch-task-execution` 的規範版本（1.10.0 → 1.11.0）
> 全都變了——同一份報告在兩個版本會得到不同的驗收結果，流程版本已實質改變，
> 卻依原條文「不需補 tag」，等於「這台機器當時跑哪一版」仍答不出來。
>
> 裁決：**必打條件擴充為六項**，新增
> ①**skill 行為契約變更**（`skills/**/SKILL.md` 的修改、`skills/` 下的 schema／腳本等非文件契約檔，
> 以及 Codex 端 `.agents/skills/**/SKILL.md` 的修改——該目錄已於 2026-11-26 部分納入版控）
> ②**其他流程腳本行為變更**（`scripts/` 下未被前項涵蓋的腳本，例如 `scripts/guards/`），
> 連同先前已納入的 **hook 腳本行為變更**（`hooks/`、`scripts/hooks/`）。
>
> 判準一句話：**同樣的輸入，在兩個版本會不會產生不同的結果？** 會 → 該打 tag；
> 只改說明文字（`README.md`／`docs/`／`skills/` 底下的 `REFERENCE.md`、`CHANGELOG.md`、
> `*.template`）→ 不用打。
>
> 條文改寫同步反映在 [docs/developer-guide.md](../../developer-guide.md#版本) 與
> `scripts/hooks/post-merge` 的版本契約檢查（機械判定，非人工記憶）；
> 行為測試見 `tests/post-merge-drift-check-test.sh`（27 情境）。

## 錯誤處理

**必須處理：**

- Symlink 目標已存在且非 symlink → 中止並列出衝突，交由使用者決定，不自動覆蓋
- 重複執行 install.sh，目標已是指向同一路徑的 symlink → 略過，視為成功
- `@import` 那行已存在於 `~/.claude/CLAUDE.md` → 略過，不重複追加
- 失效 symlink（指向已被刪除的 repo 路徑）→ 偵測並列出，不自動刪除

**明確不處理（YAGNI）：**

- 不做反安裝腳本
- 不做跨平台相容（Windows）——現況僅 macOS
- 不驗證 skill 內容本身的正確性，只驗證連結是否生效

## 驗證方式

`verify-environment.sh` 是主要驗證手段，讀者跑過即代表「這台機器的開發環境已對齊 repo 版本」。內容包含：

- 所有 skill symlink 是否指向 repo 內有效路徑
- 列出失效 symlink（指向不存在路徑者）
- `@import` 那行是否存在於 `~/.claude/CLAUDE.md`，且路徑與目前 repo 實際位置一致
- repo 是否為 clean working tree（提醒本機是否有未 commit 的 skill 修改）
- **workflow 版本狀態**（審查回饋補強：讓 tag 從「紀錄」變成可查詢的契約），輸出格式類似：

```
Workflow repo : ai-dev-workflow
Git revision  : abc1234
Git tag       : v1.4  (或 v1.4-N-gSHA；unreleased 表示目前 HEAD 無可達 tag)
Working tree  : clean
```

不建立自動化測試框架——這是給人跑的 shell 腳本，非應用程式邏輯；`set -euo pipefail` + 清楚錯誤訊息即為此類腳本應有的驗證水準。

## Repo 內容 vs 機器專屬內容 對照表

審查回饋指出「機器專屬狀態」只舉了三個例子（`~/.claude/projects/`、API key、cache）不夠精確，容易誤觸。明確列舉：

| 路徑 | 歸屬 | install.sh 是否碰觸 |
|------|------|---------------------|
| `~/.claude/skills/<流程類 skill>` | repo-owned（symlink 到 repo） | 是，建立/檢查 symlink |
| `~/.claude/skills/<個人／專案專屬 skill>` | machine-owned | 否，絕不 glob 到 |
| `~/.claude/CLAUDE.md` 的 `@import` 那一行 | repo-owned（內容由 repo 提供，行本身由 install.sh 維護） | 是，僅維護該行 |
| `~/.claude/CLAUDE.md` 其餘內容 | machine-owned | 否 |
| `~/.claude/settings.json`、`settings.local.json` | machine-owned | 否 |
| `~/.claude/plugins/` | machine-owned（各機器自行安裝的 plugin） | 否 |
| `~/.claude/plans/` | machine-owned（session 產物） | 否 |
| `~/.claude/projects/`、`sessions/`、`history.jsonl`、`daemon/`、`ide/` | machine-owned（執行期狀態） | 否 |
| API key、token、任何憑證 | machine-owned，且不應出現在任何 repo 檔案中 | 否 |
| `ponytail簡潔程式碼/` 整個 repo | 獨立 repo，不併入 | 否 |

原則：**install.sh 不寫、不讀、不刪除以上「否」欄位標記的任何路徑內容。**

## Skill 收錄判斷準則

下次新增 skill 時，用以下三題判斷是否該進 `ai-dev-workflow/skills/`（而非留在 `~/.claude/skills/` 本機）：

1. 這個 skill 的核心工作是「讀取專案資訊、產生報告、審查程式碼、管理工單」這類**跨專案通用的開發流程動作**嗎？→ 是則傾向進 repo
2. 這個 skill 是否綁定**特定第三方帳號、API key、個人化檔名或設定**（例如 YouTube 帳號、特定 Slack workspace、特定 Cloudflare zone）？→ 是則留本機
3. 這個 skill 是否要求**特定產品專案的目錄結構或技術棧**（例如下游專案 C 的 `react-*-deploy` 假設專案是 React）？→ 是則留本機

三題中只要 2 或 3 命中，一律留本機；只有 1 命中且 2、3 都不命中，才進 repo。遷移階段要把實際判斷結果記錄成表格存進 `docs/migration.md`，讓這個準則的套用留下紀錄，而不只是規則本身。

## 本次定案範圍外（留待遷移階段）

- 具體要遷入 `skills/` 的完整清單（僅定調「只收流程類」，逐一核對留待實作）
- 原始私有 repo 的 `docs/` 內近 30 份規格文件何時、如何併入 `docs/`
- `rules/CLAUDE.md` 實際內容如何從 `~/.claude/CLAUDE.md` 精簡遷出
