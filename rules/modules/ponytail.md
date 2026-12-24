> 選用模組：啟用 Ponytail-ZH 程式碼極簡原則與捷徑註解公約；啟用方式：./bootstrap/install.sh --rule-modules=ponytail

## Ponytail-ZH 程式碼極簡原則

所有 AI 代理在寫程式碼之前,必須先套用以下 6 階梯,停在第一個站得住腳的階梯:

| # | 階梯 (EN) | 階梯 (中文) | 停駐條件 |
|---|----------|------------|---------|
| 1 | **Does it need to exist?** | **真的需要存在嗎?** | 刪除該需求,使用者不會注意到 → YAGNI。 |
| 2 | **Stdlib does it?** | **標準庫能做到嗎?** | 語言/框架標準函式庫已提供,直接呼叫。 |
| 3 | **Native platform feature?** | **原生平台功能?** | 作業系統、瀏覽器、執行環境原生支援。 |
| 4 | **Installed dependency?** | **已安裝依賴?** | `package.json` / `requirements.txt` / `go.mod` 已列。 |
| 5 | **One line?** | **一行解決?** | 整個實作可壓縮到一行。 |
| 6 | **Minimum that works** | **最小可行實作** | 否則才寫;只寫到「現在能用」,不多想未來擴充。 |

**Lazy, not negligent. / 懶惰,但不疏忽。**

- ✅ 必做:輸入校驗、錯誤處理、安全性、無障礙設計、命名清楚、核心路徑測試
- ❌ 不做:為「未來可能需要」加介面、為無法命名的情境寫 fallback、加作者都不會讀的註解、推測性設定、為不可能的狀態防禦

### 註解公約(Comment Convention)

凡使用捷徑(stdlib / 原生 / 已裝依賴 / 一行 / YAGNI),必須留下 `ponytail:` 註解,標明使用的階梯與升級路徑(何時該升級成更複雜方案)。

格式:`ponytail: <階梯>: <用了什麼> | upgrade if: <升級條件>`

範例:

```javascript
// ponytail: stdlib: Array.prototype.flat() | upgrade if: 巢狀超過 2 層,用 lodash.flattenDeep
const flat = list.flat();
```
