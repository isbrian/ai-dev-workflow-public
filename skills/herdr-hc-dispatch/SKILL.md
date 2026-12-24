---
name: herdr-hc-dispatch
description: Use when Claude acts as Leader and dispatches work to child agents through Herdr's hc CLI — 「派工給 agy」「rd-gemini」「派工給 Codex」「三角色」「多代理」「用 hc 派工」「hc run / hc send / hc wait」「額度用完換人接手」「agy 偵測不到換 Codex」, following up with or reclaiming a child agent, rd-gemini / Codex unavailable or quota exhaustion failover, when `hc wait` returns early (idle/turn 0), or when `which herdr` finds nothing and you are unsure whether Herdr is installed. 全區通用：任何專案都適用，專案 CLAUDE.md 可覆寫。
user-invocable: true
metadata:
  version: 2.9.0
  last_reviewed: 2026-12-24
  origin: 2026-11-18 單一 Codex 派工（下游專案 A T-106）；2026-11-27 依 Herdr 研究專案 T-004～T-008 升級 v2，同日因 Gemini CLI 無法登入使用退役原 rd-gemini（v2.2）；2026-11-28 依 ai-dev-workflow T-034 補三層驗收第 3 層（補跑寫檔檢查、真實輸入對抗測試）（v2.4）；2026-11-29 依 ai-dev-workflow T-044 納入 Antigravity CLI（agy）重新啟用 rd-gemini 作為 Tier 1 優先 RD（v2.5）；2026-11-29 依 ai-dev-workflow T-056 補充信任對話框按完要確認、未通過再按一次（v2.7.1）；2026-11-30 依 ai-dev-workflow T-058 收編 agy-helper 至 herdr/bin/agy-helper 並補入啟動、角色規則抽取與事後稽核用法（v2.7.2）；2026-11-30 依 ai-dev-workflow T-061 定位為 Herdr 派工唯一詳細正本並補齊舊規約區塊細節（v2.8.0）；2026-11-30 依 ai-dev-workflow T-063 更正 Leader 只能由 Claude 擔任（v2.8.1）；2026-11-30 依 ai-dev-workflow T-064 補齊 `hc wait` 連續 timeout 畫面無變化的僵死斷路器（v2.8.2）；2026-12-24 依 ai-dev-workflow T-070 調整公開版為三角色（Leader × rd-gemini × rd-codex），新增部署時 agy 偵測與接力終點改為 Leader 自行接手（v2.9.0）
---

# Herdr hc 派工（Leader → 多代理子代理）

> **選用元件說明**：Herdr 整組為**選用元件**（未安裝 `herdr-core` 仍可正常使用本 repo 其餘流程）。
>
> 本 skill 是 Herdr 派工的**唯一詳細正本**；Leader 只能由 Claude Code 擔任，Codex 只以 `rd-codex` 子代理身分參與。`CLAUDE.md`／`AGENTS.md` 的 Herdr 區塊只保留核心紀律。

開場宣告：「我用 herdr-hc-dispatch skill 派工。」

## 核心原則

1. `hc` 的完整手冊用 `hc --skill` 查看，指令細節以 `hc <cmd> --help` 為準。**本 skill 不重複手冊**，只記錄在使用者機器上實測過、手冊沒寫或照做會出錯的事。
2. **子代理的「完成」只是自我回報**：狀態欄、回報內文、磁碟事實三者可能互相矛盾。完成與否只看 Leader 自己的驗收（見「三層驗收」）。
3. **Leader 負責決策、規劃、拆解、驗收與彙整報告**，實作工作儘量都派出去，小改動也一樣（不派要在回報說明理由）；但多步驟批次檢核（迴圈、管線）與三層驗收的重跑由 Leader 自己做。
4. 子代理**一律不得 `git push`** 或執行跨範圍破壞性指令；commit 由 Leader 驗收後統一做。

## 本機事實

