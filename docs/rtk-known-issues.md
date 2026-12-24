---
type: reference
generated_at: 2026-10-25_0430
scope: RTK（Rust Token Killer）在 Claude Code 環境的已知陷阱
---

# RTK 已知陷阱

`~/.claude/RTK.md` 的前半段由 `rtk init -g` 產生與管理（重跑會覆寫）。這份是
「Known Issues」的權威備份——被覆寫時從這裡還原，再貼回 `~/.claude/RTK.md`。

**`~/.claude/RTK.md` 收錄範圍（2026-11-28 T-039；2026-11-29 T-049 加入第九節）**：第一、二、三、六、七、八、九節，以精簡版貼入
（每個 Claude session 都會載入，只放 AI 日常操作會踩到的陷阱）。第四、五節屬維護資訊，只留在本檔。
本檔新增或修改上述各節時，要同步更新 `~/.claude/RTK.md`；兩台主機各有一份，需各自更新。

## 一、`git push` 的「up-to-date」會掩蓋「推錯分支」

push 輸出經 hook 摘要後只剩 `ok (up-to-date)` 之類的單行，看不出實際推送的是哪個
ref、遠端停在哪個 commit。若期間有其他 hook 變更了當前分支（實例：2026-09-14 下游專案 B
專案，某 hook 在 commit 前自動把 HEAD 從 `main` 切到 `develop`，導致 commit 落在
develop，而 `git push origin main` 推的是未變動的本地 `main`），此時 up-to-date
**技術上正確但完全誤導**，且可能留下「tag 指向的 commit 不在任何遠端分支上」的懸空狀態。

**凡需要精確分支／ref 狀態的指令（`push`、`status -sb`、`branch -vv`、`reflog`、
`checkout` 後的確認），一律用 `rtk proxy git ...` 取原始輸出**，並以
`rtk proxy git ls-remote --heads --tags origin` 對照遠端真實 ref，不要相信摘要輸出。
推送後的驗收標準是「遠端 ref hash == 本地 HEAD hash」，不是 push 指令回報成功。

## 二、`git log --pretty='%H %P' -1 <ref>` 欄位錯位

透過 hook 被 rtk 過濾/摘要化後，`%H`（commit 自身 hash）與 `%P`（parent hash）的對應
會錯位——常見症狀是查某個 merge commit 的 parent，結果印出的 `%H` 其實是別的 commit
（例如某個 parent 的 hash），導致抓錯 base/head。

**任何需要精確解析 `git log --pretty` 輸出的場景（尤其是找 merge commit 的 parent
hash，例如算 QA 的 `--base`/`--head`），一律改用 `rtk proxy git log ...` 拿原始未
過濾輸出**，不要信任 hook 自動改寫後的結果。

## 三、`git commit` 的訊息也會被摘要

commit message 內含 `main`／`master` 等字眼時，摘要後的訊息可能與原意不符；需要
逐字比對 commit 訊息時用 `rtk proxy git log -1 --format=%B`。

## 四、`rtk init -g` 的兩個副作用

1. **非互動模式會拒絕改 `~/.claude/settings.json`**（預設答案 N），只印 MANUAL STEP；
   要套用就自己把 hook 寫進去。
2. **會覆寫 `~/.claude/RTK.md`**（前半段的指令區）。這份 Known Issues 因此另存於本
   檔案，作為權威備份。

## 五、`rtk gain` 的 hook 偵測只認官方格式

`rtk gain` 用「設定裡的 hook command 是否為 `rtk hook claude`」判斷有沒有裝好 hook。
若寫成 `command -v rtk >/dev/null 2>&1 && rtk hook claude || exit 0` 這種條件式，
rtk 會誤報 `[warn] No hook installed`。已改回官方格式。

## 六、`rtk ls` 在繁中語系（`zh_TW.UTF-8`）與特定旗標下輸出 `(empty)` 或報錯

2026-11-27 交叉審查以 RTK 0.37.2 實測：macOS BSD `/bin/ls -la` 在
`LANG=zh_TW.UTF-8` 下輸出中文月份（例如 `11月 27`），RTK 的英文月份解析器因此
丟棄全部項目，印出 `(empty)`，但仍回傳 exit 0，不能據此認定目錄為空。

- `rtk ls -d .`／`rtk ls -ld .` 同樣輸出 `(empty)`。
- `rtk ls -1`／`rtk ls -A`／`rtk ls -F` 會觸發 `ls: invalid option`。
- 標準繞法為 `rtk proxy ls ...`，保留原生 `ls` 的語系與旗標行為。
  若只需避開中文月份解析問題，可用 `LC_ALL=C rtk ls ...`；此方式不解決旗標限制。

## 七、RTK 改寫 hook 與 Claude Code auto mode 衝突

2026-11-27 複驗與規格修訂期間實際發生 4 次：`PreToolUse` 的 `rtk hook claude`
改寫指令（例如補上 `rtk` 前綴）後，auto mode 拒絕執行並回報：

```text
a hook changed this call's input after auto mode reviewed it
```

必須以改寫後的指令原樣重送，每次增加一個來回。繞法是直接使用 hook 不會再改寫的
RTK 指令，例如 `rtk proxy ...`、`rtk grep ...`、`rtk git ...`。

## 八、`find` 被改寫成 `rtk find` 後不支援複合條件

原生合法指令 `find . -name X -not -path Y` 經 hook 改寫成 `rtk find` 後會失敗，
實際錯誤訊息為：

```text
rtk find does not support compound predicates or actions (e.g. -not, -exec). Use `find` directly.
```

需要複合條件或 actions 時，使用 `rtk proxy find ...` 保留原生行為。

## 九、`diff` 被改寫成 `rtk diff` 後，內容不同仍回報 Files are identical

Claude Code 的 RTK hook 會把 `diff a b` 改寫成 `rtk diff a b`。RTK 0.37.2 實測，同一行內
換一個字時（例如 `# Claude Leader rules` vs `# Codex Leader rules`、`Claude Leader` vs
`Codex Leader`、`本專案 Claude` vs `本專案 Codex`），`rtk diff` 會輸出
`[ok] Files are identical` 且回傳 exit 0；`rtk proxy diff` 對同樣兩檔則正確回傳 exit 1。
部分差異（例如 `bbbb` vs `bbbc`、純中文換一字 `中文甲` vs `中文乙`）能正確偵測，觸發條件
不穩定。

實例：2026-11-29 Herdr 研究專案 T-013，Leader 用 `rtk diff CLAUDE.md AGENTS.md` 判斷兩檔
相同，實際兩檔第 1、3 行有 Claude／Codex 差異，導致子代理依錯誤指示把 `AGENTS.md` 的
`Codex Leader` 字樣改掉，第 2 輪才修正。

**凡要判斷「兩檔是否相同」，一律改用 `rtk proxy diff`、`cmp -s` 或
`git diff --no-index --exit-code`，以 exit code 判定**；不得採信 `rtk diff` 的
「identical」。腳本內部呼叫的 `diff` 不受 hook 改寫（例如 `verify-environment.sh` 的
雙生規則檢查仍可信）。
