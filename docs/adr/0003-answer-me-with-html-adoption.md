# ADR-0003: 採用 answer-me-with-html 作為對話解說頁的產出路徑

**狀態**：✅ 接受
**範圍**：🌐 **全域**——skill 安裝於 user scope（`~/.claude/skills/answer-me-with-html`），對所有專案生效
**日期**：2026-10-20
**決策者**：維護者
**分析者**：Claude
**上游**：[QingYunA/answer-me-with-html](https://github.com/QingYunA/answer-me-with-html)（MIT，v0.5.5）
**配套 skill**：[document-output-standards](../../skills/document-output-standards/SKILL.md)
**前序決策**：[ADR-0001](0001-ai-report-generation-stack.md)、[ADR-0002](0002-diagram-design-adoption.md)

---

## 背景

既有分工（ADR-0002）涵蓋「寫進文件的圖」與「交付的圖檔」，但沒有涵蓋**對話當下**的解說：使用者問「這個怎麼運作」「A 跟 B 選哪個」時，回覆只有終端機文字。

answer-me-with-html 的做法：模型只寫 Markdown 草稿（上游實測平均 612 token），隨附的 CLI `am.mjs` 在本機排版成一頁 HTML（flow / er / sequence / tree / chart / `ask` 決策等 13 種元件）。上游宣稱比讓模型手寫 HTML 少 8 倍輸出 token、快 2.6 倍；**此數字未在本機重測**。

## 安全性評估（2026-10-20，逐項實測）

| 項目 | 結果 | 證據 |
|---|---|---|
| bundle 是否等於公開原始碼 | ✅ 一致 | `npm ci --ignore-scripts` 後重建，SHA-256 `821014…4277` 逐位元相同 |
| lockfile 來源 | ✅ 無異常 | 31 個套件來自 registry.npmjs.org；temml、yaml 來自騰訊鏡像，但 integrity 與 npm 官方完全相同 |
| 出頁時的對外連線 | ✅ 0 個 | headless Chromium 載入頁面：0 個外部請求、0 個 console 錯誤 |
| 草稿塞入 `<script>` 與遠端圖片 | ✅ 被擋 | CSP `default-src 'none'`、script 以 hash 鎖定：script 未執行；圖片 `requestfailed → csp`，未送出 |
| 引用 `.env` 或資料夾外檔案 | ✅ 拒絕 | `.env` 依檔名拒絕；`/etc/hosts` 以「outside the current folder」拒絕；另有內容層 token 偵測 |
| `am serve` | ✅ 設計合理 | 預設只聽 loopback；連結用 HMAC token；有 DNS rebinding 防護；`--lan` 需明確指定 |
| 每日版本檢查 | ⚠️ 已關閉 | 只 GET `package.json`，遠端文字不進 agent context；但建議的更新指令不適用 vendor 安裝 |
| 影片配音 | ⚠️ 已鎖定 | `voice=auto` 在設了 `ELEVENLABS_API_KEY` 時把旁白送往 api.elevenlabs.io；本機未設，仍鎖 `voice=system` |
| INSTALL.md | ⚠️ 不採用 | 寫給 agent 的安裝指示要求「不要問我、自主執行」，並走追最新版的 marketplace 安裝 |

**ADR-0001 硬性門檻（資料不可外送）**：出頁流程符合。唯一的外送路徑（ElevenLabs）以設定關閉。

## 決策

採用，加上四條約束（約束 4 與約束 2 的 patch 於 2026-10-20 T-008 補上）：

### 約束 1：pin commit 的本地 clone，永不開 auto-update

沿用 ADR-0002 約束 1 的 vendor 機制（`vendor.env` + `restore.sh` + symlink）。`restore.sh` 額外比對 `am.mjs` 的 SHA-256：真正被執行的是 922 KB 的預建 bundle，commit 釘住了但仍要確認檔案沒被換掉。更新流程見 [PINNED_COMMIT.md](../../vendor/answer-me-with-html/PINNED_COMMIT.md)。

### 約束 2：依需求觸發，不開 always-on

上游 README 推薦在全域規則加 always-on 規則，讓每個結論都附一頁。不採用：每次觸發多約 5–6k token（SKILL.md 21.7 KB）加一次 Bash 呼叫。

上游 SKILL.md 的 description 寫「Use it proactively and liberally… When in doubt, use it」。原本打算先靠 `rules/CLAUDE.md` 的常駐界線抵銷，但兩段指令每個 session 都會同時載入、方向相反，衝突時哪一段勝出不可預期。T-008 改為從源頭處理：比照 diagram-design 開 `local-tw` 分支，patch 0001 把 description 改成「只在使用者要求頁面或視覺說明時觸發」，並列出繁中觸發語（畫成頁面、用 HTML 解釋、畫個圖、圖解）。

### 約束 3：與 Mermaid / diagram-design / 報告 skill 分層

判準：**這頁會被留存或交付嗎？** 會 → 走原有路由；只是幫使用者現在看懂 → answer-me-with-html。完整對照表在 `document-output-standards`「對話中的一次性解說頁」。

### 約束 4：skill 自己的 update 流程不得執行（T-008 補上）

上游 `references/settings.md` 規定 `/answer-me-with-html update` 依安裝方式執行更新；對 git clone 安裝是 `git pull && npm install`。vendor 的 `upstream/` 正是 git clone，所以這個指令會讓 agent 把它拉離已審核 commit，並執行未審核的 `npm install`，等於從 skill 內部繞過約束 1。patch 0001 把該段改為「不執行任何更新指令，指向 PINNED_COMMIT.md」。T-007 導入時沒有發現這一點，是 T-008 重讀 `settings.md` 才查到。

## 被否決的選項

| 選項 | 否決理由 |
|---|---|
| `claude plugin marketplace add QingYunA/answer-me-with-html` | 追 main 最新版；與 ADR-0002 否決 marketplace 的理由相同。代價是少了 `/answer-me-with-html:config`、`:clean` 兩個 slash command，改用 `/answer-me-with-html config`（skill 參數）或 `am config`；不另建同名 slash command 的理由見 PINNED_COMMIT.md「日常用法」 |
| `npx skills add` | 同上，且會另裝到 `~/.agents/skills` |
| 照 INSTALL.md 讓 agent 自主安裝 | 該文件要求不詢問、自主執行，與「對外安裝需確認」的工作方式衝突 |
| 不採用，繼續用純文字回覆 | 本機實測繁中渲染品質好、STE 0 警告、零外連，沒有不採用的理由 |

## 後果

### 正面

- 對話中的架構、比較、決策可以用一頁圖表看，`ask` 元件能在頁面上勾選後一次貼回
- 繁中支援完整：`lang: zh-Hant` 時按鈕標籤、`<html lang>`、字體堆疊都切換到繁中
- 頁面單檔、離線、零外連，可直接存檔或附在訊息裡

### 負面／需持續承擔

- **context token**：每次觸發約 5–6k token
- **隱私**：頁面內嵌 Markdown 原稿與 `src=` 引用的程式碼；分享前要看過
- **頁面累積**：存在 `~/.answer-me-with-html/pages/`，需偶爾 `am clean`（CLI 每 7 天最多提示一次）
- **更新成本**：每次上游更新都要走 6 步人工審核，其中包含 rebase `local-tw` 的 1 個 patch

## 可逆性

完全可逆，不影響其他 skill：刪 symlink、刪 `upstream/`、刪 `~/.answer-me-with-html/`（指令見 PINNED_COMMIT.md「移除」），再回退本 ADR 對 `rules/CLAUDE.md` 與 `document-output-standards` 的兩處修改。T-008 對 `install.sh`、`verify-environment.sh`、`post-merge` 的修改對所有 vendor 通用，移除本 vendor 時不需回退。