| 項目 | 事實 |
|---|---|
| 執行檔 | `~/.local/bin/hc`（herdr-core，**可能不在 PATH**，用完整路徑或 `HC=~/.local/bin/hc`）。`which herdr` 找不到是正常的：`herdr` 是舊版 TUI |
| 是否在 Herdr 裡 | `echo $HC_TERMINAL_ID` 有值（例如 `t2p`）即是；派工前先記下自己的位址 |
| Templates | `~/.config/herdr-core/templates/`：`rd-gemini`（本機有 `agy` 時部署）、`rd-codex`（`hc templates` 可列出；`hc-gemini` 與退役範本維持自動備份移除）。**正本在 `ai-dev-workflow/herdr/`**，由 `bootstrap/install.sh` 部署；要改請改正本，見 `herdr/README.md` |
| `agy` 輔助工具 | `~/.local/bin/agy-helper`（正本 `ai-dev-workflow/herdr/bin/agy-helper`，由 `bootstrap/install.sh` 部署；純 Python 3 標準函式庫，提供 `launch`、`role-body`、`audit`） |
| `hc put` 落點 | `~/.local/state/herdr-core/default/files/<t>/`（在 worktree 外） |

禁止在 Herdr pane 裡再開 `tmux`，否則 OSC 7501 狀態會傳不出來。

## 角色配置（三角色：Leader × `rd-gemini` × `rd-codex`）

| 角色 | Template | 狀態回報 | 定位與限制 |
|---|---|---|---|
| 資深 RD／Technical PM（`agy`） | `rd-gemini` | 原生偵測（`agent: antigravity`） | **Tier 1 優先**。預設 `agy --mode auto`；正式派工禁止無頭模式 `agy -p`。無沙盒、可寫 `.git` 與 bind 埠，任務必須寫明禁止動作 |
| 資深 RD／Technical PM（Codex） | `rd-codex` | 原生 OSC 7501 | **Tier 2**（與 `rd-gemini` 同時只啟用其一）。用 ChatGPT 額度（週額度要留意）。`workspace-write` 下 `.git` 唯讀、不能 `hc send` |

**兩個 RD 同時只啟用其一**：優先順序 `rd-gemini` > `rd-codex`；任一時刻只啟動 `rd-gemini` 或 `rd-codex` 其中之一，不能兩個一起開來並行寫碼。RD 正在 `working` 時，新任務排隊等待。

### `rd-gemini` 可用性判斷

- **部署時判斷**：`herdr/deploy.sh` 偵測不到可執行的 `agy` 時，不部署 `rd-gemini.md` 範本（目標已存在者先備份再移除；`--check` 模式會把無 `agy` 卻殘留 `rd-gemini.md` 回報為落差並 `exit 1`）。
- **派工前以 `hc templates` 判定**：Leader 派工前先看 `hc templates` 有無 `rd-gemini`——沒有就表示環境未安裝 `agy`，直接派 `rd-codex`，不要嘗試啟動 `rd-gemini`。
- **安裝後恢復**：本機安裝 `agy` 後重跑 `./bootstrap/install.sh`，即可自動補回 `rd-gemini` 範本。
- **執行期異常維持當次切換**：若本機已安裝 `agy`（有 `rd-gemini` 範本）但未登入、啟動失敗或額滿，當次改派 `rd-codex`，下次派工仍會依序嘗試 `rd-gemini`。

## 流程

### 1. 先對齊再派工

與使用者確認目標、範圍與驗收口徑。工單寫在 `todo/todo.md`（或規格書），prompt 指向工單，不把長規格塞進 prompt。

### 2. 隔離：開獨立 worktree

```bash
git worktree add -b feature/T-XXX .worktrees/rd-gemini
git worktree add -b feature/T-XXX .worktrees/rd-codex
```

任務中寫明可修改的檔案邊界。

### 3. 啟動與派工分離（強制）

