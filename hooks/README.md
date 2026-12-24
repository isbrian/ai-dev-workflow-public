# hooks/ — 全域 hook 腳本的版控來源

這裡是**本機全域 hook 腳本**（`~/.claude/scripts/`）的版控來源。`bootstrap/install.sh`
會把這個目錄部署到 `~/.claude/scripts/`，`scripts/verify-environment.sh` 會用 `cmp`
逐位元組比對兩邊內容（SHA-256 只用於 `third_party/` 釘版與 Codex 受管區塊），
`tests/hook-behavior-probe.sh` 會做行為級驗證。

## 為什麼需要這個目錄

2026-10-25 的全區盤點發現三個 hook **靜默失效**：腳本存在、設定可解析、但實際不工作。

| 失效案例 | 根因 | 後果 |
|---|---|---|
| `measurement-guard.sh` | `lib/stdin_parser.py` 只認 `tool_response.output`，Claude Code 實際送 `stdout` | 取不到輸出 → 提前放行 → 量測陷阱偵測關閉 |
| `ja-vocab-check.sh` | macOS 內建 bash 3.2 不支援含非 ASCII 鍵的 `declare -A` | 詞表為空 → 永遠回報「無日文詞組混入」 |
| `git-master-guard.sh` | 專案 `.claude/settings.json` 註冊路徑指向未掛載外接碟 | 每次 `exit 127` → master/main 零防護 |

根因不只是個別 bug，而是**這批腳本沒有版控來源**：只存在於 `~/.claude/scripts/`，
改壞了沒有 diff、沒有 review、換機器重建不出來。T-140 盤點只做「存在性檢查」，
也因此看不出它們已經不會工作。

## 收錄範圍

| 檔案 | 對應全域路徑 | 用途 |
|---|---|---|
| `git-master-guard.sh` | `~/.claude/scripts/git-master-guard.sh` | PreToolUse：攔截對 master/main 的 commit／push／merge |
| `git-master-guard-degraded.sh` | `~/.claude/scripts/git-master-guard-degraded.sh` | 全域守衛缺席時的降級保護：擋下所有 git 寫入操作 |
| `destructive-check.js` + `ecc-lib/` | `~/.claude/scripts/` | PreToolUse：破壞性指令告警（只告警不阻擋）＋ zsh 修飾符陷阱提醒（stdout `additionalContext`，不攔截）|
| `measurement-guard.sh` | `~/.claude/scripts/measurement-guard.sh` | PostToolUse[Bash]：量測陷阱偵測 |
| `verify-check-hook.sh` | `~/.claude/scripts/verify-check-hook.sh` | PostToolUse[Bash]：commit 後檢查派工單驗收欄位與結案衛生，有警告時以 exit 2 回傳給 Claude（不擋 commit）|
| `verify-check.py` / `verify-check.sh` | `~/.claude/scripts/` | 派工單驗收欄位檢查本體（也被原始私有 repo 的 QA checker 呼叫）|
| `ja-vocab-check.sh` | `~/.claude/scripts/ja-vocab-check.sh` | 檢查日文詞組混入繁中 |
| `ja-vocab-check-wrapper.sh` | `~/.claude/scripts/ja-vocab-check-wrapper.sh` | PostToolUse wrapper：路徑白名單 + 副檔名判斷 |
| `check-unicode-safety.js` | `~/.claude/scripts/check-unicode-safety.js` | PostToolUse[Write]：雙向控制字元等檢查 |
| `context-monitor.sh` | `~/.claude/scripts/context-monitor.sh` | PostToolUse：context 用量估算與攔截（含 log 輪替、session 專屬 bypass、交接寫檔豁免、>14 天狀態清理）|
| `claims-gate.py` / `claims-gate.sh` | `~/.claude/scripts/` | Stop：抓「斷言無證據」的發言 |
| `onboarding-auto-detect.sh` | `~/.claude/scripts/onboarding-auto-detect.sh` | SessionStart：偵測交接文件 |
| `agent-model-note.sh` | `~/.claude/scripts/agent-model-note.sh` | SubagentStart：提示子代理的模型設定 |
| `scan-supply-chain-iocs.js` | `~/.claude/scripts/` | 供應鏈 IOC 掃描工具（非 hook 自動觸發）|
| `lib/` | `~/.claude/scripts/lib/` | hook 共用模組：`stdin_parser.py`、`paths.sh`、`hook_runner.py` |

