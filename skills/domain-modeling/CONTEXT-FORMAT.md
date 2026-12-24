> 來源與授權：翻譯自 [mattpocock/skills](https://github.com/mattpocock/skills)，MIT 授權（Copyright (c) 2026 Matt Pocock）；詳見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

# CONTEXT.md 格式

## 結構

```md
# {Context 名稱}

{用一到兩句話說明這個 context 是什麼，以及它為何存在。}

## Language

**Order**:
{用一到兩句話定義此術語}
_Avoid_: Purchase, transaction

**Invoice**:
交付後寄給客戶的付款請求。
_Avoid_: Bill, payment request

**Customer**:
下達訂單的個人或組織。
_Avoid_: Client, buyer, account
```

## 規則

- **立場明確。**當同一個概念有多個說法時，選定最好的一個，其餘列在 `_Avoid_` 底下。
- **定義精簡。**最多一到兩句話。定義它「是什麼」，而不是它「做什麼」。
- **只收錄屬於此專案 context 的術語。**通用程式設計概念（timeout、error types、utility patterns）不屬於術語表，即使專案中大量使用也一樣。加入術語前先問自己：這是此 context 獨有的概念，還是通用的程式設計概念？只有前者才該收錄。
- **自然成群時以子標題分組。**若所有術語都屬於單一內聚區域，使用扁平清單即可。

## 單一 context 與多 context 專案庫

**單一 context（多數專案庫）：**在專案根目錄放一份 `CONTEXT.md`。

**多個 context：**在專案根目錄放一份 `CONTEXT-MAP.md`，列出各個 context、它們的位置，以及彼此的關係：

```md
# Context Map

## Contexts

- [Ordering](./src/ordering/CONTEXT.md): 接收並追蹤客戶訂單
- [Billing](./src/billing/CONTEXT.md): 產生發票並處理付款
- [Fulfillment](./src/fulfillment/CONTEXT.md): 管理倉儲揀貨與出貨

## Relationships

- **Ordering → Fulfillment**: Ordering 發出 `OrderPlaced` 事件；Fulfillment 消費該事件以開始揀貨
- **Fulfillment → Billing**: Fulfillment 發出 `ShipmentDispatched` 事件；Billing 消費該事件以產生發票
- **Ordering ↔ Billing**: 共用 `CustomerId` 與 `Money` 型別
```

本技能會自動推斷適用的結構：

- 若存在 `CONTEXT-MAP.md`，讀取它以找出所有 context
- 若只存在根目錄的 `CONTEXT.md`，視為單一 context
- 若兩者皆不存在，在第一個術語確定時懶惰建立根目錄的 `CONTEXT.md`

當存在多個 context 時，推斷目前討論主題屬於哪一個；若不明確，直接詢問使用者。
