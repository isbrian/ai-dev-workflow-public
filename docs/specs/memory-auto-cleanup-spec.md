---
title: Memory 自動清理與警示規格
type: spec
status: 評估完成（規格已備，hook 未啟用）
related_ticket: T-104
target_sop: ./memory-cleanup-sop.md（T-093 人工版）
generated_at: 2026-08-25_1625
version: 1.0.0
---

# Memory 自動清理與警示規格

> **目標**：建立 Memory 系統的**自動警示層**，在人工 SOP（[T-093](memory-cleanup-sop.md)）之上加 hook 自動偵測異常。
> **本工單結論**：**規格已備，hook 暫不啟用**（YAGNI 守則通過——當前 3 個 memory 遠低於閾值）。

---

## 一、動機

### 1.1 T-093 人工 SOP 已實作

T-093 已產出 [docs/memory-cleanup-sop.md](memory-cleanup-sop.md)，包含：
- 觸發時機：每月 1 號 / > 20 個 / 使用者明確指示
- 歸檔規則：30 天前 + 非 feedback 類型
- 索引更新範本

**限制**：每月人工檢查依賴 `create-report` skill 順手觸發——若當月無 phase-report 則跳過。

### 1.2 C-010 候選的補充價值

| T-093 人工 SOP | T-104 自動警示（規格）|
|---------------|---------------------|
| 每月 1 號 | SessionStart 每次 |
| 觸發依賴 create-report | 獨立 hook |
| 歸檔 > 20 個 | 警示 > 5 個 + > 30 天 |
| 無 context-monitor 整合 | 與 context-monitor 70% 攔截聯動 |

---

## 二、自動警示 Hook 設計

### 2.1 Hook 配置

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "startup|resume|clear",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/scripts/memory-usage-check.sh",
            "timeout": 5
          }
        ]
      }
    ]
  }
}
```

### 2.2 Hook 腳本（規格，未實作）

```bash
#!/bin/bash
# memory-usage-check.sh
#
# SessionStart hook：掃描 memory 數量與建立日期，輸出警示
# 觸發時機：SessionStart（startup|resume|clear）
# 行為：
#   - 掃 ~/.claude/projects/*/memory/*.md（排除 MEMORY.md）
#   - 計算 memory 數量、> 30 天的數量
#   - 數量 > 5 或 > 30 天 > 0 → 警告（exit 0，不擋）
#   - 數量 > 20 → 強烈警告（建議清理）
#
# 版本：1.0.0（2026-08-25，T-104 規格）

set -u

# 找所有 project memory 目錄
MEMORY_DIRS=$(find ~/.claude/projects/ -type d -name "memory" 2>/dev/null)

# 統計
TOTAL=$(echo "$MEMORY_DIRS" | xargs -I {} find {} -maxdepth 1 -name "*.md" ! -name "MEMORY.md" -type f 2>/dev/null | wc -l)
OLD=$(echo "$MEMORY_DIRS" | xargs -I {} find {} -maxdepth 1 -name "*.md" ! -name "MEMORY.md" -mtime +30 -type f 2>/dev/null | wc -l)
FEEDBACK=$(echo "$MEMORY_DIRS" | xargs -I {} grep -l "^type: feedback" {}/*.md 2>/dev/null | wc -l)

# 閾值
WARN_THRESHOLD=5
STRONG_THRESHOLD=20

# 輸出
if [ "$TOTAL" -ge "$STRONG_THRESHOLD" ]; then
  echo "⚠️  Memory cleanup recommended: $TOTAL files (>$STRONG_THRESHOLD threshold). See docs/memory-cleanup-sop.md"
  exit 0
elif [ "$TOTAL" -ge "$WARN_THRESHOLD" ] || [ "$OLD" -gt 0 ]; then
  echo "ℹ️  Memory status: $TOTAL files, $OLD > 30 days old. Feedback type: $FEEDBACK (永不歸檔)."
  exit 0
fi

# 靜默
exit 0
```

### 2.3 與 context-monitor 整合

可選：context-monitor.sh 在 50% 警告時順帶提醒 memory 數。

```bash
# 在 context-monitor.sh 警告段加入
MEMORY_COUNT=$(find ~/.claude/projects/*/memory -maxdepth 1 -name "*.md" ! -name "MEMORY.md" 2>/dev/null | wc -l)
if [ "$MEMORY_COUNT" -gt 5 ]; then
  echo "  (memory: $MEMORY_COUNT files — see docs/memory-cleanup-sop.md)" >&2
