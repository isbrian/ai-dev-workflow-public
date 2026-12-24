## 變更摘要

<!-- 簡要說明這次 PR 做了什麼、解決什麼問題 -->

## 影響範圍

<!-- 勾選有變動的區域 -->
- [ ] `skills/`（流程類 Skill）
- [ ] `hooks/` 或 `scripts/`（護欄／驗證／git hook）
- [ ] `rules/`（全域規則）
- [ ] `bootstrap/` 或 `herdr/`（部署腳本／多代理範本）
- [ ] `vendor/` 或 `third_party/`（第三方釘版）
- [ ] `docs/`、`README.md` 或其他文件
- [ ] `tests/`（測試）

## 測試與驗證

<!-- 貼上實際執行過的驗證指令與結果摘要 -->
- `bash tests/run-all.sh --mode repo`：

## 檢核清單

- [ ] 目標分支為 `develop`（非 `main`）
- [ ] 已執行 `bash tests/run-all.sh --mode repo` 且無失敗套件
- [ ] 未包含個人機密、憑證、個人 email 或硬編碼本機路徑
- [ ] 若新增或改寫外部來源內容，已更新 `THIRD_PARTY_NOTICES.md` 與來源標示
- [ ] 若影響行為契約（skill / hook / bootstrap / rules），已同步更新對應文件與測試
