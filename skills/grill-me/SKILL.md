---
name: grill-me
description: 透過訪談強化計畫或設計的無情訪談，並在訪談結束後自動寫入派工單。
metadata:
  version: 1.1.0
  status: stable
  release_date: 2026-08-22
  last_reviewed: 2026-08-23
---

> 來源與授權：改寫自 [mattpocock/skills](https://github.com/mattpocock/skills)，MIT 授權（Copyright (c) 2026 Matt Pocock），經繁體中文翻譯與修改；詳見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

執行 `/grilling` 訪談環節。訪談完成後，偵測到確認信號時自動執行 `auto-append`，將需求寫入 `todo/todo.md` 並建立規格書。

---

## 觸發關鍵字

| 類型 | 詞 |
|------|-----|
| 直接 | 「grill-me」「無情訪談」「來 grill 一下」 |
| 升級 | 「從 brainstorm 升級」「擴大訪談」「深入 grill」「結論還沒收斂」 |
| 自動 | 「需要更深入」「訪談細節」 |

---

## 與其他 skill 銜接

| Skill | 銜接 |
|-------|------|
| /brainstorm | brainstorm 超過 5 輪未收斂 → 升級到此（brainstorm 為選用的外部輕量 skill，本 repo 未收錄） |
| /grilling | 完整訪談流程（5 階段）的主 skill |
| /dispatch-task-execution | auto-append 後執行 |

---

## 升級判斷（給 brainstorm 使用者）

> 註：brainstorm 為選用的外部輕量 skill，本 repo 未收錄。

如果你發現：

- brainstorm 已問超過 5 輪還沒收斂
- 涉及跨模組或多個交織決策
- 結論模糊需要無情訪談釐清

就明確說「升級到 grill-me」或「擴大訪談」，我會接手進無情訪談模式。
