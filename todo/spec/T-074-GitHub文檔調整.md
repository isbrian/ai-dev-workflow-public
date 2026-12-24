# T-074 GitHub 文檔調整

更新時間：2026-12-24

## 基本資訊

| 項目 | 內容 |
|------|------|
| 分支 | `feature/T-074-GitHub文檔調整`（完成後改名 `end/...`，`--no-ff` 併入 `develop`） |
| 影響範圍 | `README.md`；新增 `README.en.md`、`docs/user-guide.md`、`docs/developer-guide.md`、`CODE_OF_CONDUCT.md`、`.github/ISSUE_TEMPLATE/`；`CONTRIBUTING.md`、`THIRD_PARTY_NOTICES.md`；提到 `skill-orchestration` 的 5 個 skill 文件；以連結引用 README 段落的其他文件；GitHub About 描述 |
| 版本契約 | 命中必打 tag（修改 `skills/**/SKILL.md`）；依 D5 併入重做後的 `v1.0` |
| 來源 | 維護者 2026-12-24 臨時安排；[T-069 執行報告](../../report/T-069_公開版轉公開前收尾_2026-12-23_2228_執行報告.md) 複查時列出的待改進項目 |

## 背景與目的

轉 PUBLIC 前，README 資訊量過大（295 行，使用者與開發者內容混在一起）；GitHub 社群檔案缺行為準則與 issue 範本；About 描述只有英文；`v1.0` 沒有 Release 說明；部分 skill 文件提到公開版未收錄的 `skill-orchestration` 編排層，讀者無從查找。

## 維護者已確認的決策（2026-12-24）

| # | 決策 | 內容 |
|---|------|------|
| D1 | README 兩層 | 第一層 `README.md`（約 100 行內）：一句話介紹＋English 連結、這是什麼、適合誰／不適合誰、安裝後會改變什麼（精簡，連到 SECURITY）、前置需求、快速開始、全域規則與選用模組（一段＋連結）、文件導覽／授權。第二層依讀者拆成 `docs/user-guide.md`（使用者）與 `docs/developer-guide.md`（開發者）。另寫第一層的英文版 `README.en.md`。 |
| D2 | About 描述 | 繁中為主、英文為輔：「Claude Code 的版控工作流程套件：全域規則、流程類 Skills、安全 hooks 與安裝／驗證腳本。A version-controlled workflow kit for Claude Code: global rules, process skills, safety hooks and bootstrap/verify scripts.」topics 不變。 |
| D3 | 行為準則版本 | 採用 Contributor Covenant 1.4 官方繁中翻譯。 |
| D4 | 違規回報管道 | 不放 email：一般情況開 issue；不宜公開時使用 GitHub 私密回報頁面（Private Vulnerability Reporting；原本為安全漏洞設計，屬變通用法）。 |
| D5 | 與 v1.0 | 本單改動併入 `v1.0`：重做新 repo 的單一初始 commit 並 force push，`v1.0` 移到新 commit（T-069 D9）。 |
| D6 | v1.0 Release | 在 GitHub 為 `v1.0` 建立 Release，繁中為主、附英文摘要；tag 移動後由 Leader 建立。 |

## 規格撰寫前盤點

| 檢核項目 | 結果 | 處理 |
|---------|------|------|
| 同概念盤點（`grep`） | 測試與腳本不依賴 README 內容（`tests/agy-helper-test.py`、`scripts/workflow-mirror.py` 裡的 README 是自建 fixture）；`scripts/verify-environment.sh` 有兩則提示寫「依 README」建立 Python 環境。`skill-orchestration` 在產品檔出現於 `skills/REFERENCE.md` §9、`skills/code-review/SKILL.md`、`skills/create-report/SKILL.md`、`skills/dispatch-task-execution/SKILL.md`、`skills/dispatch-task-execution/REFERENCE.md` 與 README 的 Codex 段；其餘在 `docs/migration.md`、`docs/specs/`、報告與規格書（歷史紀錄） | README 第一層保留指向開發者指南 Python 環境段的連結，腳本提示文字不改；歷史文件不改 |
| 既有假設盤點 | README 段落搬到 `docs/` 後相對連結的層級改變（根目錄 → `docs/`）；其他文件可能以 `README.md#錨點` 引用被搬走的段落 | 搬移時逐一改寫相對連結；全 repo 搜尋 `README.md#` 與指向 `README.md` 的連結，改指新位置 |
| 安全邊界列舉 | 新檔與搬移內容不得含維護者名字、本機路徑、私人專案名、帳號名、個人 email（T-069 D7）；徽章與 issue 範本若寫絕對網址會帶出帳號名 | 不寫含帳號名的絕對網址：CI 徽章改用相對網址並在推送後實測，無法顯示就移除；issue 範本不放 `contact_links` |
| 環境差異 | rd-gemini 在 worktree 內工作，沒有 `.venv`，讀不到主 repo `.git` | 子代理只改檔；測試、git 寫入與驗收由 Leader 在主工作目錄執行 |