**禁止**把任務塞進 `hc run ... <template> "<task>"`：`rd-gemini` 與 `rd-codex` 都會被 Trust／確認對話框攔下。一律先無任務啟動，等就緒再 `hc send`。正式派工給 `rd-gemini` **禁止**無頭模式 `agy -p`，一律 `hc run` 開 pane。

```bash
HC=~/.local/bin/hc
$HC run --bg --name rd-gemini --cwd "$WT" rd-gemini           # Tier 1 優先（hc templates 有 rd-gemini 時）
$HC run --bg --name rd-codex --cwd "$WT" rd-codex             # Tier 2（與 rd-gemini 只啟用其一）
```

| 角色 | 就緒判斷 | 注意 |
|---|---|---|
| `rd-gemini` | 首次進新 worktree 會跳「Do you trust this folder?」：`hc keys rd-gemini enter` 選信任；按完先 `hc wait`／`hc read` 確認畫面，若仍停在信任對話框就再按一次 Enter（2026-11-29 T-053、T-055、T-056 三次實測，第一次 Enter 都沒生效） | 公告橫幅會讓狀態顯示為 `blocked` 導致 `hc send` 被拒：先 `hc read` 確認畫面無對話框，再用 `hc send --force`。若 `hc templates` 無 `rd-gemini` 或啟動失敗，改由 `rd-codex` 接手（見步驟 6） |
| `rd-codex` | 每個新 worktree 都會跳 Trust 與 Hooks 對話框：`hc keys rd-codex enter`（Trust），Hooks 選「Continue without trusting hooks」（例如 `hc keys rd-codex 3` 再 `enter`），**不替 hooks 擴權** | 先 `hc read --lines 30` 看畫面再按鍵；若偵測不到 `codex`／template 或啟動失敗，由 Leader 自行接手（見步驟 6） |

**角色規則可能沒送到（`rd-gemini`／`rd-codex` 必查）**：template 的內文（Rules）只會跟「第一則訊息」一起送出。被信任或 Hooks 對話框擋住時 `first_message.sent` 為 `false`，**整段角色規則就此遺失**，之後的 `hc send` 不會補送（T-026 實測 Codex 回答 `NO_RULES`，`rd-gemini` 同理）。

所以解完對話框後先查，沒送到就由 Leader 把內文接在第一則任務前面：

```bash
$HC get rd-gemini | jq -c '.first_message'            # sent:false 或 null → 內文沒送到（rd-codex 同理）
ROLE="$(awk 'f>=2; /^---$/{f++}' ~/.config/herdr-core/templates/rd-gemini.md)"   # 取 frontmatter 之後的內文
$HC send rd-gemini "$ROLE

任務：請執行 todo/todo.md 的 T-XXX。只能修改 <路徑>，禁止 git 寫入動作。完成後自己跑測試。"
```

對 `rd-gemini` 也可改用 `~/.local/bin/agy-helper` 取代手動啟動、解資料夾信任框與抽角色規則（仍嚴格拒按工作區外權限確認）：

```bash
~/.local/bin/agy-helper launch --name rd-gemini --cwd "$WT" --json   # 檢查單一 RD、解信任框並回報 needs_role_prefix／needs_force_send
ROLE="$(~/.local/bin/agy-helper role-body)"                          # needs_role_prefix=true 時取得角色規則內文
```

（`rd-gemini` 與 `rd-codex` 一律不執行 `hc`、不轉派子代理、不做 git 寫入、最後一行用 `Status: DONE|PARTIAL|BLOCKED|QUOTA_EXHAUSTED`；內文確定送到後，後續追問不用再附。）

terminal 名稱不能長得像 id（`t106` 會被拒），用 `rd-codex`、`task-106` 這類名稱。

### 4. 等待：迴圈到終態（強制）

