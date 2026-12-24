# macOS zsh 語法差異陷阱（Known Issues）

## 背景簡述

在 macOS 環境下，Claude Code 的 Bash 工具底層預設以 `zsh` 執行指令，而非 `bash`。許多在傳統 `bash` 環境中可正常運作的語法，在 `zsh` 下會產生截然不同的參數展開結果，甚至在指令啟動前就直接報錯中止。本文件整理三個最常導致指令失效的語法陷阱、實際驗證結果與強制改寫規範。

## 速查對照表

<!-- zsh-bad-examples-start -->
| 陷阱類型 | 錯誤寫法 | zsh 實際行為 | 正確寫法 |
| :--- | :--- | :--- | :--- |
| **1. 變數緊接冒號（修飾符）** | `"end/$n:end/$n"`<br>`"$r:todo/todo.md"` | 將 `:e`、`:t` 解析為參數展開修飾符，導致字串被截斷或替換 | `"end/${n}:end/${n}"`<br>`"${r}:todo/todo.md"` |
| **2. 未加引號的 glob** | `grep --include=*.md foo .`<br>`git diff :(exclude)*.md` | 預設開啟 `NOMATCH`，無本地檔案匹配時直接報 `zsh: no matches found`（exit 1） | `grep --include='*.md' foo .`<br>`git diff ':(exclude)*.md'` |
| **3. 變數展開空白切詞** | `flags="-l -a"; ls $flags` | 預設不進行空白切詞（無 `SH_WORD_SPLIT`），將 `"-l -a"` 視為單一無效旗標 | `flags=(-l -a); ls "${flags[@]}"` |
<!-- zsh-bad-examples-end -->

---

## 三大陷阱詳解

### 陷阱一：變數後緊接冒號觸發修飾符（Parameter Expansion Modifiers）

在 `zsh` 中，若未加大括號的變數後方緊接冒號與特定字元（`:<修飾符>`），`zsh` 會將冒號與該字元解讀為歷史或參數展開修飾符（Modifiers），而非字面上的冒號字元：

- **小寫修飾符**：`:e`（取副檔名）、`:h`（取目錄路徑 head）、`:t`（取檔名 tail）、`:r`（去除副檔名 root）、`:u`（轉大寫）、`:l`（轉小寫）。
- **大寫修飾符**：`:A`（解析為絕對實體路徑）、`:P`（解析符號連結實體路徑）、`:Q`（去除一層引號）。
- **替換修飾符**：`:s/old/new/`（字串替換）。

#### 錯誤寫法與 zsh 實際結果

<!-- zsh-bad-examples-start -->
1. **Git refspec 推送分支**（`$n:e` 取副檔名變成空字串）：
   - 錯誤寫法：`n="t-033"; echo "end/$n:end/$n"`（或 `git push -u origin "end/$n:end/$n"`）
   - zsh 實際結果：`echo` 展開為 `end/nd/t-033`（`$n:e` 取無副檔名字串的副檔名得空字串，吃掉冒號與 `e`）；`git push` 因此送出錯誤 refspec 而遭 git 拒絕。
2. **Git show 檢視特定版本檔案**（`$r:t` 觸發 tail 修飾符）：
   - 錯誤寫法：`r="HEAD"; echo "$r:todo/todo.md"`（或 `git show "$r:todo/todo.md"`）
   - zsh 實際結果：展開為 `HEADodo/todo.md`（`$r:t` 保留 `HEAD`，吃掉冒號與 `t`）。
3. **環境變數 PATH 與 scp 遠端路徑**：
   - 錯誤寫法：`custom_dir="/opt/app"; echo "$custom_dir:usr/bin"`、`host="web01"; echo "$host:home/app"`（以及未加大括號的 `PATH="$custom_dir:$PATH"`、`scp "$host:$path" ./`）
   - zsh 實際結果：`"$custom_dir:usr/bin"` 觸發 `:u` 展開為 `/OPT/APPsr/bin`；`"$host:home/app"` 觸發 `:h` 展開為 `.ome/app`。即使右側目前是 `$PATH`（非英文字母、暫不觸發），一旦改成路徑字面值便會立即踩雷，因此一律需加 `{}`。
4. **路徑、大寫與替換修飾符示範**：
   - 錯誤寫法與實際輸出：
     - `f="dir/file.txt"; echo "$f:h"` → `dir`；`echo "$f:r"` → `dir/file`
     - `p="/tmp"; echo "$p:A"` → `/private/tmp`；`echo "$p:P"` → `/private/tmp`
     - `q='"hello"'; echo "$q:Q"` → `hello`
     - `s="Hello"; echo "$s:u"` → `HELLO`；`echo "$s:l"` → `hello`
     - `w="foo-bar"; echo "$w:s/foo/baz/"` → `baz-bar`
<!-- zsh-bad-examples-end -->

#### 正確寫法

