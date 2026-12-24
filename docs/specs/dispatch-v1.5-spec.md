---
type: spec
name: dispatch v1.5.0 規格（規則強制化）
target: docs/dispatch-v1.5-spec.md
generated_at: 2026-08-25_1700
task_id: T-107
related: todo/todo.md（僅存於私有 repo）, [./dispatch-v1.4-spec.md](dispatch-v1.4-spec.md), [./verify-spec.md](verify-spec.md), [./report-simplify-spec.md](report-simplify-spec.md)
version:
  from: 1.4.0
  to: 1.5.0
  bump_type: minor
trigger: 觸 D（維護者「如果時常無法遵守規則，要改成必須遵守的條款」）
---

# dispatch-task-execution v1.5.0 規格（規則強制化）

> **本檔任務**：規劃 dispatch v1.4.0 → v1.5.0 升版，把「規則存在但執行者未自覺遵守」轉為「規則必須遵守」。
> **觸發條件**：維護者 2026-08-25 反饋：「如果時常無法遵守規則，要改成必須遵守的條款」
> **升版類型**：minor（新增 5 條規則強化，向下相容）
>
> ⚠️ **2026-08-26 實作狀態更正（T-110，回應 `workflow-audit-2026-08-26.html`（僅存於私有 repo）發現 1）**：本規格下方描述的 `dispatch-tools.py --estimate` 與 `--reflect-over-decline` 子指令**僅為規格設計，尚未實作**。實地查證 `~/.claude/skills/dispatch-task-execution/scripts/dispatch-tools.py` 原始碼，目前僅有 5 個 subcommand（resolve/parse/info/scope/test），不含此二者。規則 2（工時預估）與規則 3（過度不採用反思）目前仍是 **SOP 文字層級**，AI 需人工依 SOP 步驟執行，不是工具強制。已將 `next-cycle-candidates.md` C-021 標記為候選，待需要時再排工單實作。

## 一、動機

### 1-1 v1.4.0 的痛點

v1.4.0 已將 context-monitor 改為 hook 強制（技術強制）。但**規則遵守仍依賴 AI 自覺**：

| 痛點 | 證據 | 嚴重度 |
|------|------|--------|
| **連續 4 工單 YAGNI 通過但無反思** | T-103~T-106 結論全是「不採用 / 不啟用」，無「是否評估過度保守」反思 | 🟡 中 |
| **工時低估 42 倍** | 候選工單基於「從零建立」假設，實際發現既有實作 80% 已覆蓋 | 🟡 中 |
| **AI 自覺違規不可靠** | 本 session 連續執行 5 工單未主動 /context 監控（已被 v1.4.0 hook 強制補）| 🟢 低（已修）|
| **規則一致性未檢查** | commit 前未對照 `~/.claude/CLAUDE.md` 與專案 CLAUDE.md 差異 | 🟡 中 |
| **核心 SOP 仍軟性** | dispatch / 報告 / 派工流程無 hook 強制，僅靠 AI 自覺 | 🟡 中 |

### 1-2 解法：5 大規則強化

| # | 規則強化 | 強制手段 | 取代對象 |
|---|---------|---------|---------|
| 1 | **觸 D 違規強制停止** | SKILL.md 章節 + 流程圖（觸發即凍結）| 軟性「不先給選項」 |
| 2 | **工時預估 SOP** | 派工單 frontmatter `existing_impl_pct` 欄位 | 假設性「從零建立」工時 |
| 3 | **過度不採用反思** | dispatch-tools.py 加 `--reflect-over-decline` flag | 連續 YAGNI 通過但無反思 |
| 4 | **規則一致性檢查** | PreToolUse hook 對 `git commit` 檢查 CLAUDE.md 差異 | 軟性「記得對照」 |
| 5 | **Always-on 規則** | 全區 hook 矩陣（PostToolUse / Stop / SessionStart 全上）| AI 自覺遵守 |

## 二、版本差異

### 2-1 觸 D 違規強制停止（取代軟性「不先給選項」）

**v1.4.0 §觸發 D**（軟性）：

> 觸發 D 觸發時的強制自我糾正：不可先給選項（如「你要 A 還是 B」），必須直接承認違規 → 寫補丁到下個 patch → 同步執行當前應做的動作。

**v1.5.0 取代為硬性 SOP（5 步）**：

