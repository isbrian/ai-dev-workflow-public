---
name: integrating-grill-workflow
description: Use when setting up a new project with grill-me workflow system or integrating grill-me skills into an existing project
metadata:
  version: 1.0.0
---

# Integrating Grill-Me Workflow

## Overview

將 grill-me 系列技能（需求訪談、工作流程）整合到任意專案。整合後專案可使用 `/grill-me`、`/grilling`、`/grill-with-docs`、`/domain-modeling` 指令，並遵循 6-stage 生產線。

## When to Use

- 新專案需要建立需求訪談流程
- 現有專案需要整合 grill-me 工作流程
- 想要統一團隊的需求訪談與實作標準

## Prerequisites

確認全區技能已就緒（扁平目錄）：

```bash
ls ~/.claude/skills/grill-me/SKILL.md
ls ~/.claude/skills/grilling/SKILL.md
ls ~/.claude/skills/grill-with-docs/SKILL.md
ls ~/.claude/skills/domain-modeling/SKILL.md
```

如技能不存在，需先複製：

```bash
# 從 zh-TW 複製到扁平目錄
cp -r ~/.claude/skills/zh-TW/skills/productivity/grill-me/SKILL.md ~/.claude/skills/grill-me/
cp -r ~/.claude/skills/zh-TW/skills/productivity/grilling/SKILL.md ~/.claude/skills/grilling/
cp -r ~/.claude/skills/zh-TW/skills/engineering/grill-with-docs/SKILL.md ~/.claude/skills/grill-with-docs/
cp -r ~/.claude/skills/zh-TW/skills/engineering/domain-modeling/SKILL.md ~/.claude/skills/domain-modeling/
```

## Integration Steps

### Step 1: 一鍵整合（推薦）

```bash
cd <project-dir>

# 1. 建立必要目錄
mkdir -p .claude todo/spec

# 2. 複製 CLAUDE.md 模板
cp ~/.claude/skills/integrating-grill-workflow/CLAUDE.md.template .claude/CLAUDE.md

# 3. 初始化 todo.md（如不存在）
touch todo/todo.md

# 4. 加入 .git/info/exclude
grep -q "grill-me workflow" .git/info/exclude 2>/dev/null || cat >> .git/info/exclude << 'EOF'

# grill-me workflow
.claude/
todo/
report/
EOF
```

### Step 2: 自訂化 CLAUDE.md

編輯 `<project>/.claude/CLAUDE.md`：

| 替換項目 | 內容 |
|---------|------|
| `{project-name}` | 專案名稱 |
| `{date}` | 整合日期（YYYY-MM-DD） |

### Step 3: 驗證整合

```bash
# 檢查目錄結構
ls -la <project>/.claude/
ls -la <project>/todo/

# 檢查 exclude
cat <project>/.git/info/exclude | grep grill-me
```

| 檢查項目 | 預期結果 |
|---------|---------|
| `.claude/CLAUDE.md` | 存在 |
| `todo/todo.md` | 存在 |
| `todo/spec/` | 目錄存在 |
| `.git/info/exclude` | 包含 `.claude/`、`todo/`、`report/` |

## 整合後可用指令

| 指令 | 觸發技能 | 用途 |
|------|---------|------|
| `/grill-me` | grill-me | 需求訪談（無狀態） |
| `/grilling` | grilling | 徹底訪談（追問細節） |
| `/grill-with-docs` | grill-with-docs | 訪談 + ADR 產出 |
| `/domain-modeling` | domain-modeling | 領域模型建立 |
| `/integrating-grill-workflow` | integrating-grill-workflow | 本技能 |

## 6-Stage 生產線

```mermaid
flowchart TD
    subgraph Stage1["Stage 1: grill-me"]
        A1[啟動 /grill-me] --> A2[需求訪談]
        A2 --> A3{共同理解？}
        A3 -->|否| A2
        A3 -->|是| A4[產出需求摘要]
    end

    subgraph Stage2["Stage 2: Specification"]
        A4 --> B1[撰寫規格書]
        B1 --> B2[todo/spec/{需求名稱}.md]
    end

    subgraph Stage3["Stage 3: Task Planning"]
        B2 --> C1[建立 T-XXX 任務]
        C1 --> C2[todo/todo.md]
    end

    subgraph Stage4["Stage 4: dispatch-task-execution"]
        C2 --> D1[執行實作]
        D1 --> D2{通過？}
        D2 -->|否| D3[分析修正]
        D3 --> D1
        D2 -->|是| D4[產出 task-report]
    end

    subgraph Stage5["Stage 5: Testing"]
        D4 --> E1[執行測試]
        E1 --> E2{通過？}
        E2 -->|否| E3[修正]
        E3 --> E1
    end

    subgraph Stage6["Stage 6: Review"]
        E2 -->|是| F1[Code Review]
        F1 --> F2{通過？}
        F2 -->|否| F3[修改]
        F3 --> F1
        F2 -->|是| F4[完成]
    end
```

| Stage | 負責 | 產出 |
|-------|------|------|
| 1-3 | 人（grill-me 技能） | 需求摘要、規格書、派工單 |
| 4-6 | AI（dispatch-task-execution） | task-report、測試報告、Code Review |

## 與全區規則關係

| 全區規則 | 整合後行為 |
|---------|-----------|
| `ponytail-ZH` | ✅ 程式碼 6 階梯審查 |
| `RTK` | ✅ CLI 命令優化 |
| `dispatch-task-execution` | ✅ Stage 4-6 執行 |
| `document-output-standards` | ✅ 文件標準 |

## 版控排除

整合產生的檔案**僅影響本地**，已加入 `.git/info/exclude`（不會進版控）：

```
.claude/      # 專案覆寫設定
todo/         # 派工單、規格書
report/       # task-report 產出
```

## 解除整合

```bash
# 刪除 CLAUDE.md
rm <project>/.claude/CLAUDE.md

# （可選）刪除 todo 目錄
rm -rf <project>/todo/

# （可選）從 exclude 移除（手動編輯 .git/info/exclude）
```

## 常見問題

| 問題 | 解答 |
|------|------|
| 技能找不到？ | 確認 `~/.claude/skills/` 下有扁平目錄 |
| CLAUDE.md 不生效？ | 確認在專案根目錄，且 Claude Code 正在該目錄運行 |
| 需要重複整合？ | 每個需要 grill-me 工作流程的專案都需獨立整合 |
