---
name: verification-before-completion
description: "[overrides superpowers:verification-before-completion] Use when about to claim work is complete, fixed, or passing, before committing or creating PRs - requires running verification commands and confirming output before making any success claims; evidence before assertions always"
metadata:
  version: 1.0.0
  last_reviewed: 2026-10-05
  overrides: superpowers:verification-before-completion
  fork_reason: 整合進 dispatch-task-execution 收尾 SOP，作為本地必執行驗證步驟
  local_fork: true
  source_plugin: claude-plugins-official/superpowers@5.0.6
---

> 來源與授權：fork 自 [obra/superpowers](https://github.com/obra/superpowers)（v5.0.6），MIT 授權（Copyright (c) 2025 Jesse Vincent），經本地改寫與流程整合；詳見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

# Verification Before Completion

## Overview

Claiming work is complete without verification is dishonesty, not efficiency.

**Core principle:** Evidence before claims, always.

**Violating the letter of this rule is violating the spirit of this rule.**

## The Iron Law

```
NO COMPLETION CLAIMS WITHOUT FRESH VERIFICATION EVIDENCE
```

If you haven't run the verification command in this message, you cannot claim it passes.

## The Gate Function

```
BEFORE claiming any status or expressing satisfaction:

1. IDENTIFY: What command proves this claim?
2. RUN: Execute the FULL command (fresh, complete)
3. READ: Full output, check exit code, count failures
4. VERIFY: Does output confirm the claim?
   - If NO: State actual status with evidence
   - If YES: State claim WITH evidence
5. ONLY THEN: Make the claim

Skip any step = lying, not verifying
```

## Completion Means the Whole Task Is Closed

**完成核心動作不等於完成任務。** 只要還有使用者已交辦範圍內的收尾、驗證、同步、分支處理或多 repo 子工作未完成，就不得宣告 `done`。

### 「完成」的操作定義

只有同時滿足以下條件，才能使用「完成」「已處理好」「done」等結案語句：

1. **範圍完成**：使用者交辦的所有項目都已處理，沒有把驗證、同步、清理或回報偷偷排除在外。
2. **結果可證明**：有本輪 fresh evidence；工具呼叫已收到成功結果，而不是只送出呼叫。
3. **狀態閉環**：todo／派工單／Git／PR／branch／多 repo 等與本任務有關的狀態都已到達應有終態。
4. **沒有隱藏缺口**：未完成項、失敗項、未驗證項為 0；若不為 0，就只能回報部分完成，不得整體結案。
5. **最後狀態已重新驗證**：驗證的是收尾後的最終狀態，不是過程中某個曾經成功的中間狀態。

**一句話判準：使用者現在若問「所以我還要不要再叫你做任何收尾？」答案必須是「不用」，才叫完成。**

### Todo / workflow 完成 Gate

在任何多步驟工作中：

1. 所有已建立的 todo 必須逐項經過 `pending → in_progress → completed`。
2. 同一時間只能有一項 `in_progress`。
3. 仍有 `pending` / `in_progress` 項目時，不得呼叫或宣告 `done`。
4. 不得因「主要功能已做完」而忽略同一委託中的驗證、發布、合併、同步或清理步驟。
5. 若某一步確實無法完成，必須明確標示 blocker 與未完成範圍；不得把部分完成描述成全部完成。

### Git / PR 收尾硬性 Gate

當任務包含 commit、push、PR、merge 或 branch 工作時，**merge 成功本身還不是結案**。在宣告完成前，必須依實際任務範圍驗證：

1. **PR / merge 狀態**：確認 PR 已是 `MERGED`（若任務要求遠端 PR/merge），並記錄 merge commit / SHA。
2. **回到目標主分支**：確認目前 checkout 已回到該 repo 的 target branch（例如 `main` / `develop`），不能停在已完成的 feature branch。
3. **同步目標分支**：確認本地 target branch 已包含 merge commit；有 remote 時，確認已與 remote target 同步。
4. **處理 source branch**：依專案規則、merge skill 或使用者明確要求完成 source branch 的處置並驗證結果。若規則要求保留（例如保留 7 天），需確認分支仍存在且目前 checkout 已離開該 feature branch；若規則要求刪除或使用者要求「清理分支」，則實際刪除並確認本地／遠端狀態。**完成 Gate 要求的是「分支處置已依政策閉環」，不是一律刪除。**
5. **驗證工作樹**：執行 `git status`（或等效檢查），把本次工作造成的變更與原本既有的 dirty changes 分開；不得誤刪、誤提交或把無關變更算成本次完成內容。
6. **多 repo 分別閉環**：一個 repo 完成不代表整個任務完成。每個涉及的 repo 都要分別確認 commit / merge / target branch / branch cleanup / status；任何一個尚未閉環，都不得宣告整體完成。
7. **沒有 remote ≠ 已遠端完成**：若 repo 沒有 remote，只能聲明「本地 commit / merge / cleanup 已完成」；不得聲稱已 push、PR 或遠端 merge。

### Git 完成判定範例

```text
❌ PR merged → 立刻 done

✅ PR merged
→ 驗證 MERGED + merge SHA
→ checkout target branch
→ sync target branch
→ 依 repo / merge policy 完成 source branch 保留或刪除處置並驗證
→ git status 區分本次與既有 dirty changes
→ 多 repo 各自做完同樣閉環
→ 所有 todo completed
→ 才能 done
```

## Common Failures

| Claim | Requires | Not Sufficient |
|-------|----------|----------------|
| Tests pass | Test command output: 0 failures | Previous run, "should pass" |
| Linter clean | Linter output: 0 errors | Partial check, extrapolation |
| Build succeeds | Build command: exit 0 | Linter passing, logs look good |
| Bug fixed | Test original symptom: passes | Code changed, assumed fixed |
| Regression test works | Red-green cycle verified | Test passes once |
| Agent completed | VCS diff shows changes | Agent reports "success" |
| Requirements met | Line-by-line checklist | Tests passing |
| PR / merge task complete | MERGED state + target branch sync + source-branch disposition/status verification | PR page says merged |
| Multi-repo task complete | Every involved repo independently closed | One repo finished |

## Red Flags - STOP

- Using "should", "probably", "seems to"
- Expressing satisfaction before verification ("Great!", "Perfect!", "Done!", etc.)
- About to commit/push/PR without verification
- Trusting agent success reports
- Relying on partial verification
- Thinking "just this once"
- Tired and wanting work over
- **ANY wording implying success without having run verification**

## Rationalization Prevention

| Excuse | Reality |
|--------|---------|
| "Should work now" | RUN the verification |
| "I'm confident" | Confidence ≠ evidence |
| "Just this once" | No exceptions |
| "Linter passed" | Linter ≠ compiler |
| "Agent said success" | Verify independently |
| "I'm tired" | Exhaustion ≠ excuse |
| "Partial check is enough" | Partial proves nothing |
| "Different words so rule doesn't apply" | Spirit over letter |

## 驗證檢查清單

### 1. 功能驗證 (Functional Check)
- [ ] 是否準確實現了設計的所有功能？
- [ ] 執行手動或自動的功能測試

### 2. 回歸測試 (Regression Check)
- [ ] 現有功能是否未受到負面影響？
- [ ] 執行全量自動化測試

### 3. 品質與規範 (Quality & Standard)
- [ ] 程式碼是否符合編碼規範？
- [ ] 是否已刪除臨時開發痕跡（`var_dump` 等）？

### 4. 文件與記錄 (Documentation)
- [ ] 是否已更新相關文檔？
- [ ] 如果是功能變更，是否已執行 `/opsx:archive`？

---

## Key Patterns

**Tests:**
```
✅ [Run test command] [See: 34/34 pass] "All tests pass"
❌ "Should pass now" / "Looks correct"
```

**Regression tests (TDD Red-Green):**
```
✅ Write → Run (pass) → Revert fix → Run (MUST FAIL) → Restore → Run (pass)
❌ "I've written a regression test" (without red-green verification)
```

**Build:**
```
✅ [Run build] [See: exit 0] "Build passes"
❌ "Linter passed" (linter doesn't check compilation)
```

**Requirements:**
```
✅ Re-read plan → Create checklist → Verify each → Report gaps or completion
❌ "Tests pass, phase complete"
```

**Agent delegation:**
```
✅ Agent reports success → Check VCS diff → Verify changes → Report actual state
❌ Trust agent report
```

## Why This Matters

From 24 failure memories:
- your human partner said "I don't believe you" - trust broken
- Undefined functions shipped - would crash
- Missing requirements shipped - incomplete features
- Time wasted on false completion → redirect → rework
- Violates: "Honesty is a core value. If you lie, you'll be replaced."

## When To Apply

**ALWAYS before:**
- ANY variation of success/completion claims
- ANY expression of satisfaction
- ANY positive statement about work state
- Committing, PR creation, task completion
- Moving to next task
- Delegating to agents
- Calling `done`
- Claiming a Git/PR workflow is finished before target-branch sync and source-branch disposition verification
- Claiming a multi-repo task is finished when any involved repo is still open

**Rule applies to:**
- Exact phrases
- Paraphrases and synonyms
- Implications of success
- ANY communication suggesting completion/correctness

## The Bottom Line

**No shortcuts for verification.**

Run the command. Read the output. THEN claim the result.

This is non-negotiable.
