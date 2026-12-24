# Memory 定期清理 SOP

> **建立時間**：2026-08-24（T-093 / C-019）
> **用途**：防止記憶膨脹、保留長期有用知識
> **規範等級**：強制（每月由 create-report 順手執行）

---

## 一、為什麼需要這份 SOP

| 問題 | 影響 |
|------|------|
| Memory 隨時間累積，越來越多 | ❌ context 載入成本增加 |
| 過時的 memory 會誤導 | ❌ AI 行為偏差 |
| 沒有歸檔規則 | ❌ 大量雜訊累積 |
| 自動清理機制不存在 | ❌ 全靠人工記得 |

---

## 二、Memory 結構

```
~/.claude/projects/{project-slug}/memory/
├── MEMORY.md              # 索引（每次 session 必載）
├── <slug>.md              # 個別事實（含 frontmatter）
├── <slug>.md
└── ...
```

| 檔案 | 角色 | 載入頻率 |
|------|------|---------|
| MEMORY.md | 索引（每行一個 memory 標題 + 連結）| 每次 session 開頭 |
| `<slug>.md` | 內容（含 frontmatter：name / description / metadata）| 觸發 recall 時 |

---

## 三、清理 SOP

### 3-1 觸發時機

| 時機 | 動作 |
|------|------|
| **每月 1 號** | 由 `create-report` 順手彙整 + 標記歸檔候選 |
| **memory 數 > 20** | 立即清理（不論日期）|
| **使用者明確指示** | 「清理 memory」「歸檔舊記憶」|

### 3-2 歸檔規則

| 條件 | 動作 |
|------|------|
| 建立 > 30 天 + 無 `project` 類型 | 候選歸檔 |
| `user` 類型記憶 | **永不歸檔**（永久保留）|
| `feedback` 類型記憶 | **永不歸檔**（永久保留）|
| `project` 類型且專案已結束 | 立即歸檔 |
| `project` 類型且專案進行中 | 30 天後歸檔 |
| `reference` 類型且連結失效 | 立即標記 + 通知 |

### 3-3 歸檔動作

```bash
# 1. 確認歸檔候選（30 天前建立的）
find ~/.claude/projects/-*/memory -name "*.md" ! -name "MEMORY.md" \
     -mtime +30 -type f

# 2. 建立歸檔目錄
mkdir -p ~/.claude/archived-memories/$(date +%Y-%m)

# 3. 移動歸檔
mv ~/.claude/projects/-*/memory/<slug>.md \
   ~/.claude/archived-memories/$(date +%Y-%m)/<slug>.md

# 4. 更新 MEMORY.md 索引（移除該行）
```

### 3-4 索引更新範本

**Before**（以下為 `MEMORY.md` 索引內容示意，實際條目以 Markdown 連結指向同目錄檔案）：

```text
- Skill 與 Script 擴充原則（skill-script-expansion.md） — 優化 skill 時儘可能擴充 script
- Context 監控規則（context-monitoring-rules.md） — 70% 警戒、避免反覆 debug 循環
- 自主接續執行原則（autonomous-continuation.md） — 不要等使用者開新 session
- T-050 評估記憶（t-050-eval.md） — 已歸檔 2026-08-24
```

**After（歸檔 t-050-eval.md 後）**：

```text
- Skill 與 Script 擴充原則（skill-script-expansion.md） — 優化 skill 時儘可能擴充 script
- Context 監控規則（context-monitoring-rules.md） — 70% 警戒、避免反覆 debug 循環
- 自主接續執行原則（autonomous-continuation.md） — 不要等使用者開新 session
```

---

## 四、自動檢查腳本（YAGNI）

> 暫不實作自動腳本（每月人工檢查 < 5 分鐘，YAGNI）。
> 當 memory > 30 個時再考慮自動化。

---

## 五、當前 Memory 狀態（2026-08-24）

| 檔案 | 類型 | 建立日期 | 應歸檔日 |
|------|------|---------|---------|
| MEMORY.md | 索引 | — | 永不 |
| autonomous-continuation.md | feedback | 2026-08-22 | 永不（feedback）|
| context-monitoring-rules.md | feedback | 2026-08-22 | 永不（feedback）|
| skill-script-expansion.md | feedback | 2026-08-22 | 永不（feedback）|

**觀察**：當前 3 個事實 memory 全為 `feedback` 類型，全部永不歸檔。
未來新增 `project` / `reference` 類型時，本 SOP 才會生效。

---

## 六、與其他規則的關係

| 規則 | 關係 |
|------|------|
| `context-monitoring-rules.md`（本機記憶檔，僅存於私有環境） | 70% 警戒與 memory 清理互補 |
| `create-report` skill | 每月順手觸發清理 |
| `dispatch-task-execution` skill | memory 不影響派工，但 audit trail 可從 memory 推導 |

---

## 七、相關文件

| 文件 | 說明 |
|------|------|
| `todo/next-cycle-candidates.md` C-019（僅存於私有 repo） | 候選工單來源 |
| `~/.claude/CLAUDE.md`（本機全域設定檔）Memory 章節 | 全域記憶規則 |

---

**版本**：v1.0.0（2026-08-24）
**下次審視**：2026-09-01（每月例行）
