---
name: pr-merge
description: Use when merging a feature branch back to the target branch (develop / main) — verify the branch is up-to-date, run final pre-merge checks, perform a git merge (--no-ff by default), and push to remote. Does NOT delete the feature branch automatically. Merging INTO main is never auto-executed — hand off to the human instead.
metadata:
  version: 1.0.0
  last_reviewed: 2026-09-12
---

# PR Merge

> **共用規格引用**
>
> - 共用狀態詞彙表：[REFERENCE §3 共用狀態詞彙表](../REFERENCE.md#3-共用狀態詞彙表status-vocabulary)
> - 目錄與路徑約定：[REFERENCE §7 目錄與路徑約定](../REFERENCE.md#7-目錄與路徑約定)
> - Skill 契約：[REFERENCE §9 Skill 契約](../REFERENCE.md#9-skill-契約)

## Overview

把已審查通過的 feature 分支合併回目標分支（`develop` / `main`），預設使用 `git merge --no-ff` 保留合併記錄。

**安全設計**：

- 合併前先確認本地目標分支**最新**（先 `fetch` + `rebase`）
- 合併後**不自動 push**（由人工觸發）
- 合併後**不自動刪除** feature 分支（保留 7 天後由人工評估）
- 衝突時立即 `abort`，不嘗試自動解決
- **`target_branch: main` 完全不自動執行合併**（見下方「main 的特殊規則」）

### main 的特殊規則

> 觸發源：2026-09-12，使用者在下游專案 E 明確反饋「main 的合併還是以人工為主；開發階段（含 code review）在分支與 develop 層級運作」。

當 `target_branch` 是 `main`（或專案的預設/發佈分支）時：

- **Phase 3（合併）整段跳過，不執行 `git merge` / `gh pr merge` / `git push`**，即使使用者說「PR 都準備好了」「要不要合併」也一樣——除非使用者在當下明確下指令「幫我合併到 main」。
- 只做 Phase 1（前置檢查）與現況回報：PR 是否存在、有沒有衝突、CI/檢查是否通過、目標分支是否受 branch protection。
- 日常的 feature branch → `develop` 合併不受此限，仍照 Phase 1–4 正常執行（`auto_push` 仍預設 `false`）。
- 個別專案若要放寬（例如允許自動合併進 main），需在該專案自己的 `CLAUDE.md` 明確覆寫此規則。

## When to Use

- review verdict 為 `pass` 或 `warn` 後
- 需在 CI 或 workflow 中自動合併

## 觸發方式

### 對話觸發

```
我：merge feature/login 到 develop
Claude：切到 develop → pull → 確認無衝突 → merge --no-ff → 詢問是否 push
```

### 在 workflow 中

```yaml
- id: merge
  skill: pr-merge
  depends_on: [review]
  when: "exposes.review_status == 'pass'"
  inputs:
    target_branch: develop
    source_branch: "${dispatch.branch}"
    auto_push: false
```

## 標準作業流程（SOP）

### Phase 1：前置檢查

```bash
# 確認 source branch 存在
git rev-parse --verify {source_branch}

# 確認 target branch 存在
git rev-parse --verify {target_branch}

# 確認 working tree 乾淨
git status --porcelain  # 應為空
```

### Phase 2：取得最新

```bash
# 切到 target branch
git checkout {target_branch}

# 從 remote 拉最新
git pull origin {target_branch}

# （選擇性）rebase source branch 避免落後
git checkout {source_branch}
git rebase {target_branch}
```

### Phase 3：合併

> **若 `{target_branch}` 是 `main`：跳過本 Phase 與 Phase 4，改為回報 PR/分支現況並停下，等待人工明確指令。** 見上方「main 的特殊規則」。

```bash
# 切回 target
git checkout {target_branch}

# 合併（保留合併記錄）
git merge --no-ff {source_branch} -m "merge: {source_branch} into {target_branch}"
```

**若衝突**：

```bash
git merge --abort
# 拋出 failed、提示「請人工解決衝突後重試」
```

### Phase 4：後置動作

```bash
# 1. 確認合併結果
git log --oneline -5

# 2.（選擇性）自動 push（預設關閉）
# 需 --auto-push 旗標

# 3.（選擇性）刪除遠端 feature branch
# 預設不執行
```

---

## Self Contract

### Input Contract

| 參數 | 型別 | 預設 | 必填 | 說明 |
|------|------|------|------|------|
| `source_branch` | string | — | 是 | 要合併的來源分支 |
| `target_branch` | string | `develop` | 否 | 目標分支。若為 `main`，Phase 3/4 一律跳過，改為回報現況（見「main 的特殊規則」）|
| `auto_push` | bool | `false` | 否 | 合併後是否自動 push |
| `delete_source_after` | bool | `false` | 否 | 合併後是否刪除 source 分支 |
| `merge_style` | enum | `no-ff` | 否 | 合併樣式（`no-ff` / `ff-only` / `squash`）|

### Output Contract

| 產出 | 類型 | 強制性 | 說明 |
|------|------|--------|------|
| `git merge` 結果 | git state | 必要 | 目標分支已包含 source 的 commits |
| 合併 commit | git commit | 條件 | 合併樣式 `no-ff` / `squash` 時產出 |

### State Mutation

| 動作 | 觸發時機 |
|------|---------|
| `git checkout {target_branch}` | 合併前 |
| `git pull origin {target_branch}` | 合併前（取得最新）|
| `git merge --no-ff {source_branch}` | 合併 |
| `git push origin {target_branch}` | 僅在 `auto_push: true` 時 |

### Execution Constraints

| 欄位 | 值 | 理由 |
|------|-----|------|
| `readonly` | `false` | 執行 checkout/merge/push，實質改變 git 狀態 |
| `is_background` | `false` | 設計上明確要求人工觸發 push（見「安全設計」），衝突時直接 abort 交給人工，不是無人值守流程 |
| `model` | `fast` | 流程為固定 SOP（衝突即 abort，不嘗試自動解決），無需複雜判斷，可用較低階模型 |

### Handoff Status

| 值 | 觸發條件 |
|----|---------|
| `ok` | 合併成功（無衝突）|
| `failed` | 衝突、分支不存在、working tree 不乾淨 |
| `held_for_human` | `target_branch` 為 `main`，已跳過合併並回報現況，等待人工明確指令 |

### Failure Modes

| 等級 | 情境 | 處置 |
|------|------|------|
| **F1 致命** | source / target branch 不存在 | `failed` |
| **F1 致命** | working tree 有未提交的變更 | `failed`、提示先 commit / stash |
| **F2 步驟失敗** | 合併衝突 | `merge --abort` + `failed`、提示人工 |
| **F2 步驟失敗** | 網路問題（pull / push 失敗）| `failed`、提示重試 |

### Example Invocation

最小呼叫：

```yaml
請執行 `pr-merge` skill，傳入以下 inputs：
source_branch: feature/login
target_branch: develop
auto_push: false
```

完整 handoff 範例：

```json
{
  "step_id": "merge",
  "skill": "pr-merge",
  "status": "ok",
  "started_at": "2026-06-04_1500",
  "completed_at": "2026-06-04_1510",
  "artifacts": [
    { "path": "git commit abc1234", "type": "merge-commit" }
  ],
  "exposes": {
    "merge_commit": "abc1234",
    "target_branch": "develop",
    "pushed": false
  },
  "errors": [],
  "warnings": ["未自動 push，請人工確認後 push"]
}
```

## 相關文件

| 文件 | 用途 |
|------|------|
| [code-review/SKILL.md](../code-review/SKILL.md) | 通常的上一個 step |
| [REFERENCE §9 Skill 契約](../REFERENCE.md#9-skill-契約) | 契約規範 |
