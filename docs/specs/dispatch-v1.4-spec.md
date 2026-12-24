---
type: spec
name: dispatch v1.4.0 規格（context-monitor 整合）
target: docs/dispatch-v1.4-spec.md
generated_at: 2026-08-24_1230
task_id: T-084
related: todo/todo.md（僅存於私有 repo）, [./verify-spec.md](verify-spec.md), [./report-simplify-spec.md](report-simplify-spec.md), [./skill-vs-plugin.md](skill-vs-plugin.md)
version:
  from: 1.3.3
  to: 1.4.0
  bump_type: minor
---

# dispatch-task-execution v1.4.0 規格

> **本檔任務**：規劃 dispatch v1.3.3 → v1.4.0 升版，整合 T-081 context-monitor hook。
> **觸發條件**：T-081 完成 ✅ + 觀察 1 週後（建議 2026-08-31 之後生效）
> **升版類型**：minor（新增功能，向下相容）

## 一、動機

### 1-1 v1.3.3 的痛點

v1.3.3 引入「觸發 E：AI 每 10 tool call / 5 分鐘自主跑 `/context` 檢查」。

**實際運作問題**：

| 痛點 | 影響 | 證據 |
|------|------|------|
| **AI 會忘** | 規則存在但 AI 自覺違規，無強制執行 | 2026-08-22 session-handoff-0215 違規事件 |
| **/context 不可靠** | 不是所有模型都實作完整；輸出有時延遲 | 觀察 log |
| **5 分鐘 timer 不可靠** | AI 沒有 timer，靠 LLM 自覺「過了多久」 | 多個任務時間戳實測 |
| **違規無證據** | 沒觸發就是沒記錄，事後無法回溯 | context 監控盲區 |

### 1-2 解法：交給 hook

T-081 `context-monitor.sh` 已在 PostToolUse 三個 matcher（Write|Edit、Bash、Read）累計 tool_response，達閾值時 exit 2 攔截。

**v1.4.0 設計原則**：

| 原則 | v1.3.3 | v1.4.0 |
|------|--------|--------|
| **強制性** | AI 自覺（軟性）| hook 強制（硬性）|
| **可繞過性** | 無（沒攔就是沒攔）| 70% 可 bypass（明確記錄）|
| **可觀察性** | 無 log | state 檔 + log 全記錄 |
| **主對話 vs 派工** | 派工一條龍 | 主對話也吃監控 |

## 二、版本差異

### 2-1 觸發 E 規則移除

**v1.3.3 §觸發 E**（移除）：

```text
觸發 E（v1.3.3 新增）：本對話已完成一個任務 / 跑了 ≥10 個 tool call /
距上次 token 檢查已過 ≥5 分鐘——任一成立則下次 tool call 前必跑 `/context` 檢查
```

**v1.4.0 取代**：

```text
觸發 E（v1.4.0 重構）：由 context-monitor.sh PostToolUse hook 自動累計 tool_response
大小，達閾值時自動攔截（exit 2）。AI 無需自主跑 /context。
```

### 2-2 新增章節：「Hook 強制監控」

在 `dispatch-task-execution/SKILL.md` 加入：

```markdown
## Hook 強制監控（v1.4.0 新增）

由 `~/.claude/scripts/context-monitor.sh` 在每次 PostToolUse 後累計 tool_response：

| 累計使用率 | 動作 | 退出碼 | 可繞過 |
|-----------|------|--------|--------|
| < 50% | 靜默 | 0 | — |
| 50-70% | 警告（stderr 訊息）| 0 | — |
| 70-90% | 攔截 | 2 | ✅ 寫 bypass file |
| ≥ 90% | 強制攔截 | 2 | ❌ |

**AI 行為改變**：
- ❌ 不再需要每 10 tool call 自主跑 `/context`
- ✅ 收到 70% 攔截時，依 Pre-flight → `/session-handoff` → 標記暫停流程
- ❌ 不在主對話中也繞過 hook（除非明確 bypass）
```

### 2-3 Pre-flight 檢查微調

v1.3.3 Pre-flight 表加入「hook 確認」：

| 項目 | v1.3.3 | v1.4.0 |
|------|--------|--------|
| 所有檔案已 commit | AI 跑 `git status` | 同左（AI 仍需跑）|
| 測試通過 | AI 跑測試 | 同左 |
| `git status` 乾淨 | AI 跑 `git status` | 同左 |
| 接手文件可寫入 | AI `ls plans/` | 同左 |
| **hook 已安裝** | — | **✅ 由 settings.json 自動驗證** |

### 2-4 bypass 機制

當 AI 收到 70% 攔截但仍要繼續（使用者明確同意）：

```bash
# 建立 bypass 標記
touch ~/.claude/state/context-monitor-bypass

# 或加註記（使用者偏好）
echo "使用者同意繼續" >> ~/.claude/state/context-monitor-bypass
```

**紀律**：
- 70-90% 攔截：可 bypass（exit 0 放行 + log 警告）
- ≥ 90% 攔截：不可 bypass（exit 2 強制停止）
- 每次 bypass 都要有理由（避免濫用）

## 三、相關變更

### 3-1 改寫的 hook 行為

| 行為 | v1.3.3 之前 | v1.4.0 |
|------|------------|--------|
| context 監控 | AI 自覺（不可靠）| hook 強制（可靠）|
| AI 主對話 | 可能忽略 | hook 一定攔截 |
| 派工迴圈 | 不知道 context | 派工一個 task 就吃一個 hook 攔截 |

### 3-2 不變的部分

