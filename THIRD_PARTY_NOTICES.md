# 第三方來源與授權聲明（Third-Party Notices）

本 repository 根目錄的 [LICENSE](LICENSE)（MIT License）僅適用於作者原創內容。下表列出本 repository 內改寫、摘錄、引用或以 patch／釘版方式整合之第三方來源與授權狀態；上游授權全文附於文末「授權全文」一節或各自指定的授權檔案。

## 總覽表

| 路徑 | 來源說明 | 授權狀態 | 散布形式 |
|------|----------|----------|----------|
| [`vendor/diagram-design/`](vendor/diagram-design/) | 上游 [cathrynlavery/diagram-design](https://github.com/cathrynlavery/diagram-design) | 上游 MIT | 僅以 `patches/` 形式散布，不含上游本體程式碼 |
| [`vendor/answer-me-with-html/`](vendor/answer-me-with-html/) | 上游 [QingYunA/answer-me-with-html](https://github.com/QingYunA/answer-me-with-html) | 上游 MIT（上游內嵌 Bangers 字型為 OFL 1.1） | 僅以 `patches/` 形式散布，不含上游本體程式碼 |
| [`skills/code-review/`](skills/code-review/SKILL.md) | Phase 3.5 安全檢查清單摘自 [ECC security-review](https://github.com/affaan-m/ECC/blob/main/skills/security-review/SKILL.md) | MIT | 摘錄並改寫為 diff 檢查清單 |
| [`skills/verification-before-completion/`](skills/verification-before-completion/SKILL.md) | fork 自 [obra/superpowers](https://github.com/obra/superpowers)（v5.0.6） | MIT（Copyright (c) 2025 Jesse Vincent） | 改寫並整合本地流程（有修改） |
| [`skills/webapp-testing/`](skills/webapp-testing/SKILL.md) | 改寫自 [anthropics/skills](https://github.com/anthropics/skills)（`webapp-testing` 1.0.0） | Apache-2.0（全文見 [`skills/webapp-testing/LICENSE.txt`](skills/webapp-testing/LICENSE.txt)） | 繁體中文翻譯與本地化改寫（有修改，不含範例網站） |
| [`skills/document-coauthoring/`](skills/document-coauthoring/SKILL.md) | 改寫自 [anthropics/skills](https://github.com/anthropics/skills)（`doc-coauthoring` 1.0.0） | Apache-2.0（上游資料夾與 repo 根目錄無 LICENSE 檔，依上游 README「Many skills in this repo are open source (Apache 2.0)」宣告；全文見 [`skills/webapp-testing/LICENSE.txt`](skills/webapp-testing/LICENSE.txt)） | 繁體中文翻譯與改寫（有修改） |
| [`skills/prompting-best-practices/`](skills/prompting-best-practices/SKILL.md) | 參考自 Anthropic「Prompting 101」課程，內容為作者自行改寫 | 作者原創改寫（MIT，同本 repo） | 依課程概念自行重寫之實務指引 |
| [`skills/prompting-review/`](skills/prompting-review/SKILL.md) | 參考自 Anthropic「Prompting 101」課程，內容為作者自行改寫 | 作者原創改寫（MIT，同本 repo） | 依課程概念自行重寫之審查清單 |
| [`skills/prompting-template/`](skills/prompting-template/SKILL.md) | 參考自 Anthropic「Prompting 101」課程，內容為作者自行改寫 | 作者原創改寫（MIT，同本 repo） | 依課程概念自行重寫之結構範本 |
| [`skills/grill-me/`](skills/grill-me/SKILL.md) | 改寫自 [mattpocock/skills](https://github.com/mattpocock/skills) | MIT（Copyright (c) 2026 Matt Pocock） | 繁體中文翻譯與改寫（有修改，整合派工單流程） |
| [`skills/grilling/`](skills/grilling/SKILL.md) | 改寫自 [mattpocock/skills](https://github.com/mattpocock/skills) | MIT（Copyright (c) 2026 Matt Pocock） | 繁體中文翻譯與擴充改寫（有修改） |
| [`skills/grill-with-docs/`](skills/grill-with-docs/SKILL.md) | 改寫自 [mattpocock/skills](https://github.com/mattpocock/skills) | MIT（Copyright (c) 2026 Matt Pocock） | 繁體中文翻譯與改寫（有修改） |
| [`skills/domain-modeling/`](skills/domain-modeling/SKILL.md) | 改寫自 [mattpocock/skills](https://github.com/mattpocock/skills) | MIT（Copyright (c) 2026 Matt Pocock） | 繁體中文翻譯與改寫（有修改） |
| [`skills/karpathy-guidelines/`](skills/karpathy-guidelines/SKILL.md) | 改寫自 [multica-ai/andrej-karpathy-skills](https://github.com/multica-ai/andrej-karpathy-skills)（源於 [Andrej Karpathy 公開貼文](https://x.com/karpathy/status/2015883857489522876)） | 上游 README 與 SKILL frontmatter 宣告 MIT，無獨立 LICENSE 檔與版權行 | 改寫與本地流程調整（有修改） |
| [`third_party/usage-statusline/`](third_party/usage-statusline/) | 上游 [aqua5230/usage](https://github.com/aqua5230/usage) | AGPL-3.0（`AGPL-3.0-only`） | 本 repo 只記錄釘版資訊與雜湊（`manifest.env`、`PINNED_COMMIT.md`），**不含上游程式碼** |
| [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) | 改編自 [Contributor Covenant 1.4 官方繁中版](https://www.contributor-covenant.org/zh-tw/version/1/4/code-of-conduct/code_of_conduct.md)（2026-12-24 取得） | 官方未另行標示公約文字授權（詳見下方補充說明第 3 項）；公約本身供各專案採用，保留原文「來源」段 | 採用 1.4 繁中原文，僅替換「強制執行」段回報管道 |

## 補充說明

1. **Vendor（patch 形式散布）**：`vendor/diagram-design` 與 `vendor/answer-me-with-html` 的上游 repo 未納入本 repository；執行 `./bootstrap/install.sh --with-vendors` 時由各自的 `restore.sh` 從上游 clone 釘版 commit 並套用 `patches/`。
2. **Third-party 釘版工具**：`third_party/usage-statusline` 屬 AGPL-3.0 授權，本 repository 僅保存版本釘版資訊與漂移檢查規則，不複製或散布任何上游原始碼，亦不提供自動下載安裝腳本。
3. **Contributor Covenant 1.4 繁體中文版（`CODE_OF_CONDUCT.md`）**：來源網址為 `https://www.contributor-covenant.org/zh-tw/version/1/4/code-of-conduct/code_of_conduct.md`（2026-12-24 取得）；修改處僅為將「強制執行」段的 `[在此放入EMAIL]` 改為本專案的違規回報方式，保留其餘原文與「來源」段。授權查證結果：官方網站 FAQ、repo README 與 1.4 原文都未另行標示公約文字的授權；網站 repo 的 LICENSE 為 Hippocratic License 3.0（網站程式碼）；公約本身設計即供各專案採用，本專案保留原文的「來源」段。
4. **權利人通知**：若上述任一第三方來源標示、版權聲明或授權條款有遺漏或疑慮，請透過 GitHub Issue 或 Private Vulnerability Reporting 聯繫維護者協助調整或處理。

## 授權全文

### MIT License — `obra/superpowers`（`skills/verification-before-completion/`）

```text
MIT License

Copyright (c) 2025 Jesse Vincent

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### MIT License — `mattpocock/skills`（`skills/grill-me/`、`skills/grilling/`、`skills/grill-with-docs/`、`skills/domain-modeling/`）

```text
MIT License

Copyright (c) 2026 Matt Pocock

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### Apache License 2.0 — `anthropics/skills`（`skills/webapp-testing/`、`skills/document-coauthoring/`）

Apache License, Version 2.0 全文收錄於 [`skills/webapp-testing/LICENSE.txt`](skills/webapp-testing/LICENSE.txt)。

- [`skills/webapp-testing/`](skills/webapp-testing/SKILL.md)：直接沿用上游資料夾內之 Apache 2.0 `LICENSE.txt`，並於繁體中文翻譯與本地化改寫時有所修改（不含範例網站）。
- [`skills/document-coauthoring/`](skills/document-coauthoring/SKILL.md)：上游資料夾與 repo 根目錄無獨立 LICENSE 檔，依上游 README「Many skills in this repo are open source (Apache 2.0)」宣告，引用同一份 [`skills/webapp-testing/LICENSE.txt`](skills/webapp-testing/LICENSE.txt)，並於繁體中文翻譯與改寫時有所修改。
