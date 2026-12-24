---
name: domain-modeling
description: 建立並強化專案的領域模型。當使用者想要確定領域術語或通用語言、記錄架構決策，或當另一個技能需要維護領域模型時使用。
metadata:
  version: 1.0.0
---

> 來源與授權：改寫自 [mattpocock/skills](https://github.com/mattpocock/skills)，MIT 授權（Copyright (c) 2026 Matt Pocock），經繁體中文翻譯與修改；詳見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

# 領域模型建立

在設計時主動建立並強化專案的領域模型。這是一門**主動紀律**——挑戰術語、發想邊界案例，並在概念明確的那一刻立即寫下術語表和決策。（僅僅*閱讀* `CONTEXT.md` 獲取詞彙不是這個技能——那只是任何技能都可以做的單行習慣。這個技能是用於**改變**模型，而非僅僅消費它。）

## 檔案結構

大多數專案庫只有單一 context：

```
/
├── CONTEXT.md
├── docs/
│   └── adr/
│       ├── 0001-event-sourced-orders.md
│       └── 0002-postgres-for-write-model.md
└── src/
```

如果根目錄存在 `CONTEXT-MAP.md`，則專案有多個 context。該 map 指向每個 context 的位置：

```
/
├── CONTEXT-MAP.md
├── docs/
│   └── adr/                          ← 系統範圍的決策
├── src/
│   ├── ordering/
│   │   ├── CONTEXT.md
│   │   └── docs/adr/                 ← 特定 context 的決策
│   └── billing/
│       ├── CONTEXT.md
│       └── docs/adr/
```

懶惰建立檔案——只有在有東西要寫的時候才建立。如果 `CONTEXT.md` 不存在，在第一個術語確定時建立一個。如果 `docs/adr/` 不存在，在需要第一個 ADR 時建立。

## 訪談期間

### 挑戰術語表

當使用者使用與 `CONTEXT.md` 中現有語言衝突的術語時，立即提出。"你的術語表將 'cancellation' 定義為 X，但你似乎指的是 Y——哪個才是對的？"

### 釐清模糊語言

當使用者使用模糊或超載的術語時，提出精確的標準術語。"你說的是 'account'——你是指 Customer 還是 User？這些是不同的東西。"

### 討論具體場景

當領域關係正在討論時，用具體場景進行壓力測試。發想探查邊界案例的場景，迫使使用者對概念之間的邊界保持精確。

### 與程式碼交叉驗證

當使用者說明某事如何運作時，檢查程式碼是否同意。如果發現矛盾，立即提出："你的程式碼取消整個 Orders，但你剛說可以部分取消——哪個才是對的？"

### 即時更新 CONTEXT.md

當術語確定時，立即更新 `CONTEXT.md`。不要批量處理——在發生的當下就捕獲它們。使用 [CONTEXT-FORMAT.md](./CONTEXT-FORMAT.md) 中的格式。

`CONTEXT.md` 應該完全不含實作細節。不要將 `CONTEXT.md` 視為規格、塗鴉本或實作決策的存放處。它是術語表，僅此而已。

### 節制地提供 ADR

只有在三個條件都滿足時才提供建立 ADR：

1. **難以逆轉**——日後改變決定的成本是可觀的
2. **沒有上下文會令人驚訝**——未來的讀者會想知道"他們為什麼這樣做？"
3. **真正的取捨結果**——有真正的替代方案，而你基於特定原因選擇了其中之一

如果三個條件中有任何一個不滿足，就跳過 ADR。使用 [ADR-FORMAT.md](./ADR-FORMAT.md) 中的格式。
