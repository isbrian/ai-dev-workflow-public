---
type: spec
name: browser-use 視覺驗收規格
target: docs/browser-use-spec.md
generated_at: 2026-08-24_1330
task_id: T-088
related: todo/todo.md（僅存於私有 repo）, [./verify-spec.md](verify-spec.md), [./report-simplify-spec.md](report-simplify-spec.md)
---

# browser-use 視覺驗收規格

> **本檔任務**：補齊 verify_method 4 種中的 `browser-use`，定義觸發時機、實作選擇、SOP。
> **產出時機**：T-088（2026-08-24，週期 3 入口）

## 一、動機

### 1-1 現況缺口

T-068 訂定的 4 種 verify_method：

| 方法 | 觸發 | 工具 | 狀態 |
|------|------|------|------|
| `none` | 不需驗收 | — | ✅ 已支援 |
| `manual` | 人工檢查 | 人眼 | ✅ 已支援 |
| `automated` | 跑測試 | pytest / jest | ✅ 已支援 |
| `browser-use` | 視覺驗收 | ❌ **未定義** | 🟡 待補 |

### 1-2 為什麼需要 browser-use

部分任務無法用 unit test 驗收：

| 情境 | unit test 不足原因 |
|------|------------------|
| UI 版型檢查 | 視覺結果需截圖比對 |
| 互動流程 | 多步驟操作需瀏覽器實際執行 |
| 跨瀏覽器相容 | 不同瀏覽器引擎行為差異 |
| 視覺回歸 | CSS 改動需截圖比對 |

## 二、術語定義

| 術語 | 定義 | 對應工具 |
|------|------|---------|
| **browser-use** | 用瀏覽器自動化做視覺驗收（泛稱）| Playwright、browser-use 套件 |
| **browser-use 套件** | 用 LLM 控制瀏覽器的 Python 套件 | `pip install browser-use` |
| **Playwright** | 官方瀏覽器自動化框架（已內建） | `playwright` Python/Node 套件 |
| **視覺驗收** | 截圖比對 + DOM 結構驗證 | 兩者皆可 |

### 2-1 為什麼不用 `browser-use` 套件

| 面向 | browser-use 套件 | Playwright |
|------|-----------------|-----------|
| 安裝複雜度 | 高（需 LLM API key、瀏覽器、proxy）| 低（已內建）|
| 執行速度 | 慢（每次操作呼叫 LLM）| 快（直接 API）|
| 穩定性 | 中（LLM 隨機性）| 高（確定性）|
| 視覺驗收 | ✅（自然語言描述）| ⚠️（需寫 selector）|
| 適用情境 | 探索性測試、UI 變化頻繁 | 固定流程、CI 整合 |

**決策**：本派工單預設用 **Playwright**（已內建），`browser-use` 套件留作未來探索。

## 三、與 verify_method 整合

### 3-1 派工單語法

```markdown
| T-XXX | 待執行 | 視覺驗收範例 | 改首頁 hero 區塊 | 文件 | 0 | - | browser-use | pending |
```

### 3-2 verify-check.sh 行為

`verify-check.sh`（T-085 後）已支援 `browser-use` 為合法值。額外行為：

| 場景 | 動作 |
|------|------|
| method=browser-use, status=passed | 通過（需人工確認瀏覽器截圖）|
| method=browser-use, status=pending | 列出待驗收工單 |
| method=browser-use, status=failed | 警告（瀏覽器操作有問題）|

**注意**：`verify-check.sh` 不會自動跑瀏覽器測試；只做欄位驗證與提示。

### 3-3 與 webapp-testing skill 關係

| 工具 | 角色 |
|------|------|
| [webapp-testing skill](../../skills/webapp-testing/SKILL.md) | 提供 Playwright 操作 SOP（已存在）|
| 本規格 | 定義 verify_method=browser-use 的派工單語意 |
| 二者關係 | 派工時標 browser-use → AI 依 webapp-testing 寫腳本執行 |

## 四、SOP（瀏覽器視覺驗收流程）

### 4-1 派工階段

```mermaid
flowchart LR
    A[任務定義] --> B{需要視覺驗收?}
    B -->|是| C[verify_method=browser-use]
    B -->|否| D[其他方法]
    C --> E[說明欄位填驗收場景]
    E --> F[派工執行]
    F --> G[實作完成]
    G --> H[寫 Playwright 腳本]
    H --> I[執行 + 截圖]
    I --> J[截圖比對]
    J --> K{通過?}
    K -->|是| L[status=passed]
    K -->|否| M[status=failed + 截圖]
```

