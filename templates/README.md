# templates/

**本 repo 不設報告範本。** 這個目錄只留這份說明。

## 為什麼沒有

設計文件（[2026-09-01 repo design](../docs/superpowers/specs/2026-09-01-ai-dev-workflow-repo-design.md)）
原本規劃這個目錄放 `task-report.md`／`phase-report.md`／`qa-report.md` 三份範本；
2026-09-01 bootstrap 時先建了目錄結構，範本內容留空。**T-021 P3-3（2026-11-26）正式定案為不建**，
理由是報告格式已有兩份可驗證的真實來源，再放一份 markdown 範本只會多一條會漂移的副本：

| 內容 | 權威來源 |
|------|---------|
| 檔名命名規範 | [skills/REFERENCE.md §5](../skills/REFERENCE.md#5-報告檔名命名規範naming-conventions) |
| frontmatter 欄位 | [skills/REFERENCE.md §6](../skills/REFERENCE.md#6-frontmatter-規範) |
| 狀態符號／暫停原因 | [REFERENCE §3](../skills/REFERENCE.md#3-共用狀態詞彙表status-vocabulary)、[§4](../skills/REFERENCE.md#4-暫停原因子狀態表pause-reason-sub-states) |
| 機器可驗證的契約 | [skills/schemas/](../skills/schemas/)：`task-report`／`phase-report`／`review-report`／`skill-frontmatter`／`reference-doc` |
| 產出流程與 frontmatter 範例 | [dispatch-task-execution/SKILL.md §報告格式](../skills/dispatch-task-execution/SKILL.md) |

格式不符會被 `python3 skills/scripts/validate-frontmatter.py --dir report/` 擋下——
**規格由 schema 把關，比靠人記得「去某處複製範本」可靠**（T-021 的其他子項就是為了消除這類雙軌）。

## 要怎麼產出報告

照 `dispatch-task-execution` 的 SOP 走：frontmatter 必填、檔名依 §5 規範。
需要範例就看該 skill 的 SKILL.md，不需要從這個目錄複製。

## 若日後真的要放範本

不要手寫一份與 REFERENCE.md／schema 平行的副本——那正是本 repo 要消除的問題。兩個可行方向：

- **由 schema 推導**：欄位的唯一真相來源是 `skills/schemas/*.json`，範本由它生成而非手維護
- **維持現狀**：產出端已是 skill 內的範例，檔案化的副本只是多一處要同步的地方
