# Pinned Commit

本目錄是全域 skill `answer-me-with-html` 的維護站，安裝方式與 [diagram-design](../diagram-design/PINNED_COMMIT.md) 相同：

**刻意不使用** `claude plugin marketplace add` 與上游的 `npx skills update`，改以固定 commit 的本地 clone + symlink 安裝。
理由：每次出頁都會執行 922 KB 的預建 bundle `am.mjs`，上游任何一次更新都等於在本機執行未審核的程式碼。更新一律人工發動、審過 diff、重建 bundle 比對雜湊後才換。

決策記錄見 [ADR-0003](../../docs/adr/0003-answer-me-with-html-adoption.md)。

## 日常用法

| 要做的事 | 怎麼做 |
|---|---|
| 產一頁解說 | 對話中說「畫成頁面」「用 HTML 解釋」「畫個圖」「圖解」。**不會主動產頁**（`local-tw` patch 0001） |
| 看／改設定 | `/answer-me-with-html config`、`/answer-me-with-html config open off`，或終端機 `node ~/.claude/skills/answer-me-with-html/scripts/am.mjs config` |
| 清理舊頁面 | `/answer-me-with-html clean`（先列出會刪多少，同意才刪） |
| 更新 | `/answer-me-with-html update` **只會回覆「請依本檔更新」，不執行任何指令**（patch 0001）。實際更新見下方「更新上游版本」 |
| 產生的頁面在哪 | `~/.answer-me-with-html/pages/` |

**為什麼沒有 `/answer-me-with-html:config` 這種斜線指令**：冒號命名空間只有 plugin 安裝才有。把上游 `commands/config.md`、`clean.md` 原名放進 `~/.claude/commands/` 會變成 `/config`、`/clean`，與 Claude Code 內建的 `/config` 撞名；改名成 `/answer-me-with-html-config` 雖然可行，但跟上表的 `/answer-me-with-html config` 只差一個連字號、功能相同，還要多維護一組 symlink。
ponytail: yagni: 不另建 slash command | upgrade if: skill 參數寫法在某個 client 不支援 `$ARGUMENTS`

## 當前鎖定版本

| 項目 | 值 |
|---|---|
| Commit | `aa3ba744dbe66f0fcae4ce1e1be9fe15e4c6ca86` |
| Date | 2026-10-19T23:14:36+08:00 |
| Subject | fix: drop a leading UTF-8 BOM so a draft without frontmatter keeps its # title (#290) |
| CLI 版本 | 0.5.5（tag `v0.5.5` 之後 6 個 commit：4 個 fix、1 個 ci、1 個主題，版號未升） |
| `am.mjs` SHA-256 | `821014475caa5b2c5c31268570115ddc9c89eb9441eaf628bf8e65edf04a4277` |
| 本地 patch | 1 個（見下方） |
| 上游 | https://github.com/QingYunA/answer-me-with-html |
| 授權 | MIT（內嵌 Bangers 字型為 OFL 1.1） |

原始輸出（`rtk proxy git log -1`，未經 hook 過濾）：

```text
commit: aa3ba744dbe66f0fcae4ce1e1be9fe15e4c6ca86
author: Ansu <230804140223@stu.nepu.edu.cn>
date:   2026-10-19T23:14:36+08:00
subject: fix: drop a leading UTF-8 BOM so a draft without frontmatter keeps its # title (#290)
```

## 本地 patch（`local-tw` 分支）

| # | 檔案 | 改動 | 理由 |
|---|---|---|---|
| 0001 | `SKILL.md` description | 「Use it proactively and liberally… When in doubt, use it」→ 只在使用者要求頁面時觸發 | 與 `rules/CLAUDE.md`「依需求觸發」衝突；兩者每個 session 都會載入，衝突時行為不可預期 |
| 0001 | `SKILL.md` §1 | 使用者要求了就一定產頁，條件清單只用來決定放哪些內容 | 避免要求了卻因「概念不到 3 個」而不產頁 |
| 0001 | `references/settings.md` update 段 | 不執行任何更新指令，改為指向本檔 | 上游流程對 git clone 安裝會跑 `git pull && npm install`，直接繞過釘版並執行未審核的依賴 |