```markdown
#### 觸 D 違規強制停止 SOP（v1.5.0 新增）

當觸發 D 成立（使用者訊息含違規指摘關鍵字），AI **必須依序執行**：

| 步驟 | 動作 | 不可繞道 |
|------|------|---------|
| 1 | **立即停止當前動作** — 不可繼續執行、不可 commit | ✅ |
| 2 | **直接承認違規** — 不繞彎、不解釋、不先給選項 | ✅ |
| 3 | **寫補丁到下個 patch** — 在當次對話產出 v1.5.x spec + CHANGELOG 條目 | ✅ |
| 4 | **同步執行當前動作** — Pre-flight → session-handoff → 標記暫停 | ✅ |
| 5 | **停止對話** — 不可「繼續下一個任務」 | ✅ |

**觸發 D 關鍵字 regex**（v1.5.0 擴充）：
- v1.3.3：為什麼沒照規則執行 / 違反自己寫的規則 / 規則是寫好看的嗎 / 這不是重點嗎
- v1.5.0 新增：**規則改為必須遵守** / **規則必須遵守** / **為什麼不遵守規則** / **不要再犯**
```

### 2-2 工時預估 SOP（取代假設性預估）

**v1.4.0 問題**：候選工單直接給「X 小時」，未先驗證既有實作覆蓋率。

**v1.5.0 新增 SOP**：

```markdown
#### 工時預估 SOP（v1.5.0 新增）

啟動工單前 **必須** 執行：

| 步驟 | 動作 | 輸出 |
|------|------|------|
| 1 | `find ~/.claude -type f -name "*.md" \| xargs grep -l "{功能關鍵字}"` | 既有實作清單 |
| 2 | 對每個既有實作評估覆蓋率（0-100%）| 既有覆蓋 % |
| 3 | 若 `existing_impl_pct >= 80%` | 工單降為「評估型」，預估 1h 而非從零預估 |
| 4 | 若 `existing_impl_pct < 80%` | 維持原始預估，但列出 80% 重複的風險 |
| 5 | 寫入派工單 frontmatter `existing_impl_pct: 85` | 機器可讀 |

**dispatch-tools.py 新增 `--estimate` 子指令**（⚠️ 規劃中，尚未實作，見上方 T-110 狀態更正）：

```bash
dispatch-tools.py estimate T-107
# 輸出：T-107 既有覆蓋 ~85%，建議預估 1h（評估型）而非 3h（從零型）
```
```

### 2-3 「過度不採用」反思（取代連續 YAGNI 但無反思）

**v1.4.0 問題**：T-103~T-106 連續 4 工單結論為「不採用 / 不啟用」，無「是否評估過度保守」反思。

**v1.5.0 新增規則**：

```markdown
#### 過度不採用反思 SOP（v1.5.0 新增）

當連續 **≥ 3 工單** 結論為「不採用 / 不啟用 / 不整合 / 不採用」時，AI **必須**：

| 步驟 | 動作 |
|------|------|
| 1 | **主動懷疑** — 「我是否評估過度保守？是否在找理由不做？」|
| 2 | **強制對照** — 列出每個「不採用」的具體理由 + 反向論證 |
| 3 | **產出反思段落** — 在 task-report 內加「§過度不採用反思」章節 |
| 4 | **若確認過度保守** | 標記派工單為「🔄 重評估」並回到步驟 1 |
| 5 | **若確認合理** | 正常結案，但反思段留下供下次審視 |

**範本**（task-report §過度不採用反思）：

```markdown
## 過度不採用反思

### 本工單結論
- T-XXX: 不採用（理由：既有實作已覆蓋 80%）

### 反向論證檢查
- [ ] 既有實作真的覆蓋 80% 嗎？（重看證據）
- [ ] 「既有實作已覆蓋」是否只是「看起來覆蓋」？
- [ ] 若不做，未來 3 個月內會發生什麼？
- [ ] 若評估時程 2 小時、實作 6 小時，是否值得做？

### 結論
✅ 確認合理不採用（既有實作覆蓋 ≥ 90% 且無痛點）
⚠️ 標記為待重新評估（覆蓋率實際僅 60%，需重做）
```
```

### 2-4 規則一致性檢查（取代軟性「記得對照」）

**v1.5.0 新增 hook**：`~/.claude/scripts/claude-md-consistency-check.sh`

**觸發時機**：PreToolUse，matcher = `Bash`，針對 `git commit` 指令

**行為**：

| 檢查項目 | 失敗處置 |
|---------|---------|
| 本次 commit 修改的 `.md` 檔案是否與 `~/.claude/CLAUDE.md` 規則相關 | 列出差異但不擋（info 等級）|
| 修改全區 hook / CLAUDE.md 是否同步更新本專案 CLAUDE.md | 列出未同步項目但不擋 |
| commit message 是否含 T-XXX ID（若修改 todo.md）| 警告但不擋（已存在 weak 規則）|

