# ai-dev-workflow

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)

可複用的 Claude Code 開發流程「作業系統」：全域規則、流程類 Skills、安全 hooks 與安裝／驗證腳本的版控來源。｜[English](README.en.md)

## 這是什麼

本 repo 將原本散落在 `~/.claude/` 底下的可複用規則與流程類 Skill 集中納入版控，透過核心＋專案兩層架構，讓任何 macOS 機器都能以 `git clone` 搭配 `./bootstrap/install.sh` 重建一致的開發流程環境；若本機同時安裝 Codex、Antigravity（`agy`）或 Herdr（`hc`），也會一併同步對應設定。完整架構與分界見 [使用者指南 — 這是什麼](docs/user-guide.md#這是什麼)。

## 適合誰／不適合誰

- **適合**：使用 macOS 與 Claude Code（可選搭配 Codex、Antigravity 或 Herdr），希望以版控管理可複用流程規範、流程類 Skill 與防呆 hooks，並接受全域規則影響所有專案的使用者。
- **不適合**：Windows 使用者（部分腳本與 Workflow 自動鏡像依賴 macOS 原生工具，尚未支援 Windows），或不想在 `~/.claude/` 建立 skill symlink 與全域 `@import` 規則的使用者。

## 安裝後會改變什麼

執行 `./bootstrap/install.sh`（預設離線）會：
- 在 `~/.claude/skills/` 建立指向本 repo `skills/`（與已還原 `vendor/`）的 symlink（不覆蓋既有實體目錄）
- 在 `~/.claude/CLAUDE.md` 維護核心規則 `@import` 行與已啟用的選用模組 `@import` 行（**會影響所有專案**，個別專案可於自己的 `CLAUDE.md` 覆寫）
- 部署 `hooks/` 腳本至 `~/.claude/scripts/`（內容不同先備份），並印出建議的 `~/.claude/settings.json` 片段（**不會**自動改寫 `settings.json`）
- 若本機存在 `~/.codex/`、`~/.gemini/` 或 `~/.local/bin/hc`，同步對應規則區塊、skill symlink 或 Herdr 範本
- 視條件另會：不存在時建立 `~/.claude/workspace.yaml` 範例檔；舊版佈局（`~/.claude/skills/` 本身是 git repo）時部署 `~/.local/bin/git` 防護墊片；在本 repo 的 `.git/hooks/` 建立 post-merge／pre-push symlink

完整受影響路徑清單、安全邊界與手動移除步驟見 [SECURITY.md](SECURITY.md) 與 [使用者指南 — 安裝會修改哪些本機檔案](docs/user-guide.md#安裝會修改哪些本機檔案)。

## 前置需求

- **作業系統**：macOS（尚未支援 Windows）
- **必要**：Claude Code、`git`、`python3`（macOS 可透過 `xcode-select --install` 取得 `git` 與 `python3`）
- **建議**：Node.js（`destructive-check.js`、`check-unicode-safety.js` 兩支安全 hook 需要；未安裝時 `install.sh` 不會建議註冊，`verify-environment.sh` 也不會要求）
- **開發／測試才需要**：Python 3.11 ＋ `uv` 0.9.2 以上（見 [開發者指南 — Python 開發工具環境](docs/developer-guide.md#python-開發工具環境t-022)）

## 快速開始

```bash
git clone <this-repo> ~/dev/ai-dev-workflow
cd ~/dev/ai-dev-workflow
./bootstrap/install.sh --with-vendors   # 新機器：同時還原 vendor 第三方 skill（需網路）；離線請去掉 --with-vendors
```

執行後將 `install.sh` 印出的 hook 設定片段手動合併至 `~/.claude/settings.json`，再執行驗證：

```bash
./scripts/verify-environment.sh
```

日常重跑（離線同步）、選用元件、Codex／Antigravity 同步與更新流程見 [docs/user-guide.md](docs/user-guide.md)。

## 全域規則與選用模組

`install.sh` 會透過 `@import` 將核心規則 [rules/CLAUDE.md](rules/CLAUDE.md) 掛進 `~/.claude/CLAUDE.md`（涵蓋文件輸出標準、合作與溝通底線、Leader 角色定位與跨 Skill 路由）。個人化習慣拆為四個選用模組（`zh-tw`、`dispatch-default`、`rule-enforcement`、`ponytail`），**預設全部不啟用**，需以 `./bootstrap/install.sh --rule-modules=<清單|all|none>` 明確啟用。完整模組說明與管理方式見 [使用者指南 — 全域規則與選用模組](docs/user-guide.md#全域規則與選用模組)。

## 文件導覽與授權

| 路徑 | 說明 |
|------|------|
| [docs/user-guide.md](docs/user-guide.md) | **使用者指南**：最小安裝與選用元件、全域規則模組、本機檔案變更、Workflow 鏡像、Codex／Antigravity 同步、更新流程 |
| [docs/developer-guide.md](docs/developer-guide.md) | **開發者指南**：Python 開發環境、環境與 hook 驗證、git hooks／墊片、third_party 釘版、測試入口與 CI、版本 tag 規則 |
| [docs/整體作業流程圖表報告_2026-12-23.md](docs/整體作業流程圖表報告_2026-12-23.md) | 整體作業流程圖解 |
| [docs/troubleshooting.md](docs/troubleshooting.md) | 常見問題與故障排除 |
| [SECURITY.md](SECURITY.md) | 安全邊界、本機修改範圍、手動移除步驟與漏洞回報方式 |
| [CONTRIBUTING.md](CONTRIBUTING.md)／[CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) | 貢獻指南與行為準則 |
| [docs/migration.md](docs/migration.md)、[docs/specs/](docs/specs/)、[openspec/changes/archive/](openspec/changes/archive/) | 歷史遷移紀錄與各階段設計規格 |
| [docs/rtk-known-issues.md](docs/rtk-known-issues.md)、[docs/zsh-known-issues.md](docs/zsh-known-issues.md) | 選用工具（`rtk`、`zsh`）踩雷筆記 |

> 文件與註解中的 `T-xxx` 多為原始私有 repo 的工單編號，僅供追溯；公開版工單見 [todo/todo.md](todo/todo.md)。

授權：[LICENSE](LICENSE)（MIT）｜第三方來源與授權聲明：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
