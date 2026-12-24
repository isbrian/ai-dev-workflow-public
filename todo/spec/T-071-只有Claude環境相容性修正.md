# T-071 只有 Claude 環境相容性修正

更新時間：2026-12-24

## 基本資訊

| 項目 | 內容 |
|------|------|
| 分支 | `feature/T-071-只有Claude環境相容性修正`（完成後改名 `end/...`，`--no-ff` 併入 `develop`；`main` 由維護者處理） |
| 影響範圍 | `bootstrap/install.sh`、`scripts/verify-environment.sh`、`hooks/context-monitor.sh`、`skills/dispatch-task-execution/SKILL.md`、`skills/grill-me/SKILL.md`、`README.md`、相關測試（`tests/hook-registration-test.sh` 等） |
| 版本契約 | 命中必打 tag 條件（install.sh／verify-environment.sh 行為變更）；依 T-069 D6 於新初始 commit 統一打 `v1.0` |
| 來源 | 2026-12-24 檢測：沙盒模擬「只有 Claude Code」的 Mac（暫存 HOME、PATH 只留系統目錄），實跑 install.sh、verify-environment.sh 並以真實 payload 觸發 12 支 hook |

## 背景與目的

公開版宣稱「最小安裝僅需 Claude Code」，但檢測發現新使用者照 README 操作會遇到錯誤或必定失敗的驗證。要在重做初始 commit、轉公開之前修正。

## 檢測發現與修正方式

| # | 嚴重度 | 發現（證據） | 修正 |
|---|--------|------|------|
| F1 | 🔴 | `install.sh` 1.9 不分情況部署 `~/.local/bin/git` 墊片；實測會把使用者 PATH 上自己的 git 換成 `/usr/bin/git`。墊片只為保護「`~/.claude/skills` 本身是 git repo」的舊佈局，`verify-environment.sh` 也只在該條件下要求墊片 | `install.sh` 只在受保護的舊 repo 存在時部署（判斷條件與 `verify-environment.sh` 相同：`${AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR:-$HOME/.claude/skills}/.git` 為目錄），否則印出 skip 說明。墊片本身不改 |
| F2 | 🔴 | `verify-environment.sh` 在選用的 `usage-statusline` 未安裝時設 `tp_bad=1` → exit 1，新使用者最小安裝後必定失敗 | 第三方工具「未安裝」改為 `skip`（說明為選用、還原方式），不計失敗；`error`（manifest 缺欄位）與 `drift`（已安裝但 SHA 不符）維持失敗 |
| F3 | 🟡 | 無 node 時 `destructive-check.js`、`check-unicode-safety.js` 每次觸發 exit 127（Claude Code 持續顯示 hook 錯誤，破壞性指令防護失效），但 `install.sh` 仍建議註冊、`verify-environment.sh` 仍要求註冊 | 兩個入口在 `required = [` 區段內新增相同的輔助函式（例如 `needs_node(name)`，副檔名 `.js` 即需要 node），node 是否可用由呼叫端以參數傳入。無 node 時：`install.sh` 不把 node hook 放進建議 JSON，改印警告（安裝 Node.js 後重跑會再提示）；`verify-environment.sh` 對未註冊的 node hook 印 `skip` 不計失敗。有 node 時行為不變。HR-4 一致性測試必須通過 |
| F4 | 🟡 | `install.sh` 不改寫 `settings.json`，hook 要使用者手動合併後才生效；README 寫「即可啟用全域 hook 腳本」過度樂觀 | README 最小安裝說明改為：install.sh 部署腳本並印出建議 JSON，使用者合併到 `~/.claude/settings.json` 後 hook 才生效；合併前 `verify-environment.sh` 會回報 `E_SETTINGS_MISSING` |
| F5 | 🟡 | README 前置需求自相矛盾：寫「僅需 Claude Code」卻列 Python 3.11＋uv、Node 24 | 前置需求改為分層：必要＝Claude Code、git、python3（macOS 需 Xcode Command Line Tools）；建議＝Node.js（兩支安全 hook 需要）；開發／測試＝Python 3.11＋uv |
| F6 | 🟢 | `hooks/context-monitor.sh`（70% 訊息）與 `skills/dispatch-task-execution/SKILL.md:112` 要求執行 `/session-handoff`，公開版沒有此 skill；`skills/grill-me/SKILL.md` 引用 `/brainstorm`（未收錄） | 改為直接寫入 `plans/session-handoff-*.md` 交接檔（frontmatter 依 dispatch-task-execution SKILL.md 規範），與 90% 訊息一致；grill-me 的 `/brainstorm` 標註「選用，本 repo 未收錄」 |
| F7 | 🟢 | `verify-environment.sh` rtk 警告寫「settings.json 的 PreToolUse 是 rtk hook claude」，是維護者個人設定 | 只有 `settings.json` 實際註冊了 rtk hook 而 rtk 未安裝時才 warn；否則印 `skip: rtk 未安裝（選用）` |
| F8 | 🟢 | README 第 113–118 行描述維護者本機「22 支本機專屬 skill」的舊 repo | 改寫為通用條件敘述：「若 `~/.claude/skills` 本身是 git repo 且含未追蹤項目，install.sh 才部署 git clean 墊片」 |

