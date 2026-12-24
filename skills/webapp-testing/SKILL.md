---
name: webapp-testing
description: 用 Playwright 測試本地 Web 應用程式的工具組。支援驗證前端功能、除錯 UI 行為、擷取瀏覽器截圖、查看瀏覽器 log。使用原生 Python Playwright 腳本。基於 anthropics/skills/webapp-testing 1.0.0，本地化版本（不附範例網站）。
metadata:
  version: 1.0.0
---

> 來源與授權：改寫自 [anthropics/skills](https://github.com/anthropics/skills)（`webapp-testing` 1.0.0），Apache-2.0 授權（全文見 [LICENSE.txt](LICENSE.txt)），經繁體中文翻譯與本地化修改；詳見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

# Web 應用程式測試

要測試本地 Web 應用程式，寫原生 Python Playwright 腳本。

**可用輔助腳本**：
* `scripts/with_server.py` - 管理 server 生命週期（支援多個 server）

**務必先用 `--help` 跑腳本** 看用法。在嘗試跑腳本並發現確實需要自訂解法之前，**不要**讀源碼。這些腳本可能很大會污染 context window。它們設計為當黑盒直接呼叫，而非被讀進 context window。

---

## 決策樹：選擇你的方法

```
使用者任務 → 是靜態 HTML 嗎？
    ├─ 是 → 直接讀 HTML 檔案以識別 selectors
    │         ├─ 成功 → 用 selectors 寫 Playwright 腳本
    │         └─ 失敗/不完整 → 當作動態處理（如下）
    │
    └─ 否（動態 webapp）→ Server 已在跑嗎？
        ├─ 否 → 跑：python scripts/with_server.py --help
        │        然後用 helper + 寫簡化 Playwright 腳本
        │
        └─ 是 → 偵察後動作：
            1. 導覽並等待 networkidle
            2. 截圖或檢查 DOM
            3. 從渲染狀態識別 selectors
            4. 用識別出的 selectors 執行動作
```

---

## 範例：使用 with_server.py

要啟動 server，先跑 `--help`，然後用 helper：

**單一 server：**

```bash
python scripts/with_server.py --server "npm run dev" --port 5173 -- python your_automation.py
```

**多個 server（例如：後端 + 前端）：**

```bash
python scripts/with_server.py \
  --server "cd backend && python server.py" --port 3000 \
  --server "cd frontend && npm run dev" --port 5173 \
  -- python your_automation.py
```

要建立自動化腳本，只包含 Playwright 邏輯（server 自動管理）：

```python
from playwright.sync_api import sync_playwright

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)  # 一律在 headless 模式啟動 chromium
    page = browser.new_page()
    page.goto('http://localhost:5173')  # Server 已跑且就緒
    page.wait_for_load_state('networkidle')  # 關鍵：等待 JS 執行
    # ... 你的自動化邏輯
    browser.close()
```

---

## 偵察後動作模式

1. **檢查渲染後的 DOM**：
   ```python
   page.screenshot(path='/tmp/inspect.png', full_page=True)
   content = page.content()
   page.locator('button').all()
   ```
2. **從檢查結果識別 selectors**
3. **用識別出的 selectors 執行動作**

---

## 常見陷阱

❌ **不要** 在動態 app 上等待 `networkidle` 之前檢查 DOM
✅ **要** 在檢查前等待 `page.wait_for_load_state('networkidle')`

---

## 最佳實踐

* **將綁定的腳本當黑盒用** - 要完成任務，考慮 `scripts/` 中的腳本是否幫得上。這些腳本可靠地處理常見複雜工作流而不擾亂 context window。用 `--help` 看用法，然後直接呼叫。
* 用 `sync_playwright()` 寫同步腳本
* 一律在完成時關閉瀏覽器
* 用具描述性的 selectors：`text=`、`role=`、CSS selectors 或 ID
* 加入適當等待：`page.wait_for_selector()` 或 `page.wait_for_timeout()`

---

## 參考檔案

* **examples/** - 常見模式範例：
  * `element_discovery.py` - 探索頁面上的按鈕、連結、輸入框
  * `static_html_automation.py` - 對本地 HTML 用 `file://` URL
  * `console_logging.py` - 自動化期間擷取 console log

---

## ⛔ 絕對不要做

| 禁忌 | 後果 |
|------|------|
| ❌ 不跑 `--help` 就讀 with_server.py 源碼 | 污染 context window |
| ❌ 動態 app 不等 networkidle 就檢查 DOM | 拿到錯誤的渲染狀態 |
| ❌ 沒關瀏覽器就結束腳本 | 資源洩漏 |
| ❌ 用脆弱 selector（如 nth-child） | 後續改版就壞 |

---

## 觸發關鍵字

| 類型 | 詞 |
|------|-----|
| 直接 | 「web app 測試」「Playwright」「瀏覽器測試」「E2E 測試」「前端測試」 |
| 間接 | 「這個頁面能不能用？」「按按看」「跑迴歸測試」「截圖驗證」 |

---

## 與其他 skill 協作

| Skill | 協作時機 |
|-------|---------|
| /deploy | 部署前跑迴歸測試 |
| /dual-review | UI 變更必走 |
| /visual-self-check | 截圖比對 |

> 註：本 skill 不附範例網站，實際測試時再指定目標。

---

## with_server.py 來源

`scripts/with_server.py` 來自 [anthropics/skills/webapp-testing](https://github.com/anthropics/skills/tree/main/skills/webapp-testing/scripts/with_server.py)，可從官方 repo 直接取得：

```bash
# 從官方 repo 下載
curl -O https://raw.githubusercontent.com/anthropics/skills/main/skills/webapp-testing/scripts/with_server.py
```

或 clone 整個 repo 取用 scripts/ 目錄。

---

## 跨平台相容性

| 平台 | server 啟動指令範例 |
|------|-------------------|
| Linux / macOS | `--server "cd backend && python server.py"` |
| Windows (cmd) | `--server "cd /d backend && python server.py"` |
| Windows (PowerShell) | `--server "cd backend; python server.py"` |

> 多 server 範例使用 `&&` 為 Linux/macOS 慣例，Windows 需依 shell 調整。

---

**更新時間**：2026-08-23
**版本**：1.1.0（基於官方 1.0.0，本地化版本 + with_server.py 來源 + 跨平台註）