**禁止用 `sleep` 輪詢。** 用 `hc wait <name>`、`hc wait --children all|any`（`--children` 一定要帶值），或 `hc send --wait`。Herdr 可原生辨識 `rd-gemini`（`agent: antigravity`），`hc wait` 會正確回傳 `done`，可直接沿用 `hc wait` 與 `hc read`。

**`hc wait` 返回 ≠ 任務完成**：任何狀態變化（`idle→working`）都會返回；未信任 hooks 的 Codex 會先報 `Hook failed` 加一個假 `idle`。必須迴圈等到 `done`／`blocked`／`error`，並看畫面最後是正式回報、不是還在跑工具。

`hc send --wait` 回傳的判讀：

| `wait` 的內容 | 下一步 |
|---|---|
| `status: done` | 進入三層驗收 |
| `reason: timeout` | 先 `hc read --lines 40 <name>` 比對畫面是否有新進展；有進展則繼續 `hc wait`，若連續 2 次無變化則觸發下方僵死斷路器 |
| `reason: message` | 先處理送進來的訊息，再繼續等 |
| `status: blocked` / `error`，或程式已結束 | `hc read` 看畫面再決定 |
| `started: false` / `not_started` | 任務未開始；先 `hc read`，**不要直接重送** |

**僵死斷路器（防止子代理靜默掛死無限等待，T-064）**：

- 每次 `timeout` 返回後都必須先 `hc read --lines 40 <name>` 核對畫面最後輸出，嚴禁不讀畫面直接重跑 `hc wait`。
- 若終端狀態維持 `working`，且**連續 2 次 `timeout`（以預設 `--timeout 540` 計約 18 分鐘，或單一回合累計等待達 20 分鐘）畫面輸出完全無變化**，即判定為子代理內部指令 hang 死（如等待互動輸入或網路死鎖）→ 立即停止等待，執行 `hc kill <name>` 與 `hc rm <name>` 回收，檢查 `git status`／`git diff` 後依步驟 6 接力鏈切換或向使用者回報阻塞點。

**`hc wait --output <text>` 的限制**（`--help` 有寫前兩點，第三點沒寫；2026-11-27 實測）：

- 純文字比對，**一次只能一個字串**：`--output "A|B"` 會被當成字面 `A|B`，永遠不命中。要等兩種字串就分兩次等，或等逾時後 `hc read` 判斷。
- 只比對 **wait 開始之後**印出的輸出：wait 前已在畫面上的字不會命中，所以先 `hc read` 再決定要不要等。
- **命中和逾時的 exit code 都是 0**：只能讀 JSON 的 `reason`（`output`＝命中、`timeout`＝逾時），不要用 `$?` 判斷。

### 5. 三層驗收（每次終態都做，不能省）

1. **內文**：`hc read --lines 60 <name>`，找 `Status:` 行，區分 `DONE` 與 `PARTIAL`／`BLOCKED`／`QUOTA_EXHAUSTED`。
2. **磁碟**：`git status --short`、`git diff --stat`，確認只動到允許範圍；自己讀 diff（子代理常漏狀態共用類的邊界 bug）。
3. **Leader 親自重跑** lint、測試與關鍵驗收指令，不引用子代理的「全部通過」。sandbox 內跑不了的驗收（uv cache、bind socket、Node 版本）一律在 sandbox 外重跑。

第 3 層還要補兩件事（2026-11-28 ai-dev-workflow T-034 實測）：

- **補跑寫檔檢查**：子代理寫的檔案不會經過 Leader 端的 `PostToolUse[Write|Edit]` hook（`check-unicode-safety.js`、`ja-vocab-check`）；rd-codex 又是以「Continue without trusting hooks」啟動，它自己那邊的 hook 也不會跑。兩邊都沒檢查，所以驗收時對每個變更檔案補跑：

  ```bash
  node ~/.claude/scripts/check-unicode-safety.js <檔案>
  bash ~/.claude/scripts/ja-vocab-check.sh <檔案>   # 文件類檔案
  ```

  若執行者為無沙盒的 `rd-gemini`（`agy`），可直接用 `agy-helper audit` 一次核對 `HEAD`／`stash`、檔案邊界並補跑上述兩支寫檔檢查：

  ```bash
  ~/.local/bin/agy-helper audit --repo "$WT" --base-head "$BASE_HEAD" --base-stash-count 0 --allow <允許路徑> --json
  ```