### 4-2 腳本模板

```python
# verify_visual.py
from playwright.sync_api import sync_playwright
import sys

TARGET_URL = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:3000"
SCREENSHOT_PATH = "/tmp/verify-screenshot.png"

def main():
    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        page = browser.new_page()
        page.goto(TARGET_URL)
        page.wait_for_load_state("networkidle")

        # 1. 截圖
        page.screenshot(path=SCREENSHOT_PATH, full_page=True)
        print(f"截圖: {SCREENSHOT_PATH}")

        # 2. DOM 驗證
        # （依任務填寫具體 selector 與 assertion）
        title = page.title()
        print(f"標題: {title}")

        # 3. 互動驗證
        # （依任務填寫具體操作）

        browser.close()

    print("✅ 視覺驗收腳本完成")
    return 0

if __name__ == "__main__":
    sys.exit(main())
```

### 4-3 與 dispatch 整合

派工單標 `browser-use` 後，dispatch-task-execution 應在「驗收」階段：

1. 確認 `webapp-testing` skill 可呼叫
2. 提示 AI 依 SOP 寫 Playwright 腳本
3. 執行腳本 + 收集截圖
4. 把截圖路徑寫入 task-report
5. 標 `verify_status: passed`

## 五、限制與風險

| 限制 | 影響 | 緩解 |
|------|------|------|
| **需本地 server** | 派工前要啟動 dev server | `with_server.py` helper（已內建於 webapp-testing）|
| **截圖比對無標準** | 視覺回歸難自動化 | 人工目視確認為主 |
| **跨瀏覽器成本** | 需多引擎測試 | 預設 chromium，其他瀏覽器加 `channel=` |
| **慢** | 每次啟動瀏覽器 2-5 秒 | 平行執行多個 case |
| **CI 環境** | headless 模式需額外設定 | `headless=True` 為預設 |

## 六、與其他驗收方法的比較

| 方法 | 速度 | 覆蓋率 | 視覺 | 整合度 |
|------|------|--------|------|--------|
| `none` | — | 0% | ❌ | — |
| `manual` | 中 | 100%（人）| ✅ | 🟡 |
| `automated` | 快 | 80%（code path）| ❌ | ✅ |
| `browser-use` | 慢 | 60%（UI path）| ✅ | 🟡 |

**建議組合**：
- 後端邏輯 → `automated`
- 前端視覺 → `browser-use`
- 文件/說明 → `manual`

## 七、實作 SOP

### 7-1 安裝（一次性）

```bash
# Playwright（已內建於 webapp-testing skill）
pip3 install playwright
playwright install chromium

# browser-use 套件（選擇性，未來探索用）
pip3 install browser-use
playwright install  # browser-use 內部用 Playwright
```

### 7-2 派工單範例

```markdown
| T-090 | 待執行 | 改首頁 hero 區塊 | 改為新設計稿 | 文件 | 0 | - | browser-use | pending |
```

### 7-3 task-report 範本

```markdown
## 視覺驗收

- **截圖**：`/tmp/verify-screenshot.png`（暫存檔，未保留在 repo 內）
- **DOM 驗證**：title=正確 / 3 個按鈕可見
- **互動驗證**：點按鈕 A → 跳轉 / 點按鈕 B → 開 modal
- **結果**：passed ✅
```

## 八、YAGNI 守則

- ❌ 不裝 `browser-use` 套件（先觀察 1-2 月 Playwright 是否足夠）
- ❌ 不做視覺回歸（截圖比對）— 成本高、效益低
- ❌ 不寫跨瀏覽器測試（單 chromium 覆蓋 80% 案例）
- ❌ 不在 CI 跑（只在本機派工時用）

## 九、升級路徑

| 階段 | 觸發條件 | 動作 |
|------|---------|------|
| v1（現在）| Playwright 為主 | 寫腳本 → 截圖 → 人工確認 |
| v2 | 出現 ≥ 3 個 browser-use 失敗 | 加 LLM 輔助判斷 |
| v3 | 跨瀏覽器需求 | 引入 `browser-use` 套件 |

---

**最後更新**：2026-08-24（T-088 產出）
**下次審視**：T-088 完成後 1 個月，看實際使用率決定 v2/v3
**相關工單**：T-068（4 種 verify_method 來源）、T-085（verify-check.csv 解析支援）