patch 只改文字檔，不動 `am.mjs`，所以 bundle 雜湊不變。

## 本機鎖定設定

`restore.sh` 會寫入 `~/.answer-me-with-html/config.json`：

| 設定 | 值 | 理由 |
|---|---|---|
| `voice` | `system` | 影片配音只用 macOS `say`。預設 `auto` 在設了 `ELEVENLABS_API_KEY` 時會把旁白文字送到 api.elevenlabs.io，觸犯 ADR-0001「不外送」門檻 |
| `update_check` | `false` | 關閉每日向 raw.githubusercontent.com 抓版本號。它提示的更新指令 `npx skills update` 會另裝一份未釘版副本 |

## 目錄結構

```text
ai-dev-workflow/vendor/answer-me-with-html/
├── upstream/          ← 第三方 clone（.gitignore 排除，不進版控），停在 local-tw
│   └── local-tw       ← 鎖定 commit + patches，日常使用的分支
├── patches/           ← local-tw 的 commit 匯出檔，**受版控的還原來源**
├── vendor.env         ← install.sh / verify-environment.sh / restore.sh 讀取的宣告檔
├── restore.sh         ← clone → 建 local-tw + git am → 比對 bundle 雜湊 → 寫入本機設定
└── PINNED_COMMIT.md   ← 本檔
```

`~/.claude/skills/answer-me-with-html` → symlink 至 `vendor/answer-me-with-html/upstream/skills/answer-me-with-html`。

## 新機器／從零還原

```bash
cd <ai-dev-workflow>
./bootstrap/install.sh --with-vendors   # 跑每個 vendor 的 restore.sh（需要網路、Node.js 20+），再建 symlink
./scripts/verify-environment.sh          # Vendor skills 段應為 ok
```

`git pull` 拉到 `vendor.env` 或 `patches/` 的變動時，`post-merge` hook 會提醒重跑上面兩行。

`restore.sh` 遇到以下情況會 exit 1 並說明處置，不會自己修：

| 狀況 | 訊息開頭 |
|---|---|
| `vendor.env` 的鎖定 commit 改了，本機 `local-tw` 還在舊基底 | `local-tw 不含鎖定 commit` |
| `patches/` 的檔案數與 `local-tw` 的 commit 數不同 | `local-tw 有 N 個 commit，patches/ 有 M 個 patch` |
| `am.mjs` 被改過 | `am.mjs SHA-256 不符` |

`verify-environment.sh` 對前一與後一種會印 `pin outdated` / `bundle mismatch`。

## 更新上游版本（人工，每次都要做完 6 步）

1. **看差異**：`git -C upstream fetch origin && rtk proxy git -C upstream log --oneline <舊 commit>..origin/main`，再讀 `git diff <舊>..origin/main -- src/ skills/ package.json package-lock.json`
2. **查新增的對外行為**：在 diff 裡搜 `fetch(`、`child_process`、`createServer`、`https://`，以及 lockfile 新增的套件與 `resolved` 來源
3. **重建比對 bundle**：在 `/tmp` 另 clone 一份 → `npm ci --ignore-scripts` → 在該 clone 目錄內執行 `node scripts/build.mjs`（從別的目錄執行，esbuild 的路徑註解會不同）→ 與上游 `am.mjs` 的 SHA-256 必須一致
4. **rebase patch**：`git -C upstream rebase <新 commit> local-tw`；有衝突時檢查上游的 description 與 settings.md update 段改了什麼。完成後重新匯出：`rm patches/*.patch && git -C upstream format-patch <新 commit>..local-tw -o ../patches`
5. **改宣告**：更新 `vendor.env` 的 `VENDOR_PINNED_COMMIT` 與 `VENDOR_BUNDLE_SHA256`，以及本檔的鎖定版本表
6. **迴歸**：`./restore.sh`（會比對雜湊與 patch 數）→ `../../scripts/verify-environment.sh` → 用 `lang: zh-Hant` 草稿 `render --no-open`，確認 `✓` 與 `STE ✓ 0 warnings`

## 移除

```bash
rm ~/.claude/skills/answer-me-with-html
rm -rf <ai-dev-workflow>/vendor/answer-me-with-html/upstream
rm -rf ~/.answer-me-with-html          # 設定與已產生的頁面
```