fi
```

**整合方式**：
- 最小：獨立 hook（2.1 設計）
- 深度：context-monitor 整合（2.3 設計）—— 需修改現有 hook

---

## 三、為何暫不啟用

### 3.1 YAGNI 守則通過

| 指標 | 當前 | 閾值 | 差距 |
|------|------|------|------|
| Memory 數量 | 3 個 | 5 個（warning）/ 20 個（strong）| 40% / 15% |
| > 30 天的 memory | 0 個 | 0 個 | — |
| 人工每月檢查時間 | < 5 分鐘 | — | — |

**結論**：3 個 memory 遠低於閾值，hook 觸發頻率 = 0 → 投資報酬率為負。

### 3.2 與 T-093 互補而非取代

| 機制 | 角色 | 觸發 |
|------|------|------|
| **T-093 人工 SOP** | 主要清理 | 每月 1 號 / > 20 個 / 使用者指示 |
| **T-104 自動 hook**（未啟用）| 預警 | 每次 SessionStart |

T-104 啟用後會**重複警示**（每月人工已檢查，hook 又提示），造成雜訊。

**觸發時機**：
- 條件觸發：memory > 10 個時再啟用
- 預估時間：2026 年底（依新增速度估計）

### 3.3 風險

| 風險 | 等級 | 緩解 |
|------|------|------|
| Hook 啟用後誤觸導致 false positive | 🟡 中 | 預設靜默（< 5 個不輸出）|
| 與其他 SessionStart hook 衝突 | 🟢 低 | timeout=5s，獨立執行 |
| 維護成本（hook script 隨 SOP 變動）| 🟢 低 | 規格已文件化，變更頻率低 |

---

## 四、衍生工單

| 工單 ID | 內容 | 進入條件 | 預估 |
|--------|------|---------|------|
| **T-104a** | 啟用 memory-usage-check.sh hook | memory > 10 個 | 30m（安裝 + 觀察 1 週）|
| **T-104b** | context-monitor 整合 memory 數提醒 | 進入條件同 T-104a | 1h（修改現有 hook）|
| T-104c | 自動歸檔（30 天 + 非 feedback 類型）| memory > 30 個 + 使用者授權 | 4h（需新 script + 觀察期）|

**目前狀態**：3 個衍生工單皆為條件觸發，**不啟動**。

---

## 五、與其他工單的關係

| 工單 | 關係 |
|------|------|
| [T-093](memory-cleanup-sop.md) | 人工 SOP（已實作）。T-104 是自動警示版（規格已備，hook 未啟用）|
| T-081（`todo/todo.md`，僅存於私有 repo；context-monitor.sh）| T-104b 可整合進 T-081 的 50% 警告段 |
| T-019 候選（記憶膨脹觀察，`todo/next-cycle-candidates.md`，僅存於私有 repo） | T-019 觸發條件是「記憶檔案 > 20 個」——T-104 hook 啟用即達此條件 |

---

## 六、驗收標準

| 項目 | 狀態 |
|------|------|
| 自動警示 hook 設計 | ✅ 規格完整（§二）|
| 整合方案（context-monitor）| ✅ 設計完成（§二 2.3）|
| YAGNI 守則評估 | ✅ 通過（§三 3.1）|
| 衍生工單定義 | ✅ 3 個條件觸發工單（§四）|
| 與 T-093 互補 | ✅ 明確區隔（§五）|

---

**版本**：v1.0.0（2026-08-25）
**對應工單**：T-104
**對應 SOP**：[docs/memory-cleanup-sop.md](memory-cleanup-sop.md)（T-093 人工版）
**下一步**：依使用者指示「依序執行」，T-104 完成 → T-105（subagent 工具化，4h）