**輸出範例**：

```text
[claude-md-consistency-check] ⚠️ 本次 commit 修改 ~/.claude/CLAUDE.md
  - 本專案 CLAUDE.md 未對應更新
  - 建議：在 commit 前同步更新 [project]/CLAUDE.md 的「跨專案規則引用」段
  - 不擋 commit，僅提醒
```

### 2-5 Always-on 規則（核心 SOP 改為 hook 強制）

**v1.5.0 設計原則**：

| 規則 | v1.4.0 狀態 | v1.5.0 升級 |
|------|------------|------------|
| context 監控 | hook 強制（v1.4.0）| ✅ 維持 |
| 派工單更新 | AI 自覺 | ⚠️ verify-check.sh 已強制（v1.3.2），無需再加 |
| 報告產出 | AI 自覺 | ⚠️ 規劃中（v1.5.0 不加，YAGNI 守則）|
| CLAUDE.md 對齊 | AI 自覺 | ✅ v1.5.0 加 hook 提醒（§2-4）|
| 工時預估 | AI 自覺 | ✅ v1.5.0 加 SOP（§2-2）|
| 過度不採用反思 | AI 自覺 | ✅ v1.5.0 加 SOP（§2-3）|
| 觸 D 強制停止 | 軟性 | ✅ v1.5.0 加硬性 SOP（§2-1）|

## 三、相關變更

### 3-1 改寫的規則

| 規則 | v1.4.0 | v1.5.0 |
|------|--------|--------|
| 觸發 D 違規處置 | 「不先給選項」軟性提醒 | 5 步硬性 SOP + 關鍵字擴充 |
| 工時預估 | 「依候選工單預估」 | 「先 find 既有實作 → 計算覆蓋率 → 調整預估」 |
| 連續不採用反思 | 無 | 「≥ 3 工單反思」SOP |
| CLAUDE.md 一致性 | AI 自覺 | hook 提醒（不擋 commit）|

### 3-2 不變的部分

| 項目 | 仍維持 |
|------|--------|
| `/session-handoff` skill | ✅ 維持 |
| SessionStart hook 自動偵測 | ✅ 維持 |
| DISPATCH_FILE / DISPATCH_PATHS 環境變數 | ✅ 維持 |
| dispatch-tools.py CLI | ✅ 維持 + 加 `--estimate` 子指令 |
| context-monitor.sh | ✅ 維持（v1.4.0）|
| 19 個 self-test | ✅ 維持 |
| verify-check.sh | ✅ 維持 |

### 3-3 新增 hook / script

| 名稱 | 用途 | 大小估計 |
|------|------|---------|
| `claude-md-consistency-check.sh` | commit 前 CLAUDE.md 差異檢查 | ~2 KB |

### 3-4 新增測試

| 測試 | 對象 | 工時 |
|------|------|------|
| 觸 D 5 步 SOP 流程測試 | dispatch + 關鍵字偵測 | 0.5h |
| 工時預估覆蓋率計算測試 | dispatch-tools.py `--estimate` | 0.5h |
| 過度不採用反思觸發測試 | dispatch-tools.py `--reflect-over-decline` | 0.5h |
| CLAUDE.md 一致性檢查測試 | claude-md-consistency-check.sh | 0.5h |

## 四、升版 SOP

### 4-1 文件更新

| 檔案 | 動作 | 負責人 |
|------|------|--------|
| `dispatch-task-execution/CHANGELOG.md` | 加 [1.5.0] entry | dispatch owner |
| `dispatch-task-execution/SKILL.md` | 觸 D 章節改寫、新增 5 條 SOP | dispatch owner |
| `dispatch-task-execution/scripts/dispatch-tools.py` | 加 `--estimate` + `--reflect-over-decline` | dispatch owner |
| `~/.claude/scripts/claude-md-consistency-check.sh` | 新建 hook script | dispatch owner |
| `~/.claude/CLAUDE.md` | 加「規則強制執行」公約章節 | 全區 owner |
| `docs/dispatch-v1.5-spec.md` | 本檔 | dispatch owner |

### 4-2 觀察期（2026-09-07 ~ 2026-09-14）

| 日期 | 動作 |
|------|------|
| 09-07 | 正式啟用 v1.5.0 |
| 09-08~09-14 | 收集違規事件 + hook 觸發 log |
| 09-14 | 產出 v1.5.0 觀察報告 |
| 09-15 | 視報告決定是否 v1.5.1 patch |

### 4-3 風險與緩解