- **不能只重跑子代理自己寫的測試**：測試是它依自己的理解寫的，它沒想到的情況測試也不會涵蓋。改到對外介面（hook payload、CLI 參數、檔案格式）或安全邊界時，Leader 要用**真實輸入形狀**另寫對抗測試，同時涵蓋「該擋的有擋」與「不該擋的沒誤擋」。實例：T-034 第一版 probe 130／0 全過，Leader 以真實 payload 對抗測試抓到 7 項（含 heredoc 內文含撇號即誤攔）；T-046 第 2 輪 `agy` 自測全過，但 Leader 的對抗測試抓到 token 外洩。

RTK hook 環境下 `npm run lint` 會被改寫成 `rtk lint`（ESLint），改用 `rtk proxy npm run lint`。

追問修正上限 2–3 輪；超過就整理阻塞點交使用者拍板。

### 6. 可用性與額度接力

```text
Tier 1 rd-gemini (agy) ──無範本／啟動失敗／未登入／額滿──▶ Tier 2 rd-codex ──偵測不到／啟動失敗／未登入／額滿──▶ Leader 自行接手
```

**同時只啟用一個 RD**：優先順序 `rd-gemini` > `rd-codex`，任一時刻只啟用其中之一；切到下一層前先回收前一個 RD。

**Tier 1（`rd-gemini`）→ Tier 2（`rd-codex`）觸發條件**：

1. **派工前無 `rd-gemini` 範本或啟動失敗**：`hc templates` 無 `rd-gemini`（部署時未偵測到 `agy`，直接跳過不嘗試啟動）、`hc run ... rd-gemini` 啟動失敗／進程秒退／未登入，或解完信任對話框後無法進入待命狀態 → **改派 `rd-codex` 起手執行**。
2. **執行中額滿／限流**：子代理回報 `Status: QUOTA_EXHAUSTED`，或 `hc read` 畫面見額滿／限流錯誤 → 回收 `rd-gemini` 後切換由 `rd-codex` 接手續作。

**Tier 2（`rd-codex`）→ Leader 自行接手觸發條件**：

1. **派工前／啟動期偵測不到 `rd-codex`**：`command -v codex` 不存在、`hc templates` 無 `rd-codex`、`hc run ... rd-codex` 啟動失敗／進程秒退／登入失效，或解完對話框後逾時未進入待命提示列 → **由 Leader 自行接手實作，並在最終回報寫明理由**。
2. **執行中額滿／限流**：子代理回報 `Status: QUOTA_EXHAUSTED`，或 `hc read` 畫面見 `429`／`usage limit`／`quota` → 回收 `rd-codex` 後由 Leader 自行接手續作，並在最終回報寫明理由。

**接力 SOP**：

1. 沿用同一個 worktree，絕不重開分支重做。
2. 切換到 `rd-codex` 時，Leader 看 `git status --short`、`git diff --stat`，寫 `handoff.md`（原目標／已完成變更／剩餘待辦／驗收指令），並明確告知：「你目前代理原角色職責，先讀磁碟現況再從未完成處續作，勿重複已完成的修改。」
3. 由 Leader 自行接手時，仍須比照三層驗收的精神自行重跑測試、補跑寫檔檢查與對抗測試，並在回報中寫明接手理由。

### 7. 結案回收

驗收通過後依序：`hc kill <name>` → `hc rm <name>` → 移除暫存 worktree 與已合併分支 → `hc ls` 確認子終端歸零 → 向使用者一次性結構化總結（已確認、未確認、剩餘風險分開寫）。