**不在本目錄**：`~/.claude/usage-statusline.py`（statusLine 腳本，部署目標是 `~/.claude/`
而非 `~/.claude/scripts/`）。它是第三方程式，不複製進版控，改以
[`third_party/usage-statusline/`](../third_party/usage-statusline/) 的**釘版 + SHA-256
漂移偵測**管理（見該目錄的 `PINNED_COMMIT.md`）。

## 與原始私有 repo 的關係

`git-master-guard.sh` 的原始出處是原始私有 repo 的 `.claude/scripts/`。
**自 2026-10-25（T-142）起，本目錄是唯一實作**：專案端已改成**委派薄殼**
（把 stdin 原樣交給 `~/.claude/scripts/git-master-guard.sh` 執行），不再保留第二份實作——
兩份實作會無聲漂移。專案端的 QA checker（`hook_config`）會驗「委派目標存在且可執行」
並比對**全域安裝版本與本 repo 版本的 SHA-256**，所以這裡改動後必須重跑
`./bootstrap/install.sh`，否則全域版本會落後。

全域版本缺席時，專案端薄殼**自 2026-10-25（T-143）起改為三層委派**：

| 層 | 對象 | 政策 |
|---|---|---|
| L1 | `~/.claude/scripts/git-master-guard.sh`（本目錄的主守衛）| 精確判斷 main/master |
| L2 | `~/.claude/scripts/git-master-guard-degraded.sh`（本目錄的降級腳本）| 擋下所有 git 寫入，不推導分支 |
| L3 | 專案端薄殼內建的最小封鎖（兩層都缺席時）| 擋下所有 git 寫入，fail-closed |

T-142 的薄殼原本**自己**實作了一套「推導目標分支」的降級邏輯，與主守衛有行為落差
（`git merge main`、`git push origin "main"` 降級時放行、主守衛擋），而且那份副本
不在版控裡、不受測試保護——正是要根治的無聲漂移。現在降級政策由本目錄的腳本提供，
薄殼不再自帶政策。護欄不見不等於可以靜默失去保護。

## 部署行為

`bootstrap/install.sh` 的部署步驟是**冪等且可逆**的：

- 目標檔不存在 → 直接複製
- 目標檔存在且內容相同 → 不動
- 目標檔存在但內容不同 → 先備份到 `~/.claude/backups/hooks/<日期>/`，再覆蓋

## 驗證

```bash
./tests/hook-behavior-probe.sh                    # 測 ~/.claude/scripts；案例數以腳本結尾的 verify_run_count 預期值為準，有案例未執行時整體 exit 非 0
HOOKS_DIR=./hooks ./tests/hook-behavior-probe.sh   # 測 repo 內版本
./tests/supply-chain-scan-test.sh                 # 供應鏈掃描器行為（9 情境；需 Node 18+，否則 exit 2）
# post-merge 漂移偵測（27 情境）：僅在乾淨的隔離 clone 與臨時 HOME 執行
# ./tests/post-merge-drift-check-test.sh
```

存在性檢查（`verify-environment.sh`）只證明檔案一致；**行為**要靠上面的測試。post-merge 行為測試會切換分支、移動 symlink、修改 hook 副本與舊 skills repo 的測試檔案，禁止在正式 repo 或正式 HOME 直接執行，即使工作樹乾淨也必須隔離。