## 規格撰寫前盤點

| 檢核項目 | 結果 | 不改或已列入影響範圍的理由 |
|---------|------|---------------------------|
| 同概念盤點（`grep`） | `git-clean-guard`／`.local/bin/git`：install.sh、verify-environment.sh、README、`tests/git-clean-guard-test.sh`、`scripts/hooks/post-merge`；`usage-statusline`／`tp_bad`：verify-environment.sh、`tests/statusline-test.sh`；`required = [`：install.sh、verify-environment.sh、`tests/hook-registration-test.sh`（HR-4）；`session-handoff`：context-monitor.sh、dispatch SKILL.md、CHANGELOG（歷史） | 全部列入；CHANGELOG 歷史條目不改；post-merge 只讀檢查舊 repo 工作樹是否乾淨，無舊 repo 時應已略過，實作時確認 |
| 既有假設盤點 | ① HR-4 以 AST 比對兩個入口 `required = [` 至 `\npath` 區段的清單與函式定義。② `install.sh` 的 python 檢查失敗只警告、不改 exit code。③ `verify-environment.sh` 的 exit 1 條件為 `rule_bad／hooks_bad／tp_bad／hook_paths_bad／guard_bad／herdr_bad` | ① 輔助函式放在該區段內，兩邊逐字相同。② 維持。③ F2、F3 只改各自的旗標設定條件 |
| 安全邊界列舉 | 墊片部署條件（舊 repo 不存在、為檔案而非目錄、符號連結）；node 偵測（PATH 無 node、node 不可執行）；第三方工具 drift 仍須失敗（不可把竄改漏報成 skip） | 列入對抗測試 |
| 環境差異 | rd-gemini worktree 無 `.venv`、無 git；`install.sh`／`verify-environment.sh` 只能在暫存 HOME＋clone 的 repo 執行，嚴禁對真實 HOME 執行 | 子代理只改檔並跑 `tests/` 內既有沙盒化測試；Leader 以 T-071 沙盒腳本重跑檢測 |

## 驗收標準

- [ ] 沙盒（只有系統工具、無 node）：`install.sh` exit 0、不部署 `~/.local/bin/git`、建議 JSON 不含 node hook 並有警告；依建議 JSON 合併 `settings.json` 後 `verify-environment.sh` exit 0
- [ ] 沙盒（有 node）：建議 JSON 含 node hook；合併後 `verify-environment.sh` exit 0
- [ ] 沙盒（舊 repo 存在）：仍部署墊片，`verify-environment.sh` 回報 ok
- [ ] 第三方工具已安裝但 SHA 不符時 `verify-environment.sh` 仍 exit 1
- [ ] `grep -rn '/session-handoff'`（排除 CHANGELOG）為 0
- [ ] `bash tests/run-all.sh --mode repo` 失敗 0（含 HR-4）；寫檔檢查失敗 0；新增斷鏈 0
