# Pinned Commit

本目錄是 **全區配置**，不是專案。它是全域 skill `diagram-design` 的維護站，
與其他 24 個全域 skill 一樣以 `ai-dev-workflow` 為實體所在地。

**刻意不使用** `/plugin marketplace add` 與 auto-update，改以固定 commit 的本地 clone 安裝。
理由：marketplace auto-update 等同授予第三方 repo 對 `~/.claude` 的持續寫入權；42k stars 不等於作者帳號不會被盜。
更新一律由人工發動、審過 diff 再 rebase。

決策記錄見 [ADR-0002](../../docs/adr/0002-diagram-design-adoption.md)。

## 當前鎖定版本

| 項目 | 值 |
|---|---|
| Commit | `dc1ace47b99a419e42d01a03cb6ace5346efa8ae` |
| Date | 2026-09-19T17:47:52+00:00 |
| Subject | chore(release): bump plugin manifests to 2.6.33 |
| Author | github-actions[bot] |
| Plugin 版本 | 2.6.33 |
| 上游 | https://github.com/cathrynlavery/diagram-design |
| 授權 | MIT |

原始輸出（`rtk proxy git log -1`，未經 hook 過濾）：

```text
commit: dc1ace47b99a419e42d01a03cb6ace5346efa8ae
author: github-actions[bot] <41898282+github-actions[bot]@users.noreply.github.com>
date:   2026-09-19T17:47:52+00:00
subject: chore(release): bump plugin manifests to 2.6.33
```

## 目錄結構

```text
ai-dev-workflow/vendor/diagram-design/
├── upstream/          ← 第三方 clone（.gitignore 排除，不進版控）
│   ├── main           ← 純淨追上游
│   └── local-tw       ← 我們的 patch，日常使用的分支
├── patches/           ← local-tw 的 commit 匯出檔，**受版控的還原來源**
├── .venv/             ← Python 環境（.gitignore 排除，含絕對路徑不可攜）
├── todo/todo.md       ← 派工單
├── report/            ← 執行報告 9 份
├── samples/           ← 繁中迴歸基準（4 組 HTML/PNG/SVG）
└── PINNED_COMMIT.md   ← 本檔
```

`~/.claude/skills/diagram-design` → symlink 至 `vendor/diagram-design/upstream/skills/diagram-design`。
symlink 指向 working tree，所以**當前 checkout 的分支決定實際生效的 skill 內容**。日常停在 `local-tw`。

## 從零還原（`upstream/` 不在版控內）

```bash
cd <ai-dev-workflow>/vendor/diagram-design
git clone https://github.com/cathrynlavery/diagram-design.git upstream
cd upstream
git checkout dc1ace47b99a419e42d01a03cb6ace5346efa8ae
git switch -c local-tw
git am ../patches/*.patch          # 依序套用我們的 4 個 patch

# 重建 Python 環境
cd .. && uv venv --python 3.12 .venv
uv pip install --python .venv/bin/python playwright pillow
# chromium 若已在 ~/Library/Caches/ms-playwright/ 就不必重下載

# 重建 symlink
ln -s "$PWD/upstream/skills/diagram-design" ~/.claude/skills/diagram-design
```

`patches/` 的還原能力已實測：四個 patch 依序套用後，與 `local-tw` **逐位元組一致**。

## 更新 SOP（人工發動）

```bash
cd upstream
rtk proxy git fetch origin                      # 取原始輸出，不信任摘要
rtk proxy git log --oneline HEAD..origin/main   # 先審 diff 再決定
git checkout main && git merge --ff-only origin/main
git checkout local-tw && git rebase main        # 我們的 patch 重新套上
git format-patch main..local-tw -o ../patches   # 重新匯出 patch
```

rebase 後**必須**：

1. 重跑 `samples/` 的迴歸驗證（三件組 + 肉眼）
2. 確認 `verify-docs-sync.py` 的 FAIL **仍只有 5 條**（數量變多代表上游新增了我們沒跟上的檢查）
3. 更新本檔的鎖定版本與 `patches/`

**上游迭代很快**（2026-09-18 一天內發了 2.6.31、2.6.32，隔日 2.6.33），建議**按需更新**——有想要的新 visual type 再追，不要跟隨每個版本。

## 已知技術債

`local-tw` 無法通過上游的 `verify-docs-sync.py`（實測 `main` exit 0、`local-tw` exit 1、5 findings），因為該檢查預設 template 裡一定有 Google Fonts `<link>`，而我們移除了它。

**後果**：要回饋上游的修正**不能從 `local-tw` 出發**，必須從 `main` 開乾淨分支只帶該項改動。