## 漂移防復發（T-020 P1-3）

`post-merge` hook 原本只偵測「repo 端有變動」（skills/ 目錄、vendor、rules、hooks），
抓不到「本機端已偏離 repo」。2026-10-25～2026-11-25 這段期間護欄失效卻無人知情，
就是這個缺口造成的——repo 端一切正常，live 端跑的是兩個月前的失效版本。

`post-merge` 因此加了四項**唯讀**的本機狀態檢查（只提醒、不自動修復）：

| 檢查 | 判斷方式 | 提醒 |
|------|---------|------|
| 已安裝的 skill symlink 是否仍指向本 repo | 逐支 `readlink` 比對 `skills/*/` | 「已安裝的 skill symlink 有異常」（被刪／指向錯誤／目標不存在／被實體目錄取代）|
| `~/.claude/scripts/` 的 hook 副本是否與 repo 一致 | 逐檔 `cmp -s` | 「全域 hook 副本與 repo 不一致（護欄可能未生效）」|
| `~/.claude/skills/` 舊 git repo 的 tracked 檔案是否有變動 | `git status --porcelain --untracked-files=no` | 「舊 git repo 有未提交的 tracked 變動，可能影響 symlink」|
| live 版本（HEAD）與 repo tag 是否對得上 | `git describe --tags` ＋ 變動路徑比對 | 「本次變動符合『必須打 tag』條件，但目前 live 版本不在任何 repo tag 上」（T-021 P2-1）|

> 舊 repo 只看 **tracked** 變動：未追蹤的本機專屬 skill 是常態，全算進來會讓這條提醒
> 每次 pull 都誤報，反而被忽略。T-020 P1-1 執行後，舊 repo 的 tracked 狀態已乾淨（0 筆），
> 這條提醒只在真的有人改了舊 repo 的 tracked 檔案時才會響。

四者都用 `readlink`／`cmp`／`git status`／`git describe`，**不寫入任何檔案**；`~/.claude/skills/` 不存在時
直接跳過、維持 `exit 0`（跨機器相容）。行為驗證見
[tests/post-merge-drift-check-test.sh](../tests/post-merge-drift-check-test.sh)。

## Git 主分支守衛範圍與限制（T-034）

主守衛逐次檢查本機 `git push`、`git commit`、`git merge`，支援完整 Git 路徑、
`rtk [proxy]`、`env`、`command`／`exec`／`nohup`／`time`／`timeout`／`nice`／`sudo` 前置詞、
`bash`／`sh`／`zsh -c` 與 `eval` 靜態字串。命令分隔符不需前後空白；各次呼叫
依頂層 payload `cwd` → 舊 `tool_input.cwd` → hook `pwd` 取得起點，再套用依序的
`cd` 與該次 Git 的 `-C`／`--work-tree`。僅實體路徑位於 `$HOME/.agents` 下才豁免，
一般 repo 內的 `.agents` 不豁免；查明無 remote 的 repo 維持放行。

緊急豁免只接受整條指令最後、引號外的 shell 註解 `# --allow-master`：

```bash
git push origin main # --allow-master
```

commit 訊息、echo 字串、一般參數或包裝殼字串中的同名文字不構成豁免。
降級守衛採相同結尾註解規則，擋下所有 Git 寫入，不另推導目標分支；無 Python、
非法 JSON 或缺少 command 時一律攔截。主守衛無法解析 payload 時對可辨識的 Git
寫入採保守攔截；shell 引號未閉合或遞迴過深時也攔截。

這是靜態命令守衛，不是完整 shell／Git 語意執行器。`xargs git`、變數展開成指令、
shell 函式與 alias、動態展開結果、Git alias、自訂 Git 執行環境
（如 `GIT_DIR`、`--git-dir` 與額外設定）、push 設定／wildcard refspec、複雜的
條件／管線控制流程不在本單保證範圍。查詢只讀本機 Git 資料，不聯網。
`--all`／`--mirror` 一律保守攔截（無 remote 與 `.agents` 例外仍適用）。

