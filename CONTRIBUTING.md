# 貢獻指南（Contributing）

感謝你對 `ai-dev-workflow` 的關注！本文件說明基本的開發流程、測試方式與提交規範。參與本專案即表示同意遵守行為準則，詳見 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。

## 分支策略

- `develop`：日常開發與合併的預設分支。
- `main`：穩定發布分支，僅由維護者手動合併與推送。
- 請從 `develop` 建立 `feature/<簡短描述>` 或 `fix/<簡短描述>` 分支進行修改，並將 Pull Request 的目標分支指向 `develop`。

> **工單編號說明**：文件與註解中的 `T-xxx` 多為原始私有 repo 的工單編號，僅供追溯；公開版工單見 [todo/todo.md](todo/todo.md)。

## 本機開發與測試

建議先閱讀 [README.md](README.md)（前置需求與環境設定）與 [SECURITY.md](SECURITY.md)（本機修改範圍）。

1. 建立本 repo 專屬 Python 3.11 測試環境：
   ```bash
   env -u VIRTUAL_ENV -u UV_PROJECT -u UV_PROJECT_ENVIRONMENT uv sync --locked --python 3.11 --no-python-downloads --no-build
   ```
2. 執行隔離測試套件（只寫入臨時目錄，不更動你的 `~/.claude` 等真實設定）：
   ```bash
   bash tests/run-all.sh --mode repo
   ```
3. 若有修改或新增文件／程式碼，請補跑寫檔安全檢查：
   ```bash
   node hooks/check-unicode-safety.js <檔案路徑>
   bash hooks/ja-vocab-check.sh <文件路徑>
   ```

## 提交規範

- **禁止提交機密與個人資訊**：不得包含 API key、token、密碼、個人 email 或特定機器的硬編碼絕對路徑（如 `/Users/<username>/...`、特定外接磁碟名稱）。
- **第三方來源與授權**：若新增或改寫來自外部專案／文件的內容，必須同步更新 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)，並在對應 `SKILL.md` 本文開頭註明來源與授權狀態。
- **規則檔案同步**：若修改 repo 內部規則，請維持 [CLAUDE.md](CLAUDE.md) 與 [AGENTS.md](AGENTS.md) 一致；全域規則請修改 [rules/CLAUDE.md](rules/CLAUDE.md)。
- **PR 模板**：開啟 Pull Request 時請完整填寫 [.github/pull_request_template.md](.github/pull_request_template.md)。