| 項目 | 仍維持 |
|------|--------|
| `/session-handoff` skill | ✅ 維持（接手文件規範）|
| SessionStart hook 自動偵測 | ✅ 維持（v1.3.2）|
| DISPATCH_FILE / DISPATCH_PATHS 環境變數 | ✅ 維持（v1.1.0）|
| dispatch-tools.py CLI | ✅ 維持（v1.1.1）|
| 19 個 self-test | ✅ 維持（v1.1.1）|

### 3-3 新增測試

| 測試 | 對象 | 工時 |
|------|------|------|
| context-monitor 8 情境測試 | context-monitor.sh | ✅ 已於 T-081 完成 |
| dispatch 整合測試 | dispatch + context-monitor 互動 | 0.5h |
| 觀察期 log 分析 | 1 週 log 累積 | 0.5h |

## 四、升版 SOP

### 4-1 文件更新

| 檔案 | 動作 | 負責人 |
|------|------|--------|
| [dispatch-task-execution/CHANGELOG.md](../../skills/dispatch-task-execution/CHANGELOG.md) | 加 [1.4.0] entry | dispatch owner |
| [dispatch-task-execution/SKILL.md](../../skills/dispatch-task-execution/SKILL.md) | 觸發 E 章節改寫、新增 Hook 強制監控章節 | dispatch owner |
| [dispatch-task-execution/scripts/dispatch-tools.py](../../skills/dispatch-task-execution/scripts/dispatch-tools.py) | 版本號 1.1.1 → 1.2.0（dispatch_tools 內部 bump）| 自動 |

### 4-2 觀察期（2026-08-31 ~ 2026-09-07）

| 日期 | 動作 |
|------|------|
| 08-31 | 正式啟用 v1.4.0 |
| 09-01~09-07 | 收集 context-monitor 攔截 log（每日 review）|
| 09-07 | 產出 v1.4.0 觀察報告，回填 `reports/phases/`（僅存於私有 repo） |
| 09-08 | 視報告決定是否 v1.4.1 patch |

### 4-3 風險與緩解

| 風險 | 等級 | 緩解 |
|------|------|------|
| hook 誤判導致工作流卡死 | 🟡 | 70-90% 可 bypass，90% 強制（合理）|
| context 估算不準（bytes ≠ tokens）| 🟢 | log 累積越多越準；可調整 budget |
| 觀察期未達 1 週就升版 | 🟢 | CHANGELOG 標 `[unstable until 2026-09-07]` |
| 派工迴圈過短繞過 hook | 🟢 | 每次 PostToolUse 都觸發，繞不過 |

## 五、SKILL.md diff 預覽

### 5-1 §Context 超限自動交接 章節（v1.3.3 → v1.4.0）

**Before**（v1.3.3）：

```markdown
#### 觸發條件（任一成立即觸發）
- 主對話 token 使用率 > **70%**
- 主對話已接近 `compact` 閾值
- Ralph Loop 累計迭代已吃滿預留 buffer
- **觸發 D**：使用者明確指出違規
- **觸發 E**：本對話已完成一個任務 / 跑了 ≥10 個 tool call / 距上次 token 檢查已過 ≥5 分鐘
```

**After**（v1.4.0）：

```markdown
#### 觸發條件（任一成立即觸發）
- **Hook 自動攔截**：context-monitor.sh 在 PostToolUse 累計 ≥ 70% → exit 2
- 主對話 token 使用率 > **70%**（hook 攔截的副作用）
- **觸發 D**：使用者明確指出違規
- ~~觸發 E~~：**v1.4.0 移除**，由 hook 強制執行
```

### 5-2 新章節：「Hook 強制監控」

在「Context 超限自動交接」後插入新章節，內容見 §2-2。

## 六、相關工單

| 工單 | 狀態 | 動作 |
|------|------|------|
| T-081 context-monitor.sh | ✅ 完成 | 觸發源 |
| T-084 dispatch v1.4.0 spec | 🟡 進行中 | 本工單 |
| T-082 skill-vs-plugin 對照 | ✅ 完成 | 建議整合 `verification-before-completion` 進 dispatch 收尾（v1.4.1 候選）|
| T-087 superpowers 套件盤點 | ⏸ 待執行 | 評估 fork `verification-before-completion` 進 dispatch |

## 七、決策樹

```mermaid
flowchart TD
    Start([PostToolUse 觸發]) --> Hook[context-monitor.sh 累計]
    Hook --> Check{累計使用率?}
    Check -->|< 50%| Pass[靜默放行 exit 0]
    Check -->|50-70%| Warn[警告 exit 0 + stderr]
    Check -->|70-90%| Block[攔截 exit 2 + bypass 提示]
    Check -->|≥ 90%| Force[強制攔截 exit 2]
    Warn --> AI[AI 收到警告]
    Block --> AI
    Force --> AI
    AI --> AI2{AI 行為}
    AI2 -->|遵守規則| PreFlight[執行 Pre-flight]
    AI2 -->|繼續執行| Bypass[建立 bypass 標記]
    AI2 -->|無視| 95%[主對話 95% 觸發 /compact]
    PreFlight --> Handoff[呼叫 session-handoff]
    Handoff --> Pause[標記任務為 ⏸️ 暫停]
    Bypass --> Log[記錄 bypass 理由到 log]
    95% --> SessionEnd[對話結束]
```

## 八、YAGNI 守則

- ❌ 不在 v1.4.0 加 hook 配額控制（先觀察 1 週）
- ❌ 不 fork `verification-before-completion`（v1.4.1 候選）
- ❌ 不改 context-monitor 演算法（先收集 log）
- ❌ 不在主對話加特殊處理（hook 已涵蓋）

---

**最後更新**：2026-08-24（T-084 產出 spec）
**下次審視**：2026-08-31（觀察期結束，建議升版）
**相關工單**：T-081、T-084、T-087