### 豁免與 `gh pr merge` 的裁決（2026-11-28，T-037）

- **保留結尾註解豁免，不完全移除**：守衛防的是 AI「不小心」動到 main；在指令結尾刻意加 `# --allow-master`
  不屬於意外。守衛也不是擋得住刻意繞過的安全邊界（代理可以改用腳本 push）。
  守衛只提供這個技術上的出口，**能不能用由各專案政策決定**：本 repo 依 [CLAUDE.md](../CLAUDE.md)
  main 只由維護者手動處理；原始私有 repo 也在 2026-11-28 經維護者裁決，依其 T-134 廢除 AI 的
  hotfix 例外（該 repo 以 T-154 修改文件）。
- **舊寫法已失效**：`git commit -m "..." --allow-master` 會被 git 以 `unknown option` 拒絕；
  把 `--allow-master` 寫在 commit 訊息最後一行，只能靠 T-034 以前的「子字串豁免」才會放行，
  而這個漏洞已刻意封鎖（歷史上 `git push origin main --allow-master 2>&1 || git push origin main`
  就靠它推上 main）。守衛擋下時的訊息會提示新寫法。
- **`gh pr merge` 不納管**：本機歷史紀錄共 248 次、12 個專案目錄，是使用者核准 PR 後的正式合併途徑，
  PR 與 CI 本身就是閘門；擋下會打斷這些專案的流程。是否允許 AI 執行由各專案的 PR 政策決定；
  需要硬性保證「main 只由人工合併」的 repo，應改用 GitHub branch protection，而不是全域 hook。

hook 收到 RTK 改寫前的原始命令；fixture 保留真實 PreToolUse payload
的 key 結構。`verify-check-hook.sh` 共用主守衛的命令解析模式，從各 commit 目錄
向上找 todo，並只呼叫自身旁的 `verify-check.sh`，不使用硬編碼的 live 副本。

第 1 輪修正補充：`<<`／`<<-` 支援單引號、雙引號及未加引號的分隔字；
heredoc 內文直到單獨一行的終止字為止，一律視為資料，`<<-` 允許前置 tab。
`<<<` 是 here-string，不會吞掉後續命令。未加引號的 heredoc 內文中的 `$(...)` 不檢查。
一般命令中的反引號及 `$()` 內容（含雙引號內）會遞迴檢查；單引號內的字樣是資料。
引號外的重導向運算子與目的檔案不列入 refspec；重導向目的內的 command substitution
仍會檢查。`timeout` 會略過選項與時間參數、`nice` 支援 `-n N`、`sudo` 支援常見
帶值選項與 `--`；這些包裝程式不會真的由守衛執行。`xargs git` 仍為已知限制。

## zsh 修飾符陷阱提醒（T-047）

`destructive-check.js`（掛載於 `PreToolUse[Bash]`）在未命中破壞性指令規則時，會額外檢查
macOS zsh 參數展開修飾符陷阱（詳見 [docs/zsh-known-issues.md](../docs/zsh-known-issues.md) 陷阱一）：

- 先排除單引號字串與 heredoc 內文（涵蓋 `<<EOF`、`<<'EOF'`、`<<"EOF"`、`<<-EOF`），再比對未加大括號且未跳脫的 `$var:[ehrualtAPQs]`。
- 命中時在 stdout 輸出 `{"hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"..."}}` 並回傳 `exit 0`（只提醒、不攔截，且讓模型看得到）；同一條指令最多列 3 個命中。
- 若同一條指令同時命中破壞性規則，維持原本的破壞性告警（stderr + `exit 1`），不輸出 JSON 提醒。
- 僅偵測陷阱一；陷阱二（NOMATCH）與陷阱三（不切詞）因靜態誤報率過高，僅保留於文件規範。
