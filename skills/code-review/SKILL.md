---
name: code-review
description: Use when reviewing code changes in a git diff against project conventions — read git diff, run static checks (lint/test/format), produce a review verdict (pass | warn | fail) with file-by-file comments, and persist the review as a report under the project's report/ directory (not .claude/).
metadata:
  version: 1.0.0
  last_reviewed: 2026-09-12
---

> 來源與授權：Phase 3.5 安全檢查清單摘自 ECC security-review（MIT），其餘為本 repo 內容；詳見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

# Code Review

> **共用規格引用**
>
> - 共用狀態詞彙表：[REFERENCE §3 共用狀態詞彙表](../REFERENCE.md#3-共用狀態詞彙表status-vocabulary)
> - 報告檔名命名規範：[REFERENCE §5 報告檔名命名規範](../REFERENCE.md#5-報告檔名命名規範naming-conventions)
> - frontmatter 規範：[REFERENCE §6 frontmatter 規範](../REFERENCE.md#6-frontmatter-規範)
> - 目錄與路徑約定：[REFERENCE §7 目錄與路徑約定](../REFERENCE.md#7-目錄與路徑約定)
> - Skill 契約：[REFERENCE §9 Skill 契約](../REFERENCE.md#9-skill-契約)

## Overview

自動化程式碼審查：讀取 git diff、跑靜態檢查（lint / test / format）、產出檔案級評語與**總體 verdict**（`pass` / `warn` / `fail`），並將審查結果保存為 markdown 報告。

**在 skill-orchestration 中的角色**（公開版未收錄，見 [skills/REFERENCE.md §9](../REFERENCE.md#9-skill-契約)）：通常是 `dispatch` 之後的下一個 step，把審查通過的 commit 傳給 `pr-merge`。

## When to Use

- 收到「跑 code review」指令
- 在 workflow 中希望自動化品質把關
- CI 流程需要先審查再合併

## 觸發方式

### 對話觸發

```
我：跑 code review
Claude：讀取 git diff → 跑 linter / test → 產出審查報告
```

### 在 workflow 中

```yaml
- id: review
  skill: code-review
  depends_on: [dispatch]
  when: "exposes.commit_sha is not null"
  inputs:
    target_sha: "${dispatch.commit_sha}"
```

## 標準作業流程（SOP）

### Phase 1：取得 diff

```bash
# 比對最新 commit 與上一個
git diff HEAD~1..HEAD

# 或指定 base 與 target
git diff {base_sha}..{target_sha}

# 變更檔案清單
git diff --name-only {base_sha}..{target_sha}
```

### Phase 2：靜態檢查

依專案類型自動偵測：

| 專案類型 | 偵測依據 | 跑的指令 |
|---------|---------|---------|
| Node.js | `package.json` | `npm run lint` + `npm test` |
| Python | `pyproject.toml` / `requirements.txt` | `ruff check` + `pytest` |
| Go | `go.mod` | `go vet` + `go test ./...` |
| PHP | `composer.json` | `php-cs-fixer` + `phpunit` |
| Docker | `Dockerfile` | `hadolint` |

**未偵測到** → 跳過靜態檢查，僅做 diff review。

### Phase 3：Diff review

逐檔案檢查：

| 檢查項 | 嚴重度 |
|-------|--------|
| 有 `console.log` / `print` 殘留 | `warn` |
| 有 TODO / FIXME 未處理 | `info` |
| SQL 變更無對應 Migration | `fail` |
| 變更超過 500 行（單檔）| `warn`（建議拆分）|
| 刪除測試檔案 | `fail` |
| 變更 `.env` / secrets | `fail` |
| 新增依賴未更新 lockfile | `warn` |

### Phase 3.5：Security 檢查

沿用 Phase 3 的逐檔案 diff 檢查，補上安全面向。**只列 diff 看得出來的項目** —— 需要跑起整個系統才能驗的（滲透測試、執行期權限）不屬於 code review 範圍。

> 來源：檢查清單抽取自 [ECC security-review skill](https://github.com/affaan-m/ECC/blob/main/skills/security-review/SKILL.md)（MIT），已過濾不適用項並改寫為 diff 可見形式。

#### 注入與輸入處理

| 檢查項 | 嚴重度 |
|-------|--------|
| 新增／變更的 SQL 以字串拼接組成（非參數化查詢） | `fail` |
| 使用者輸入未經驗證即進入 SQL、shell 指令或檔案路徑 | `fail` |
| 使用者內容未跳脫即寫入 HTML（`innerHTML`、`dangerouslySetInnerHTML`、樣板未跳脫） | `fail` |
| 以字串拼接組成 shell 指令 | `fail` |
| 檔案上傳無大小或類型驗證 | `warn` |

#### 憑證與敏感資料

| 檢查項 | 嚴重度 |
|-------|--------|
| 硬編碼的 API key、token、密碼、連線字串 | `fail` |
| 新增的 secret 未進 `.gitignore`（`.env`、憑證檔） | `fail` |
| log 或錯誤訊息輸出敏感資料（密碼、token、完整個資） | `warn` |
| 錯誤回應把內部堆疊或 SQL 原文回傳給客戶端 | `warn` |

> Phase 3 已有「變更 `.env` / secrets → `fail`」，本節為其補充：重點在**新增的硬編碼值**，而非 `.env` 檔本身的變更。

#### 存取控制

| 檢查項 | 嚴重度 |
|-------|--------|
| 新增的 endpoint／route 無身分驗證 | `fail` |
| 新增的 endpoint 無權限檢查（僅驗證登入、未驗證角色或資源歸屬） | `fail` |
| 既有的權限檢查被移除或放寬 | `fail` |
| 變更狀態的 endpoint 無 CSRF 防護 | `warn` |
| 新增的 endpoint 無 rate limiting | `warn` |
| CORS 設定改為萬用字元 `*`，或放行任意來源 | `warn` |

#### 依賴與供應鏈

| 檢查項 | 嚴重度 |
|-------|--------|
| 新增依賴有已知漏洞 | `fail` |
| 依賴版本從鎖定改為浮動範圍（`^`／`~`／`*`） | `warn` |
| 新增的 `postinstall`／`preinstall` script | `warn`（供應鏈 RCE 的常見載體） |

#### 搭配工具

| 情境 | 指令 |
|------|------|
| 檢查不可見字元注入（ASCII smuggling、bidi override） | `node ~/.claude/scripts/check-unicode-safety.js <檔案>` |
| 比對已知惡意套件與持久化 IOC | `node ~/.claude/scripts/scan-supply-chain-iocs.js --root .` |

前者已掛在 `PostToolUse[Write|Edit]`，寫檔時自動執行，review 階段通常不必手動跑。後者為獨立 CLI，建議在**新增或變更依賴的 PR** 以及部署前執行。

#### 不在本 skill 範圍

以下需要執行期環境或專門工具，不在 diff review 能判定的範圍：滲透測試、動態掃描、HTTPS／安全標頭（CSP、X-Frame-Options）的**實際生效狀況**（設定檔變更仍可 review）、執行期的權限實際行為。

### Phase 4：總體 verdict

| verdict | 觸發條件 | 後續處置 |
|---------|---------|---------|
| `pass` | 無 `fail` 級問題 | 進入下個 step |
| `warn` | 有 warn 級、無 fail 級 | 進入下個 step（記 warning）|
| `fail` | 有 fail 級問題 | 依 `on_failure` 處置（預設 `pause`）|

### Phase 5：產出審查報告

路徑：專案根目錄的 `report/{YYYY-MM-DD_HHmm}_{target_sha_short}_審查報告.md`（若這次審查對應一張 `dispatch-task-execution` 派工單的 `T-XXX`，檔名改用 `T-XXX_{需求名稱}_{YYYY-MM-DD_HHmm}_審查報告.md`，跟同一任務的執行報告放在一起，方便對照）。

> **不要**寫進 `.claude/reviews/`。
> 觸發源：2026-09-12，使用者在下游專案 E 反饋「審查報告不要存在 .claude/reviews/，直接在專案中增加 report 資料夾處理」。實測也發現 `.claude/` 在專案根目錄下不是穩定的寫入位置——檔案 `git commit` 成功、內容留在 git 歷史裡，但本機另一個在跑的 Claude Code CLI 行程會把專案根目錄的 `.claude/` 當成自己的狀態目錄清理，導致寫進去的檔案從磁碟上消失（git 歷史不受影響，用 `git show HEAD:path` 還能救回來，但這是意外，不該依賴）。因此本 skill 的預設輸出位置固定為專案自己的 `report/`，不使用 `.claude/` 底下任何路徑。個別專案若已有不同的報告慣例，優先沿用專案既有慣例，但一律避開 `.claude/`。

frontmatter：

```yaml
---
type: review
target_sha: abc1234
base_sha: def5678
verdict: pass | warn | fail
reviewed_at: 2026-06-04_1430
files_changed: 5
---
```

---

## Self Contract

> 規範來源：[REFERENCE §9 Skill 契約](../REFERENCE.md#9-skill-契約)。

### Input Contract

| 參數 | 型別 | 預設 | 必填 | 說明 |
|------|------|------|------|------|
| `target_sha` | string | `HEAD` | 否 | 要審查的 commit SHA |
| `base_sha` | string | `HEAD~1` | 否 | 比較基準 |
| `output_dir` | path | `report/` | 否 | 報告輸出目錄（專案根目錄下，不用 `.claude/`）|
| `skip_static_checks` | bool | `false` | 否 | 跳過 lint / test |
| `fail_on` | enum | `fail` | 否 | 升級為 `failed` 的最低嚴度（`warn` / `fail`）|

### Output Contract

| 產出 | 類型 | 強制性 | 說明 |
|------|------|--------|------|
| `report/{timestamp}_{target_sha_short}_審查報告.md` | `review-report` | 必要 | 審查報告 |

### State Mutation

| 動作 | 觸發時機 | 說明 |
|------|---------|------|
| 寫入 `report/` | verdict 產出後 | 寫入 `{timestamp}_{target_sha_short}_審查報告.md` 審查報告 |
| 不修改 git tree | — | 不做 `git revert`、`git reset` 等操作 |
| 不修改派工單 | — | 不動 `todo/todo.md` |

### Execution Constraints

| 欄位 | 值 | 理由 |
|------|-----|------|
| `readonly` | `true` | 只讀 git diff 與程式碼，不修改被審查的程式碼本身，唯一寫入動作是新增獨立審查報告 |
| `is_background` | `true` | 全流程無需人工中途決策，verdict 產出即結束，可放入 Ralph Loop 或排程 |
| `model` | `inherit` | 審查品質判斷（pass/warn/fail）需要與主對話相同的推理能力，不宜降級 |

### Handoff Status

| 值 | 觸發條件 |
|----|---------|
| `ok` | verdict 為 `pass` |
| `partial` | verdict 為 `warn` |
| `failed` | verdict 為 `fail` |

### Failure Modes

| 等級 | 情境 | 處置 |
|------|------|------|
| **F1 致命** | `target_sha` 不存在 | `failed` |
| **F2 步驟失敗** | 靜態檢查 command 不存在 | 跳過該檢查、記 warning |
| **F5 契約不符** | diff 為空 | verdict 設為 `warn`、warning 標「無變更」 |

### Example Invocation

最小呼叫：

```yaml
請執行 `code-review` skill，傳入以下 inputs：
target_sha: HEAD
base_sha: HEAD~1
output_dir: report/
```

完整 handoff 範例：

```json
{
  "step_id": "review",
  "skill": "code-review",
  "status": "ok",
  "started_at": "2026-06-04_1430",
  "completed_at": "2026-06-04_1500",
  "artifacts": [
    { "path": "report/2026-06-04_1500_abc1234_審查報告.md", "type": "review-report" }
  ],
  "exposes": {
    "verdict": "pass",
    "review_path": "report/2026-06-04_1500_abc1234_審查報告.md",
    "files_changed": 5
  },
  "errors": [],
  "warnings": []
}
```