## 單一 RD 的最小流程

只派單一 RD 時，先以 `hc templates` 確認有無 `rd-gemini`；有則優先用 `rd-gemini`（若無範本或額滿，改用 `rd-codex`；兩者皆不可用時由 Leader 自行接手）：

```bash
HC=~/.local/bin/hc
$HC run --bg --name task-001 --cwd "$PWD" rd-gemini      # 無 rd-gemini 範本或不可用時改 rd-codex
# 解信任（／Hooks）對話框，並確認角色規則是否送到（見步驟 3；沒送到就把 template 內文接在任務前）
$HC send --wait --timeout 540 task-001 "$ROLE

任務：請執行 todo/todo.md 的 T-001……（禁止 git 寫入動作）"   # Bash timeout 要設得比 --timeout 長
$HC read --lines 80 task-001
$HC send --wait --timeout 540 task-001 "追問……"        # 同一對話保留前文
$HC kill task-001 && $HC rm task-001
```

## agy（`rd-gemini`）專屬注意

- **禁止無頭模式 `agy -p`**：權限被拒時整輪沒有產出，卻仍回報 `status: SUCCESS`、exit 0（僅 stderr 見 `jetski: no output produced`），且 Herdr 介面看不到。一律用 `hc run` 開 pane。
- **信任對話框可能要按兩次 Enter**：首次進新 worktree 用 `hc keys rd-gemini enter` 選信任後，先 `hc wait`／`hc read` 確認畫面已進入待命；若仍停在「Do you trust this folder?」對話框，再按一次 Enter（2026-11-29 T-053、T-055、T-056 三次實測，第一次 Enter 都沒生效）。此處僅限資料夾信任對話框，**不可**延伸為代按 workspace 外的檔案權限確認。
- **公告橫幅誤報 `blocked`**：Herdr 顯示 `blocked` 導致 `hc send` 被拒時，先 `hc read` 確認畫面沒有對話框，再用 `hc send --force`。
- **讀取 workspace 外檔案的權限確認**：會跳出互動確認；Leader 代按會被 Claude auto mode 判為 Undermining Oversight 擋下——**不准繞過**，請使用者在 pane 內選擇，或在任務內容裡避免讀取 workspace 以外的檔案。
- **無沙盒限制**：`agy` 可以寫 `.git`、bind 埠；任務必須寫明禁止的 git 寫入動作。唯讀任務也在任務內容寫明禁止改檔，事後由 Leader 用 `git status`／`git diff` 確認沒有改動。
- **對抗測試必備**：實作類工作通常需 2～3 輪，驗收必含 Leader 自己寫的對抗測試。
- **Worktree 內的 git 限制**：在 Git Worktree 內無法執行 git（連唯讀指令也會報 `fatal: not a git repository`，因 `.git` 指向上層目錄而讀不到）；需要 git 歷史或 diff 的工作，由 Leader 先查好並寫進任務內容，RD 不得嘗試繞過。

## Codex（`rd-codex`）專屬注意

| sandbox | 用途 |
|---|---|
| `read-only` | 審查、分析、第二意見；回答只能 `hc read` |
| `workspace-write` | 寫檔、跑測試；prompt 寫明可改哪個目錄。長回答請它寫到檔案再由 Claude 讀 |

不用 template 直接跑 `codex` 時**一定要加 `--no-daemon`**，否則它執行的指令會跑在 hc 外面。

- `workspace-write` 下 `.git` 唯讀，Codex 開不了分支也 commit 不了，會跳核准提示（`blocked`）。**Claude 用 `hc keys <t> y` 替它核准會被 auto mode 以「Undermining Oversight」擋下——不要繞**。Claude 先建好分支；若已卡在核准提示，用 `hc keys <t> esc` 拒絕再補送指示。
- sandbox 裡的 Codex 不能 `hc send`（`cannot open core lock: Operation not permitted`），任務寫明「不要執行 hc send」，由 Leader 的 `send --wait` 等結果。
- 規格超出執行者權限邊界（例如改契約）時，先取得使用者授權並寫進任務，否則 Codex 會正確地停在開工前。
- 研究分析類：要網路的部分由 Claude 在 sandbox 外做，快取放在 repo 內已 gitignore 的路徑；Codex 臨時 heredoc 算出的數字要另寫獨立程式重算。

