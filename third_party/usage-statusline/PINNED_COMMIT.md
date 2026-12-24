# usage-statusline — 釘版資訊

## 這是什麼

`~/.claude/usage-statusline.py` 是 Claude Code 的 **statusLine** 腳本（`~/.claude/settings.json`
的 `statusLine.command` 指向它）。它把 Claude Code 推來的 session 狀態 JSON 落地成
`~/.claude/usage-status.json`，並渲染多行彩色狀態列；`usage` 主程式再反向讀那份資料。

## 來源

| 項目 | 內容 |
|---|---|
| 上游 repo | [`aqua5230/usage`](https://github.com/aqua5230/usage)（作者 lollapalooza）|
| 上游檔案路徑（釘版當下）| `usage_statusline.py`（repo 根目錄）|
| 釘版 commit | `a0f0b5dd1d0595bc6c9d25cab4d5bbf416fe38b3`（2026-06-13，release 0.20.1）|
| 檔案內版本標記 | `__version__ = "1.0"` |
| SHA-256 | `8784ccc7a86265fd70f955a9efa52ce048a4619fc580e79f9ba3a75e9b437e8c` |
| 授權 | AGPL-3.0-only（上游授權；本目錄只記錄釘版資訊，未複製其原始碼）|
| 部署目標 | `~/.claude/usage-statusline.py` |

**路徑注意**：上游在 2026-10-07（commit `d5401cbe`）把腳本搬到 `usage_hooks/usage_statusline.py`，
本機這份仍是搬移前的舊路徑版本。換版本時 `manifest.env` 的 `FILE_PATH` 要一併更新。

## 為什麼釘在舊版

本機實際安裝的就是 `a0f0b5dd` 這版（以 SHA-256 逐一比對上游 46 個歷史版本確認）。
上游 main 已到 `1.13` 以上，行為差異大（Windows UTF-8、quota aware 等）；**升級與否是
產品決策，不在本次「把未版控腳本收進可重建軌道」的範圍內**。要升級時：

1. 更新 `manifest.env` 的 `COMMIT`／`FILE_PATH`／`SHA256`／`VERSION`
2. 人工下載釘版檔案、核對 SHA-256、備份既有檔案後覆蓋 `~/.claude/usage-statusline.py`
   （步驟見下方「還原方式」——**沒有** `restore.sh` 這種自動安裝腳本，理由見下）
3. `./scripts/verify-environment.sh` 確認顯示 `ok`（不是 `drift`）
4. 觀察 statusline 顯示是否正常（Claude Code 每回合都會呼叫）

## 還原方式（人工）

**沒有自動還原腳本**——維護者 2026-10-25 決定：自動從上游下載並安裝到 Claude Code 的
statusLine 執行路徑，等於讓第三方程式進入每次 session 的執行鏈，沒有明文授權不做。

換機器時人工取得：

```bash
# 1. 下載釘版 commit 的檔案
curl -fsSL -o /tmp/usage_statusline.py \
  "https://raw.githubusercontent.com/aqua5230/usage/a0f0b5dd1d0595bc6c9d25cab4d5bbf416fe38b3/usage_statusline.py"

# 2. 核對 SHA-256（必須是 8784ccc7a86265fd70f955a9efa52ce048a4619fc580e79f9ba3a75e9b437e8c）
shasum -a 256 /tmp/usage_statusline.py

# 3. 備份既有檔案後安裝
cp -p ~/.claude/usage-statusline.py ~/.claude/usage-statusline.py.bak
cp /tmp/usage_statusline.py ~/.claude/usage-statusline.py && chmod +x ~/.claude/usage-statusline.py
```

## 驗證

```bash
./scripts/verify-environment.sh    # 會比對本機檔案的 SHA-256 與 manifest.env（ok / drift / missing）
```

`tests/statusline-test.sh` 是行為規格，**目前未實測**——執行第三方程式需要明文授權。
