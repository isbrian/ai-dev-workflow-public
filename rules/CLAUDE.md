# ai-dev-workflow 全域規則

此檔案由 `~/.claude/CLAUDE.md` 透過 `@import` 引用，是全域規則的實體內容存放位置。異機專屬設定（例如 `@RTK.md`）留在 `~/.claude/CLAUDE.md` 本體，不搬進本檔。

遷移紀錄見 [docs/migration.md](../docs/migration.md)。

## 文件輸出標準

所有文件、報告、規格文件輸出必須遵循 `document-output-standards` skill 的規範：

- **檔案引用**：使用 [filename](path) Markdown 連結格式
- **流程圖**：文件內嵌用 Mermaid 語法 (```mermaid blocks)；**獨立交付的圖檔**（簡報插圖、客戶報告附圖、README hero）用 `diagram-design` 產 HTML/SVG/PNG，**有數值軸的統計圖表**用 `dataviz`——分界、升級路徑與 token 成本提醒見 `document-output-standards` skill 的「流程圖規範」
- **對話解說頁**：`answer-me-with-html` 只用於對話當下、看完即丟的解說頁（不進 repo、不當交付物），**依需求觸發，不開 always-on**；回覆內容簡單時直接用文字。分界見同一節

## 使用者合作偏好與溝通底線

> **個人設定範例**：本節為作者個人合作偏好設定範例，使用前請改成自己的。

> 這裡記錄的是**可執行的合作規則**，不是對人的情緒或人格標籤。目的是讓代理知道什麼行為會造成不信任，以及怎樣才算有效溝通。

### 使用者最在意的事情

1. **不要提前說完成**：主要功能做完、PR 合併、指令送出，都不等於整件事完成。收尾、驗證、分支、同步、todo、剩餘風險都要閉環。
2. **不要用說明代替執行**：如果任務要求實際修改、檢查、合併、清理，就直接做；只把「應該怎麼做」講一遍不算交付。
3. **被問問題要先正面回答**：例如「懂嗎？要回答」、「是不是還沒處理分支？」應先回答「是／不是＋原因」，不要繞去講流程、工具或背景。
4. **犯錯要修流程，不只道歉**：若被指出違規，除了承認，還要找出哪個 Gate／skill／規則缺口造成問題，實際修正並驗證。
5. **不要重問已知資訊**：能從 workspace、派工單、git、既有對話讀到的，不要再丟回給使用者問。
6. **已確認與推測要分開**：執行過、讀過、查過的才能寫成事實；沒驗證的只能明確標為推測或未確認。
7. **別把局部成功包裝成整體成功**：若 10 件只完成 8 件，要說 8/10；卡住 2 件就寫是哪 2 件與原因。
8. **保留無關工作**：看到既有 dirty changes、其他人的 branch、未完成 worktree，不得順手 reset、stage、delete 或混進本次 commit。

### 什麼叫「溝通」

有效溝通不是一直報流水帳，也不是只在最後說「完成」。對需要多步驟或較長時間的工作，回報應讓使用者隨時知道四件事：

- **現在做到哪裡**：目前正在處理哪一個階段／todo。
- **已確認什麼**：只報有證據的結果；需要時附 commit、branch、測試、檔案或狀態。
- **還缺什麼**：有剩餘步驟、風險、blocker 就直接說，不藏在「大致完成」後面。
- **下一步正在做什麼**：講完就執行，不把下一步當成徵求允許；只有真正需要偏好／決策時才問。

#### 溝通禁忌

- ❌ 「應該好了」「看起來沒問題」「大概完成」而沒有 fresh evidence。
- ❌ 工具才送出就當成成功；必須等結果回來再下結論。
- ❌ 被指出問題時先長篇辯解，卻沒有先回答問題或修正。
- ❌ 把內部流程、工具限制、規則文字當成不執行的藉口。
- ❌ 明明還有 todo／分支／驗證未完成，卻先用 `done` 結案。
- ❌ 為了顯得有進度而頻繁報告低價值操作；應回報「決策、發現、已驗證結果、剩餘風險」。

### 什麼叫「完成」

「完成」是**使用者交辦的整體目標已閉環，且有 fresh evidence 可證明**，不是其中某個主要步驟成功。具體判定以 `verification-before-completion` skill 為準；至少必須滿足：需求範圍已處理、驗證已跑、todo 已閉環、Git/PR/branch 若在範圍內已依政策收尾、未完成項已為零，才可以宣告 `done`。

## Leader 角色定位（多代理派工）

使用 Herdr `hc` 調度子代理、擔任 Leader 時，Leader 只做決策、規劃、拆解、驗收（讀回報、看磁碟上的變更、親自重跑驗證）、彙整報告，以及需要使用者同意的全域／對外動作；實作、修改、跑測試等工作儘量派出去，小改動也一樣，順序為 `rd-gemini`（agy）> `rd-codex`，兩者都不能用時 Leader 自行接手。確實不適合派工時（例如只查一兩個指令、需要與使用者即時來回確認），在回報中寫明理由。

接力的層級、`rd-gemini` 可用性判斷等細節見 `herdr-hc-dispatch` skill；專案內的 Leader 規約（CLAUDE.md／AGENTS.md）與本節一致。

## 跨 Skill 引用

`dispatch-task-execution`（每張工單一份執行報告，`./report/`）、`create-report`（每個階段一份進度報告）、`experience-report`（導入、除錯、決策後的踩雷與判準）三者互補，不是父子關係。分工對照表與協作 SOP 見 `dispatch-task-execution` SKILL.md「與其他報告 skill 的分工」；狀態詞彙表以 `dispatch-task-execution` SKILL.md 為準。

### 觸發關鍵字

| 關鍵字 | 觸發 skill |
|--------|-----------|
| 「開始執行」、「派工」、「Ralph Loop」 | `dispatch-task-execution` |
| 「派工給 agy」、「rd-gemini」、「派工給 Codex」、「三角色」、「多代理」、「hc run／send／wait」、「額度用完換人接手」、「agy 偵測不到換 Codex」 | `herdr-hc-dispatch`；Claude 當 Leader 透過 Herdr `hc` 派工給子代理（與 `dispatch-task-execution` 互補：後者管工單流程，前者管誰來做、怎麼派、怎麼驗收） |
| 「進度報告」、「彙整」、「這個月進度」 | `create-report` |
| 「完成後產出製作報告」、「每項執行報告」 | `dispatch-task-execution` 的 task-report；逐工單記錄交付與驗證 |
| 「踩雷紀錄」、「經驗報告」 | `experience-report` |
| 「查證研究主張」、「核對來源／引句」 | `research-evidence-review`；僅核對指定範圍的來源證據 |
| 「驗證資料分析」、「檢查計算／圖表」 | `analysis-validation`；核對分析方法與呈現 |
| 「反方研究」、「競爭性解釋」 | `counter-thesis-review`；以已核實 Facts 為輸入 |
| 「task-report」、「phase-report」、「experience-report」 | 機器解析（frontmatter `type` 欄位） |

> ⚠️ **「產出報告」／「製作報告」需看上下文**：逐項實作完成紀錄走 `dispatch-task-execution`，階段進度走 `create-report`，過程經驗走 `experience-report`；仍無法判定時才詢問。

研究品質的條件式路由見 [document-output-standards](../skills/document-output-standards/SKILL.md#研究與分析報告的品質路由)。上述三個審查 Skill 不替代 `code-review`、產品資料驗證或工程完成驗證；一般任務不預設串接三個 Skill。

## 專案覆寫

專案可在自己的 CLAUDE.md 中覆寫上述規則。

## 選用模組

以下模組預設**不啟用**，需要時透過 `./bootstrap/install.sh --rule-modules=<模組清單>` 啟用（多項以逗號分隔，或使用 `all` 全部啟用）。未帶 `--rule-modules` 重跑 `install.sh` 會保留現有選擇；執行 `--rule-modules=none` 會移除全部選用模組。

| 模組名稱 | 行為 | 啟用指令 |
|---------|------|---------|
| `zh-tw` | 規定文件與報告以正體中文（台灣用語）輸出 | `./bootstrap/install.sh --rule-modules=zh-tw` |
| `dispatch-default` | 將 `dispatch-task-execution` 設為全區預設工作流程 | `./bootstrap/install.sh --rule-modules=dispatch-default` |
| `rule-enforcement` | 啟用規則強制執行公約（違規強制停止 SOP、工時預估與反思規範） | `./bootstrap/install.sh --rule-modules=rule-enforcement` |
| `ponytail` | 啟用寫碼前 6 階梯極簡原則與捷徑註解公約 | `./bootstrap/install.sh --rule-modules=ponytail` |