| 風險 | 等級 | 緩解 |
|------|------|------|
| 觸 D SOP 太硬，影響正常對話 | 🟡 | 關鍵字 regex 需精準；誤判時使用者可「bypass 觸 D」 |
| 工時預估 SOP 增加啟動成本 | 🟢 | SOP 5 步驟 < 5 分鐘；長遠省 > 10 倍 |
| 過度不採用反思變成形式主義 | 🟡 | 反思段必含「反向論證檢查清單」，避免空話 |
| CLAUDE.md 一致性 hook 噪音過多 | 🟢 | 預設僅 info 等級，使用者不喜可關閉 |
| Always-on 規則過度依賴 hook | 🟢 | 保留 AI 自覺為輔助，避免完全交給 hook |

## 五、SKILL.md diff 預覽

### 5-1 §觸發 D 章節（v1.4.0 → v1.5.0）

**Before**（v1.4.0）：

```markdown
> ⚠️ **觸發 D 觸發時的強制自我糾正（v1.3.3）**：不可先給選項（如「你要 A 還是 B」），必須直接承認違規 → 寫補丁到下個 patch → 同步執行當前應做的動作（Pre-flight → 寫 handoff → 標記暫停 → 停止對話）。此規則凌駕「詢問使用者偏好」原則。
```

**After**（v1.5.0）：

```markdown
> ⚠️ **觸發 D 違規強制停止 SOP（v1.5.0 新增）**：當觸發 D 成立，AI 必須依序執行：
> 1. 立即停止當前動作（不可繼續執行、不可 commit）
> 2. 直接承認違規（不繞彎、不解釋、不先給選項）
> 3. 寫補丁到下個 patch（在當次對話產出 v1.5.x spec + CHANGELOG）
> 4. 同步執行當前動作（Pre-flight → session-handoff → 標記暫停）
> 5. 停止對話（不可「繼續下一個任務」）
>
> **關鍵字 regex 擴充**（v1.5.0）：v1.3.3 原有 + 「規則改為必須遵守」/「規則必須遵守」/「不要再犯」
```

### 5-2 新章節：「規則強制執行公約」

在「Context 超限自動交接」後插入新章節，內容見 §2-1 ~ §2-5。

## 六、相關工單

| 工單 | 狀態 | 動作 |
|------|------|------|
| T-107 dispatch v1.5.0 spec | 🟡 進行中 | 本工單 |
| T-081 context-monitor.sh | ✅ 完成 | v1.4.0 基礎 |
| T-084 dispatch v1.4.0 spec | ✅ 完成 | 觸發源 |

## 七、決策樹

```mermaid
flowchart TD
    Start([新對話或任務]) --> D{觸發 D<br/>成立?}
    D -->|是| Stop1[立即停止]
    Stop1 --> Ack[直接承認違規]
    Ack --> Patch[寫補丁 v1.5.x]
    Patch --> PF[Pre-flight]
    PF --> HO[session-handoff]
    HO --> Pause[標記暫停]
    Pause --> End([停止對話])
    D -->|否| Estimate{工單啟動?}
    Estimate -->|是| Find[find 既有實作]
    Find --> Cov{覆蓋率?}
    Cov -->|>= 80%| Eval[降為評估型 1h]
    Cov -->|< 80%| Keep[維持預估]
    Eval --> Run[執行工單]
    Keep --> Run
    Run --> Done{結論?}
    Done -->|不採用| Decline[連續 ≥ 3?]
    Decline -->|是| Reflect[寫過度不採用反思]
    Decline -->|否| Run
    Done -->|採用| Commit[git commit]
    Commit --> Check[CLAUDE.md 一致性 hook]
    Check --> Pass{通過?}
    Pass -->|是| Run
    Pass -->|否| Warn[警告但不擋]
    Warn --> Run
    Reflect --> Run
```

## 八、YAGNI 守則

- ❌ 不在 v1.5.0 加 hook 自動產出報告（先觀察 1 週是否真有需求）
- ❌ 不 fork `verification-before-completion`（已 fork，無需再動）
- ❌ 不改 context-monitor 演算法（先收集 log）
- ❌ 不在主對話加特殊處理（hook 已涵蓋）
- ❌ 不加 `--reflect-over-decline` 自動決策（保留 AI 判斷）
- ❌ 不強制 CLAUDE.md 一致性 hook 擋 commit（先 info 等級觀察）

---

**最後更新**：2026-08-25（T-107 產出 spec）
**下次審視**：2026-09-07（觀察期結束，建議升版）
**相關工單**：T-107、T-081、T-084
**觸發事件**：維護者 2026-08-25「規則改為必須遵守」