## 實作內容

### 1. README 兩層（D1）

- `README.md` 改寫為第一層。內容只能來自現有文件已寫明的事實，不新增功能宣稱；「適合誰／不適合誰」依現有內容歸納（例如：macOS、Claude Code 使用者、接受全域規則影響所有專案者）。
- 原 README 的段落搬到第二層，**內容保留**，只調整標題層級與相對連結：
  - `docs/user-guide.md`：最小安裝與選用元件、全域規則與選用模組（完整模組表與管理方式）、安裝會修改哪些本機檔案、這是什麼（核心＋專案兩層架構、skills／vendor／rules 分界、研究審查路由）、日常重跑與冪等說明、vendor upstream 說明、Workflow 自動鏡像、Codex 端、Antigravity 端、更新流程。
  - `docs/developer-guide.md`：Python 開發工具環境、verify-environment 與 hook 驗證、post-merge／pre-push hook、git 安全墊片、third_party 釘版、測試入口（含套件表與 GitHub Actions CI）、Dispatch 自我測試、版本與 tag 規則。
- `README.en.md`：第一層的英文版，段落與 `README.md` 一一對應，取代原本的 `## Summary (English)`；兩份 README 開頭互相連結。
- CI 徽章：以相對網址加在兩份 README 標題下；推送後由 Leader 實測能否顯示，不能顯示就移除。

### 2. 社群檔案（D3、D4）

- `CODE_OF_CONDUCT.md`：逐字採用官方 1.4 繁中版（`https://www.contributor-covenant.org/zh-tw/version/1/4/code-of-conduct/code_of_conduct.md`，2026-12-24 取得，sha256 `aa21b2d3a2eb066ca47d80fa696d596031d8988355ec67cb6a9047a68233ef67`）。只把「強制執行」段的 `[在此放入EMAIL]` 改為 D4 的回報方式，保留「來源」段。
- `.github/ISSUE_TEMPLATE/bug_report.md`、`.github/ISSUE_TEMPLATE/feature_request.md`：繁中為主、欄位附英文；錯誤回報範本註明安全性問題請依 `SECURITY.md` 第 4 節私密回報，不要開公開 issue。不新增 `config.yml`。
- `CONTRIBUTING.md`：加一句「參與本專案即表示同意遵守行為準則」，連到 `CODE_OF_CONDUCT.md`。
- `THIRD_PARTY_NOTICES.md`：新增 Contributor Covenant 1.4 繁中版一項，寫明來源網址、取得時間、修改處，以及授權查證結果：官方網站 FAQ、repo README 與 1.4 原文都未另行標示公約文字的授權；網站 repo 的 LICENSE 為 Hippocratic License 3.0（網站程式碼）；公約本身設計即供各專案採用，保留原文的來源段。

### 3. skill-orchestration 說明

- `skills/REFERENCE.md` §9 開頭加一段：公開版未收錄 `skill-orchestration` 編排層本體；本節契約格式保留，供自行實作編排層時對照；各 skill 不依賴編排層即可運作。
- `skills/code-review/SKILL.md`、`skills/create-report/SKILL.md`、`skills/dispatch-task-execution/SKILL.md`、`skills/dispatch-task-execution/REFERENCE.md`：在各檔第一次提到處加註「公開版未收錄，見 skills/REFERENCE.md §9」，以相對連結指向 §9。
- 原 README Codex 段的提及搬到 `docs/user-guide.md` 時，改寫為「`skill-orchestration` 編排層未收錄於公開版」。

### 4. GitHub 設定（Leader）

- About 描述改為 D2 文字（`gh repo edit --description`），回讀確認。
- `v1.0` Release（D6）：tag 移動後建立。大綱：標題、一句話介紹、主要內容（依 README 第一層）、前置需求、安裝與安全提醒（連到 README 與 SECURITY）、英文摘要。內容只寫 repo 內已寫明的事實。

## 驗收標準

- [ ] `README.md` 不超過 120 行，章節符合 D1；`README.en.md` 段落一一對應、內容一致
- [ ] 原 README 每一段都能在 `README.md`、`docs/user-guide.md`、`docs/developer-guide.md` 找到（Leader 以段落對照表核對）
- [ ] 全 repo 真實斷鏈 0；引用被搬移段落的連結已改指新位置
- [ ] `CODE_OF_CONDUCT.md` 與官方原文的差異只有回報管道一處（Leader 以 diff 核對）
- [ ] 推送後 GitHub 社群檔案檢查表為 100%
- [ ] 5 個 skill 文件的 `skill-orchestration` 說明已加
- [ ] 全 repo 維護者名字、本機路徑、私人專案名、帳號名、個人 email 皆 0
- [ ] 變更檔寫檔檢查（`check-unicode-safety.js`、`ja-vocab-check.sh`）失敗 0
- [ ] `bash tests/run-all.sh --mode repo` 失敗 0
- [ ] About 描述回讀與 D2 一致
