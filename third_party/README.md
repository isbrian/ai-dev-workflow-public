# third_party/ — 第三方工具的釘版來源

這裡放**不是我們寫、但全機需要、且需要能重建**的第三方工具。它們的實體檔案
**不進版控**（與 `vendor/` 的理由相同：巢狀第三方 repo 難管理），改以「釘版 +
SHA-256 校驗 + 人工還原」的方式處理。

| 目錄 | 工具 | 部署目標 | 釘版方式 |
|---|---|---|---|
| [`usage-statusline/`](usage-statusline/) | Claude Code statusLine（usage）| `~/.claude/usage-statusline.py` | 上游 repo 的 commit + SHA-256 |

## 與 `vendor/` 的差別

| | `vendor/` | `third_party/` |
|---|---|---|
| 對象 | 第三方 **Skill**（Claude Code 可發現的技能）| 第三方 **腳本／工具**（設定檔、statusline 等）|
| 發現方式 | `~/.claude/skills/<name>` symlink | 直接是 `~/.claude/` 下的設定檔 |
| 宣告檔 | `vendor.env`（`VENDOR_SKILL_*` 變數）| `manifest.env`（`NAME`／`REPO`／`FILE_PATH`／`COMMIT`／`SHA256`／`TARGET`／`VERSION`／`LICENSE`）|
| 還原 | `restore.sh`（`install.sh --with-vendors` 會跑）| **人工**（目前不設自動還原腳本，見下）|

> `manifest.env` 由 `scripts/verify-environment.sh` **唯讀解析**（不 `source`），
> 避免 manifest 的內容被當成程式碼執行。

## 為什麼 statusLine 要特別處理

`~/.claude/usage-statusline.py` 是 `~/.claude/settings.json` 的 `statusLine` 指向的
腳本，先前只存在於本機——改壞了沒有 diff、換機器重建不出來。它是 AGPL-3.0 的第三方
程式（上游 [`aqua5230/usage`](https://github.com/aqua5230/usage)，作者 lollapalooza），
因此不複製進本 repo，改記錄釘版資訊。詳見
[`usage-statusline/PINNED_COMMIT.md`](usage-statusline/PINNED_COMMIT.md)。

**維護者 2026-10-25 決定：不建立自動還原腳本**。理由：自動從上游下載並安裝到
Claude Code 的 statusLine 執行路徑，等於讓第三方程式進入每次 session 的執行鏈；
在沒有明確授權前不做。因此：

- `third_party/` 只有**釘版資訊**（manifest）與**漂移偵測**（`verify-environment.sh`
  比對本機檔案的 SHA-256），沒有會連網安裝的腳本。
- 換機器時**人工取得**：依 `PINNED_COMMIT.md` 的上游路徑下載釘版 commit，核對
  SHA-256 後放到 `~/.claude/usage-statusline.py`。
- `tests/statusline-test.sh` 保留為**行為規格**（未實測——執行第三方程式需明文授權）。

## 更新流程（人工）

1. 在上游確認新版本（`usage_statusline.py` 搬家到 `usage_hooks/` 之後路徑要一併更新）
2. 更新 `manifest.env` 的 `COMMIT` 與 `SHA256`
3. 人工下載釘版檔案、核對 SHA-256、備份既有檔案後覆蓋 `~/.claude/usage-statusline.py`
4. `./scripts/verify-environment.sh` 確認顯示 `ok`（不是 `drift`）