## 常見錯誤

| 錯誤 | 正確做法 |
|---|---|
| `which herdr` 找不到就認定沒安裝 | 檢查 `~/.local/bin/hc` 和 `$HC_TERMINAL_ID` |
| 沒看 `hc templates` 就直接啟動 `rd-gemini` | 先以 `hc templates` 確認有無 `rd-gemini`；沒有代表部署時未偵測到 `agy`，直接派 `rd-codex` |
| 用無頭模式 `agy -p` 正式派工 | 禁止無頭模式（權限被拒仍回 `status: SUCCESS`、exit 0）；一律 `hc run` 開 pane |
| 同時開啟 `rd-gemini` 與 `rd-codex` 並行寫碼 | 兩個 RD 同時只啟用其一，優先順序 `rd-gemini` > `rd-codex` |
| `hc run ... <template> "<任務>"` | 先無任務啟動、等就緒，再 `hc send` |
| 以為 `rd-gemini`／`rd-codex` 已收到 template 的 Rules | `hc get <name>` 看 `first_message`；沒送到就把內文接在第一則任務前 |
| `rd-gemini` 因公告橫幅顯示 `blocked` 被拒就重啟 | 先 `hc read` 確認畫面無對話框，再用 `hc send --force` |
| `rd-gemini` 讀 workspace 外檔案跳權限確認時由 Leader 代按 | 不准繞過（會被 auto mode 判為 Undermining Oversight）；請使用者在 pane 內選擇，或在任務中避免讀 workspace 外檔案 |
| 沒在 `rd-gemini` 任務寫明禁止 git 寫入或唯讀限制 | `agy` 無沙盒，可寫 `.git` 與 bind 埠；任務必須寫明禁止動作，唯讀任務事後用 `git status`／`git diff` 確認 |
| `hc wait` 一返回就當完成 | 迴圈到 `done`／`blocked`／`error`，再做三層驗收 |
| `hc wait` 連續 `timeout` 卻不讀畫面、無上限繼續等 | 每次 `timeout` 先 `hc read --lines 40` 比對畫面；連續 2 次（或累計 20 分鐘）畫面無變化即判定 hang 死，`hc kill`＋`hc rm` 後走接力鏈 |
| 轉述子代理的「完成」 | 讀內文 `Status:`、看 diff、自己重跑驗收 |
| 只重跑子代理自己寫的測試就算驗收 | 改到對外介面或安全邊界時，用真實輸入形狀另寫對抗測試（該擋／不該擋都要測） |
| 以為子代理寫的檔案有經過 hook 檢查 | 對變更檔案補跑 `check-unicode-safety.js`、`ja-vocab-check.sh` |
| `rd-gemini`／`rd-codex` 偵測不到或額滿還卡著等 | 依接力鏈 `rd-gemini` → `rd-codex` → Leader 自行接手切換（沿用同 worktree，Leader 接手須於回報寫明理由） |
| `hc wait --children` 不帶值 | `--children all` 或 `--children any` |
| 不加 `--bg` 就啟動 | 一定加 `--bg`，否則對方畫面灌進自己的輸出 |
| 用 `sleep` 或輪詢等待 | `hc wait`／`send --wait` |
| `hc read` 看到 `+ N lines (⌃t to expand)` 就以為不完整 | 那是 Codex TUI 折疊工具輸出，最後回報仍完整；要全文請它寫檔 |
| 用完的 terminal 一直開著 | `hc kill` + `hc rm`，`hc ls` 確認歸零 |
