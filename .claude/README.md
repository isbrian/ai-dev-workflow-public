# `.claude/` 目錄說明

本目錄是 **Claude Code 專案層級**的 skill 與 command 來源。內容分兩類，來源與處置方式都不同。

## 一、openspec CLI 自動佈署的骨架（8 檔，**不要手改**）

| 路徑 | 內容 |
|------|------|
| `.claude/skills/openspec-{apply,archive,explore,propose}-change/SKILL.md` | opsx 4 階段 skill（探索 → 提案 → 實作 → 歸檔）|
| `.claude/commands/opsx/{apply,archive,explore,propose}.md` | 對應的 `/opsx:*` slash command |

**來源**：OpenSpec CLI 自動佈署的官方骨架。skill 檔的 frontmatter 留有 provenance：

```yaml
metadata:
  author: openspec
  version: "1.0"
  generatedBy: "1.2.0"
```

（`.claude/commands/opsx/` 是同一套 CLI 的 command 形式，不帶 metadata。）

**重生指令**：`openspec init`（依 [docs/migration.md](../docs/migration.md) 記載）。骨架 frontmatter 也自述
`compatibility: Requires openspec CLI.`——**沒有 CLI 就不會有這些檔**。

> ⚠️ 本機目前**未安裝** openspec CLI（`command -v openspec` → not found），本 repo 的骨架是
> 2026-10-25 初始化時產生的快照。`generatedBy: "1.2.0"` 是目前**唯一可考的版本線索**
> （repo 內沒有 pin 檔、也沒有 checksum）。重跑 CLI 前先比對產出內容與此快照是否一致，
> 差異就是 CLI 漂移——它會在 `git status` 直接現形（因為這些檔已被追蹤）。

**為什麼納入版控**（2026-11-26 查證）：這 8 檔是 **fresh clone 後唯一能拿到 opsx 4 階段流程的來源**——
home 層 `~/.claude/skills/` 與 `~/.agents/skills/` 只有 2026-09-01 已棄用的 3 階段版
（`openspec-apply`／`openspec-archive`／`openspec-proposal`），**沒有 `-change` 系列**。
放棄追蹤的代價：新機器 clone 後 opsx skill 與 `/opsx:*` 指令直接消失，而復原手段（裝 CLI）
在本機不可用、repo 也沒 pin 版本 → 工具鏈從「可攜」變成「不可攜」。

**另一個理由**：被追蹤的檔案不受 `git clean -fdx` 影響（沙盒實測：追蹤檔存活、被忽略檔被刪）。
改為忽略後，一次 clean 就會連同 CLI 骨架一起刪掉，且 repo 內無副本可還原。

## 二、審查報告產出位置沿革（已收斂至 `report/`）

早期設計曾將自我審查報告放於 `.claude/reviews/{timestamp}_{sha}.md`；自 T-019、T-032 與 T-066 起，`code-review` 與 `dispatch-task-execution` 自我審查報告已**全面統一輸出至專案根目錄 `report/`**（不再使用 `.claude/reviews/`，因實測並行 Claude Code CLI 行程會清理專案 `.claude/` 導致磁碟檔案消失）。

注意：即便不再寫入 `.claude/reviews/`，仍**不可將整個 `.claude/` 萬用放進 `.gitignore`**，以免影響上方第一節納入版控的 8 個 opsx 骨架檔案。

## 三、與 `.agents/` 的關係

Codex 端的同一套骨架由 CLI 佈署在 repo 的 `.agents/`。2026-11-26 起**兩邊對稱納入版控**：

| 目錄 | 內容 | 處置 |
|------|------|------|
| `.claude/skills/openspec-*-change/` | 4 支 opsx skill | 納入版控 |
| `.claude/commands/opsx/` | 4 個 `/opsx:*` command | 納入版控 |
| `.agents/skills/openspec-*-change/` | 同 4 支 skill（Codex 端入口）| 納入版控 |
| `.agents/skills/source-command-opsx-*` | CLI 為 Codex 產生的 source-command 包裝 | 忽略（`.gitignore`）|

**兩邊是同一套 CLI 產物的兩份副本**（2026-11-26 實測 blob hash 相同）。因此：

- **改了 `.claude/` 就要同步 `.agents/`**（或反之）——CLI 重跑若只重生一側，兩份會分歧。
  `tests/agents-dir-tracking-test.sh` 會用 `cmp` 逐位元組比對兩側，這是唯一的機械防線。
- 改了這些檔＝改了 skill 的行為契約 → **必須打 tag**（版本契約第五項涵蓋
  `skills/**/SKILL.md` 與 `.agents/skills/**/SKILL.md`）。

取捨與限制見 [docs/migration.md](../docs/migration.md) 的
「repo 內 `.agents/` 的處置」小節。
