# herdr/ — Herdr 多代理執行環境的版控來源

> **選用元件說明**：Herdr 整組為**選用元件**（未安裝 `herdr-core` 時 `bootstrap/install.sh` 會自動略過，不影響其餘流程）。

全區 skill [herdr-hc-dispatch](../skills/herdr-hc-dispatch/SKILL.md) 規定「怎麼派工」；這個目錄提供「派得出去」所需的執行環境。兩者都要在，三角色（Leader × `rd-gemini` × `rd-codex`；兩個 RD 同時只啟用其一）才跑得起來。

> **2026-12-24 變更**：公開版調整為三角色（`rd-gemini` → `rd-codex` → Leader 自行接手）。`rd-gemini` 需要本機安裝 `agy`，部署時若偵測不到 `agy` 會自動略過 `rd-gemini.md`（若目標已存在則備份後移除），安裝 `agy` 後重跑 `install.sh` 即可啟用；舊機殘留的退役範本亦會自動備份並移除。
>
> **2026-11-29 變更**：納入 Antigravity CLI（`agy`）重新啟用 `rd-gemini` 角色（Tier 1 優先）。`hc-gemini` 包裝腳本維持退役，由 `herdr/deploy.sh` 自動備份並移除。
>
> **2026-11-27 變更**：原 Gemini CLI 經人工確認無法登入使用，退役 `hc-gemini` 包裝腳本。

## 收錄範圍

| 正本 | 部署到 | 用途 |
|---|---|---|
| `templates/rd-gemini.md` | `~/.config/herdr-core/templates/rd-gemini.md` | 資深 RD／Technical PM（Antigravity CLI `agy`，Tier 1 優先；本機未安裝 `agy` 時部署會自動略過） |
| `templates/rd-codex.md` | `~/.config/herdr-core/templates/rd-codex.md` | 資深 RD／Technical PM（Codex，Tier 2，與 `rd-gemini` 同時只啟用其一） |
| `bin/agy-helper` | `~/.local/bin/agy-helper` | `rd-gemini`（`agy`）啟動、角色規則抽取與事後稽核工具（Python 3 標準函式庫、零外部依賴，具 `+x` 權限） |

## 部署

`bootstrap/install.sh` 會呼叫 `herdr/deploy.sh`：

- 沒有 `~/.local/bin/hc`（herdr-core）→ 整段略過並說明，不算錯誤。
- 偵測不到可執行的 `agy`（支援 `AGY_BIN` 環境變數或 `PATH`）→ 自動略過 `rd-gemini.md` 並印出說明；若目標目錄已殘留 `rd-gemini.md`，先備份到 `~/.claude/backups/herdr/<日期>/` 再移除。安裝 `agy` 後重跑 `install.sh` 即可啟用。
- 目標不存在 → 寫入；內容（與執行檔 `+x` 權限）相同 → 不動；內容不同或執行檔缺少 `+x` 權限 → 先備份到 `~/.claude/backups/herdr/<日期>/` 再覆蓋並補上 `+x`。`herdr/bin/*` 直接複製不經佔位符代換。
- 舊機若仍留有已退役檔案（`~/.local/bin/hc-gemini` 與舊版退役範本）→ 先備份到 `~/.claude/backups/herdr/<日期>/` 再自動移除。
- 用副本不用 symlink：本 repo 在外接碟，未掛載時 symlink 會讓所有角色一起失效（同 [hooks/README.md](../hooks/README.md) 的理由）。

`scripts/verify-environment.sh` 會呼叫 `herdr/deploy.sh --check` 比對，有落差（含執行檔缺 `+x` 權限）、無 `agy` 卻殘留 `rd-gemini.md` 或殘留退役檔皆列為失敗（exit 1）。

## 機器相關路徑

正本以佔位符表示，部署時代換：

| 佔位符 | 代換為 |
|---|---|
| `__HOME__` | `$HOME` |

## 不在這裡、需另外安裝

| 項目 | 取得方式 |
|---|---|
| herdr-core（`hc`） | [herdrdev/herdr-core](https://github.com/herdrdev/herdr-core)（安裝到 `~/.local/bin/hc`） |
| Antigravity CLI（`agy`） | 官方安裝方式（Tier 1 優先；未安裝時部署會自動略過 `rd-gemini`，改由 `rd-codex` 接手） |
| Codex CLI | 官方安裝方式（Tier 2；若兩位 RD 皆不可用，由 Leader 自行接手） |

## 修改流程

改這裡的正本，不要直接改 `~/.config/herdr-core/templates/` 或 `~/.local/bin/agy-helper`——直接改的內容會被 `verify-environment.sh` 標成落差，下次 `install.sh` 會備份後覆蓋。改完跑 `bash tests/herdr-deploy-test.sh` 與 `python3 -B -m unittest -v tests/agy-helper-test.py`。