- `n="t-033"; echo "end/${n}:end/${n}"` → `end/t-033:end/t-033`
- `git push -u origin "end/${n}:end/${n}"`
- `r="HEAD"; echo "${r}:todo/todo.md"` → `HEAD:todo/todo.md`
- `PATH="${custom_dir}:${PATH}"`、`echo "${custom_dir}:usr/bin"` → `/opt/app:usr/bin`
- `scp "${host}:${path}" ./`、`echo "${host}:home/app"` → `web01:home/app`

> **補充說明**：當冒號位於變數左側（例如 `HEAD:$branch`）時，雖然不會觸發 `zsh` 的參數修飾符，但為了保持程式碼一致性與避免視覺誤判，仍建議統一寫成 `HEAD:${branch}`。

#### 強制規範

- 凡是變數後方緊接冒號的場景，**一律使用大括號明確界定變數邊界**，寫成 `${var}:...`。

#### 已有提醒（PreToolUse hook）

- [hooks/destructive-check.js](../hooks/destructive-check.js)（掛載於 `PreToolUse[Bash]`）已內建陷阱一靜態偵測：排除單引號字串與 heredoc 內文後，若比對到未加大括號且未跳脫的 `$var:[ehrualtAPQs]`，會透過 stdout 的 `hookSpecificOutput.additionalContext` 主動提醒模型改寫成 `${var}:...`（不攔截執行，exit 0）。
- 若同一條指令同時命中破壞性指令規則，會維持原本的破壞性告警（stderr + exit 1），不額外輸出 JSON 提醒。
- 陷阱二（NOMATCH）與陷阱三（不切詞）因靜態判定的誤報率過高，未納入 hook，仍須依本文件規範撰寫。

---

### 陷阱二：未加引號的 glob 無匹配時直接失敗（NOMATCH）

`bash` 在萬用字元（glob）找不到匹配檔案時，預設會將原始字串原封不動傳遞給指令；但 `zsh` 預設開啟 `NOMATCH` 選項，只要指令列出現未加引號的萬用字元且當前目錄無匹配檔案，`zsh` 就會在外部指令啟動前直接報錯中止（結束代碼 `exit 1`）。

#### 錯誤寫法與 zsh 實際結果

- `grep --include=*.md foo .` → `zsh: no matches found: --include=*.md`（exit 1）
- `git diff :(exclude)*.md` → `zsh: no matches found: :(exclude)*.md`（exit 1）
- `ls *.nonexistent` → `zsh: no matches found: *.nonexistent`（exit 1）

#### 正確寫法

- `grep --include='*.md' foo .`
- `git diff ':(exclude)*.md'`

#### 強制規範

- 凡是要傳遞給工具自身解析的萬用字元（如 `grep --include`、`find -name`）以及 Git pathspec（如 `:(exclude)...`），**一律使用單引號完整包覆**，防止 `zsh` 提前展開或觸發 `NOMATCH`。

---

### 陷阱三：變數展開預設不依空白切詞（無 SH_WORD_SPLIT）

`bash` 在展開未加引號的純文字變數時，預設會依照 `IFS`（空白、Tab、換行）將字串拆分為多個獨立參數；但 `zsh` 預設關閉 `SH_WORD_SPLIT`，即使未加引號，整個變數內容仍會被當作單一參數傳遞。

#### 錯誤寫法與 zsh 實際結果

- `flags="-l -a"; ls $flags` → `ls` 收到單一參數 `"-l -a"` 並直接報錯：`ls: invalid option --  `（exit 1）。
- `flags="-l -a"; printf '<%s>\n' $flags` → 僅輸出單行 `<-l -a>`，而非預期的兩行 `<-l>` 與 `<-a>`。

#### 正確寫法

- `flags=(-l -a); ls "${flags[@]}"`
- `flags=(-l -a); printf '<%s>\n' "${flags[@]}"` → 依序輸出 `<-l>` 與 `<-a>`（exit 0）。

#### 強制規範

- 需要儲存並展開多個命令列參數或旗標時，**一律使用陣列（Array）搭配 `"${arr[@]}"` 語法**，禁止使用空白分隔的純文字字串。

---

## 歷史實證

為評估上述陷阱在實際工作流中的影響範圍，針對本機 Claude Code 歷史 Bash 指令紀錄進行了靜態掃描統計：

- **掃描範圍與日期**：共掃描 **15,142 條**歷史 Bash 指令（2026-11-29 統計），規則為排除單引號與 heredoc 區塊後的 `$var:[ehrualtAPQs]` 模式。
- **命中結果**：共命中 **5 條**指令，**5 條皆為真實踩雷（0 誤報）**；分布於 **4 個不同專案**，時間跨度為 **2026-10-03 ～ 2026-11-27**。
- **修飾符分布**：`:e` × 2 條、`:r` × 2 條、`:t` × 1 條。
<!-- zsh-bad-examples-start -->
- **觸發情境**：全數 5 條皆為 `git` refspec 或 `git show <rev>:<path>` 語法（例：`"end/$n:end/$n"` 被當成 `$n:e`、`"$r:todo/todo.md"` 被當成 `$r:t`）。
<!-- zsh-bad-examples-end -->
