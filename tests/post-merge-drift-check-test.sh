#!/usr/bin/env bash
# T-020 P1-3 行為測試：post-merge 漂移偵測能力
#
# 測什麼：
#   1. post-merge 的三項「本機狀態」檢查能抓到：
#      - symlink 被刪／指向錯誤／被實體目錄取代
#      - hook 副本落後
#      - ~/.claude/skills/ 舊 git repo 工作樹不乾淨
#   2. 既有 4 類提醒（skills/ 目錄、vendor、rules、hooks）沒有被擴充動作破壞
#   3. 跨機器相容：~/.claude/skills 不存在時不報錯、不中止（exit 0）
#   4. 全部正常時沒有誤報
#
# 設計原則：完全可逆——測完不留痕跡（測試分支刪除、symlink 歸位、hook 內容還原）。
# 測試分支從「當前分支」建立（不從 develop），且只 stage 明確路徑，
# 避免把待驗證的改動捲進測試分支後被刪除。
set -uo pipefail

# ponytail: stdlib: pwd 取得帳號家目錄並解析 HOME | upgrade if: 支援無 pwd 的平台
REAL_HOME="$(python3 -B -c 'import pwd,os; print(os.path.realpath(pwd.getpwuid(os.getuid()).pw_dir))')" || exit 2
TEST_HOME="$(python3 -B -c 'import os; print(os.path.realpath(os.environ.get("HOME", "")))')" || exit 2
if [ -z "${HOME:-}" ] || [ "${TEST_HOME}" = "${REAL_HOME}" ] || [ "${AI_DEV_WORKFLOW_ISOLATED_CLONE:-0}" != "1" ]; then
  echo '❌ 需要臨時 HOME 與 AI_DEV_WORKFLOW_ISOLATED_CLONE=1；請執行 bash tests/run-all.sh --mode repo，自動建立隔離 clone 與臨時 HOME。' >&2
  exit 2
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="${REPO_ROOT}/scripts/hooks/post-merge"
SKILLS_DIR="${HOME}/.claude/skills"
SCRIPTS_DIR="${HOME}/.claude/scripts"
cd "${REPO_ROOT}" || exit 1

START_BRANCH="$(git branch --show-current)"
TMP="$(mktemp -d)"
pass=0
fail=0
ok()  { echo "  ✅ $1"; pass=$((pass+1)); }
bad() { echo "  ❌ $1"; fail=$((fail+1)); }

# 前置：tracked 檔案必須沒有未提交變更。
# 這個測試會切換分支（建立測試分支再切回），git 在切換時會把未提交變更自動 stash，
# 測試結束後那些變更會被丟失——2026-11-26 實測，未提交的 hooks/README.md 修改
# 就這樣被帶走並消失（只有 dangling object 救得回來）。
# 測試宣稱「完全可逆——測完不留痕跡」，這道閘門是為了讓它真的成立。
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "❌ 工作樹有未提交的變更，請先 commit 或 stash 再跑這個測試"
  git status --short --untracked-files=no
  exit 1
fi

# run-all 的 clone 來自已提交 HEAD；只在隔離 clone 匯入呼叫端最新 hook。
source_repo="$(git remote get-url origin)"
if [ -f "${source_repo}/scripts/hooks/post-merge" ]; then
  cp "${source_repo}/scripts/hooks/post-merge" "${HOOK}" || exit 1
  git add scripts/hooks/post-merge || exit 1
  git -c user.name="T-035 probe" -c user.email="probe@example.com" commit -q --allow-empty -m "test: snapshot current post-merge hook" || exit 1
fi

cleanup() {
  git checkout "${START_BRANCH}" >/dev/null 2>&1 || true
  git branch -D test/t020-trigger test/t020-target test/t020-md-only test/t020-md-target >/dev/null 2>&1 || true
  [ -e "${TMP}/pr-merge.link" ] && [ ! -e "${SKILLS_DIR}/pr-merge" ] && mv "${TMP}/pr-merge.link" "${SKILLS_DIR}/pr-merge"
  [ -e "${TMP}/grilling.link" ] && [ ! -e "${SKILLS_DIR}/grilling" ] && mv "${TMP}/grilling.link" "${SKILLS_DIR}/grilling"
  [ -f "${TMP}/cm.bak" ] && cp "${TMP}/cm.bak" "${SCRIPTS_DIR}/context-monitor.sh"
  git -C "${SKILLS_DIR}" checkout -- REFERENCE.md >/dev/null 2>&1 || true
  rm -rf "${TMP}"
  return 0
}
trap cleanup EXIT

echo "== 準備：目前分支 ${START_BRANCH} =="

echo
echo "== D2-1：symlink 被刪掉時應偵測到 =="
mv "${SKILLS_DIR}/pr-merge" "${TMP}/pr-merge.link"
out="$(bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "已安裝的 skill symlink 有異常" \
   && printf '%s' "${out}" | grep -q "pr-merge（不存在 symlink）"; then
  ok "被刪的 symlink 被偵測到"
else
  bad "被刪的 symlink 未被偵測到"; echo "${out}"
fi
mv "${TMP}/pr-merge.link" "${SKILLS_DIR}/pr-merge"

echo
echo "== D2-2：symlink 指向錯誤時應偵測到 =="
mv "${SKILLS_DIR}/grilling" "${TMP}/grilling.link"
ln -s /tmp/t020-wrong-target "${SKILLS_DIR}/grilling"
out="$(bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "grilling（symlink 指向錯誤"; then
  ok "指向錯誤的 symlink 被偵測到"
else
  bad "指向錯誤的 symlink 未被偵測到"; echo "${out}"
fi
mv "${TMP}/grilling.link" "${SKILLS_DIR}/grilling"

echo
echo "== D2-3：hook 副本落後時應偵測到 =="
cp "${SCRIPTS_DIR}/context-monitor.sh" "${TMP}/cm.bak"
printf '\n# t020 stale marker\n' >> "${SCRIPTS_DIR}/context-monitor.sh"
out="$(bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "全域 hook 副本與 repo 不一致" \
   && printf '%s' "${out}" | grep -q "context-monitor.sh（內容與 repo 不同）"; then
  ok "落後的 hook 副本被偵測到"
else
  bad "落後的 hook 副本未被偵測到"; echo "${out}"
fi
cp "${TMP}/cm.bak" "${SCRIPTS_DIR}/context-monitor.sh"

echo
echo "== D2-4：舊 repo 有 tracked 變動時應偵測到（未追蹤的本機 skill 不算噪音）=="
printf '\n<!-- t020 legacy dirty marker -->\n' >> "${SKILLS_DIR}/REFERENCE.md"
out="$(bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "舊 git repo 有未提交的 tracked 變動"; then
  ok "舊 repo 的 tracked 變動被偵測到"
else
  bad "舊 repo 的 tracked 變動未被偵測到"; echo "${out}"
fi
git -C "${SKILLS_DIR}" checkout -- REFERENCE.md >/dev/null 2>&1
out="$(bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "舊 git repo 有未提交的 tracked 變動"; then
  bad "復原後仍誤報（噪音）"
else
  ok "復原後不再誤報"
fi

echo
echo "== D2-5：全部正常時不應有噪音 =="
out="$(bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "已安裝的 skill symlink 有異常" \
   || printf '%s' "${out}" | grep -q "全域 hook 副本與 repo 不一致"; then
  bad "正常狀態卻有誤報"; echo "${out}"
else
  ok "正常狀態無誤報"
fi

echo
echo "== G3：跨機器相容（HOME 下沒有 ~/.claude/skills）=="
mkdir -p "${TMP}/fakehome"
out="$(HOME="${TMP}/fakehome" bash "${HOOK}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ]; then ok "缺 ~/.claude/skills 時 exit 0"; else bad "exit=${rc}"; fi
if printf '%s' "${out}" | grep -q "已安裝的 skill symlink 有異常"; then
  bad "缺目錄時不應報 symlink 異常"
else
  ok "缺目錄時不報 symlink 異常"
fi

echo
echo "== G3-2：skill 路徑是實體目錄（symlink 被實體檔取代）時應偵測到 =="
mkdir -p "${TMP}/fakehome/.claude/skills/code-review"
out="$(HOME="${TMP}/fakehome" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "code-review（不是 symlink"; then
  ok "實體目錄取代 symlink 被偵測到"
else
  bad "實體目錄取代 symlink 未被偵測到"; echo "${out}"
fi

echo
echo "== G2：真實 merge 觸發既有 4 類提醒 =="
git checkout -b test/t020-trigger "${START_BRANCH}" >/dev/null 2>&1
mkdir -p skills/tmp-t020-probe
printf -- '---\nname: tmp-t020-probe\ndescription: 測試用臨時 skill，T-020 post-merge 觸發用\n---\n\n# tmp\n' > skills/tmp-t020-probe/SKILL.md
git rm -r -q --cached skills/grill-with-docs >/dev/null 2>&1
rm -rf skills/grill-with-docs
printf '\n# t020 test marker\n' >> vendor/answer-me-with-html/vendor.env
printf '\n<!-- t020 test marker -->\n' >> rules/CLAUDE.md
printf '\n# t020 test marker\n' >> hooks/context-monitor.sh
# 只 stage 明確路徑（不可用 git add -A）
git add skills/tmp-t020-probe vendor/answer-me-with-html/vendor.env rules/CLAUDE.md hooks/context-monitor.sh >/dev/null 2>&1
git -c user.name="T-020 probe" -c user.email="probe@example.com" commit -q -m "test(t020): 觸發 post-merge 四類提醒" >/dev/null 2>&1
git checkout -b test/t020-target "${START_BRANCH}" >/dev/null 2>&1
mkdir -p "${HOME}/.gemini"
out="$(git merge --no-ff test/t020-trigger -m "test(t020): merge 觸發 post-merge" 2>&1)"
rmdir "${HOME}/.gemini" 2>/dev/null || true
for pattern in "skills/ 目錄結構有變動" "vendor 宣告或 patch 有變動" "rules/（含 rules/modules/）有變動" "~/.gemini/GEMINI.md" "全域 hook 腳本有變動"; do
  if printf '%s' "${out}" | grep -q "${pattern}"; then
    ok "既有提醒仍在觸發：${pattern}"
  else
    bad "既有提醒未觸發：${pattern}"; echo "${out}"
  fi
done
if printf '%s' "${out}" | grep -q "tmp-t020-probe" && printf '%s' "${out}" | grep -q "grill-with-docs"; then
  ok "skills/ 新增與移除都被正確列出"
else
  bad "skills/ 新增／移除未被正確列出"; echo "${out}"
fi

echo
echo "== G2-2：只改 hooks/README.md 不應觸發 hook 部署提醒（install.sh 不部署 .md）=="
git checkout -b test/t020-md-only "${START_BRANCH}" >/dev/null 2>&1
printf '\n<!-- t020 md-only marker -->\n' >> hooks/README.md
git add hooks/README.md >/dev/null 2>&1
git -c user.name="T-020 probe" -c user.email="probe@example.com" commit -q -m "test(t020): 只改 hooks/README.md" >/dev/null 2>&1
git checkout -b test/t020-md-target "${START_BRANCH}" >/dev/null 2>&1
out="$(git merge --no-ff test/t020-md-only -m "test(t020): merge md-only" 2>&1)"
if printf '%s' "${out}" | grep -q "全域 hook 腳本有變動"; then
  bad "只改 .md 卻觸發 hook 部署提醒（誤報）"; echo "${out}"
else
  ok "只改 hooks/README.md 不觸發 hook 部署提醒"
fi
# 先切回起始分支再刪——對「當前所在分支」做 checkout -D 會失敗而留下殘枝
git checkout "${START_BRANCH}" >/dev/null 2>&1
git branch -D test/t020-md-only test/t020-md-target >/dev/null 2>&1

echo
echo "== T-021：版本契約檢查（live 版本 vs repo tag）=="
# 用沙盒 repo 隔離：AI_DEV_WORKFLOW_VERSION_REPO 指向測試用 repo，
# 不動本 repo 的真實 tag，也不影響其他檢查。
SANDBOX="${TMP}/version-repo"
mkdir -p "${SANDBOX}/skills/demo-skill" "${SANDBOX}/rules" "${SANDBOX}/scripts" "${SANDBOX}/bootstrap"
printf -- '---\nname: demo-skill\ndescription: 測試用\n---\n' > "${SANDBOX}/skills/demo-skill/SKILL.md"
printf '# rules\n' > "${SANDBOX}/rules/CLAUDE.md"
printf '#!/bin/sh\necho install\n' > "${SANDBOX}/bootstrap/install.sh"
printf '#!/bin/sh\necho verify\n' > "${SANDBOX}/scripts/verify-environment.sh"
git -C "${SANDBOX}" init -q
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "init"

# T-021-1：完全沒有 tag → 應提醒「尚未打過 tag」
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "沒有任何 repo tag 可對齊"; then
  ok "沒有 tag 時被提醒"
else
  bad "沒有 tag 時未被提醒"; echo "${out}"
fi

# T-021-2：打了 tag 且 HEAD 正在 tag 上 → 不應有版本提醒
git -C "${SANDBOX}" tag -a v1.0 -m "test tag"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "沒有任何 repo tag 可對齊" \
   || printf '%s' "${out}" | grep -q "符合「必須打 tag」條件"; then
  bad "HEAD 在 tag 上卻仍有版本提醒（噪音）"; echo "${out}"
else
  ok "HEAD 在 tag 上時無版本提醒"
fi

# T-021-3：tag-worthy 變動（新增 skill）且 HEAD 不在 tag 上 → 應提醒補 tag
git -C "${SANDBOX}" checkout -q -b feature/t021
mkdir -p "${SANDBOX}/skills/new-skill"
printf -- '---\nname: new-skill\ndescription: 測試用\n---\n' > "${SANDBOX}/skills/new-skill/SKILL.md"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: add skill"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "符合「必須打 tag」條件" \
   && printf '%s' "${out}" | grep -q "新增／刪除 skill"; then
  ok "tag-worthy 變動（新增 skill）被提醒"
else
  bad "tag-worthy 變動未被提醒"; echo "${out}"
fi

# T-021-4：只改 docs（設計文件明說不打 tag）→ 不應有版本提醒
# 從 v1.0（已打 tag 的 commit）開分支，讓這筆 docs commit 的 parent 就是 v1.0，
# 避免 diff 的比較基準（HEAD@{1}）落在別的分支狀態上。
git -C "${SANDBOX}" checkout -q -b feature/t021-docs v1.0
mkdir -p "${SANDBOX}/docs"
printf '# docs\n' > "${SANDBOX}/docs/README.md"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "docs: only docs change"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "符合「必須打 tag」條件"; then
  bad "只改 docs 卻觸發補 tag 提醒（誤報噪音）"; echo "${out}"
else
  ok "只改 docs 不觸發補 tag 提醒"
fi

# T-021-5：hook 腳本行為變更 → 應提醒補 tag（機制自己不能漏報這一類）
git -C "${SANDBOX}" checkout -q -b feature/t021-hook v1.0
mkdir -p "${SANDBOX}/scripts/hooks"
printf '#!/bin/sh\necho hook\n' > "${SANDBOX}/scripts/hooks/post-merge"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: hook behavior change"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "hook 行為變更"; then
  ok "hook 行為變更被提醒"
else
  bad "hook 行為變更未被提醒"; echo "${out}"
fi

# T-021-6：skill 的 SKILL.md 行為契約變更 → 應提醒補 tag（第五項條件）
git -C "${SANDBOX}" checkout -q -b feature/t021-skill v1.0
printf -- '---\nname: demo-skill\ndescription: 測試用（已改）\n---\n' > "${SANDBOX}/skills/demo-skill/SKILL.md"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: skill contract change"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "skill 行為契約變更"; then
  ok "skill 行為契約變更被提醒"
else
  bad "skill 行為契約變更未被提醒"; echo "${out}"
fi

# T-021-7：skill 的 schema（.json）新增 → 應提醒「skill 行為契約變更」，
#          且不應被誤報成「新增／刪除 skill」（條件 1 於 2026-11-26 精準化為以 SKILL.md 判定）
git -C "${SANDBOX}" checkout -q -b feature/t021-schema v1.0
mkdir -p "${SANDBOX}/skills/schemas"
printf '{}\n' > "${SANDBOX}/skills/schemas/task-report.schema.json"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: schema change"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "skill 行為契約變更"; then
  ok "skill schema 變更被提醒"
else
  bad "skill schema 變更未被提醒"; echo "${out}"
fi
if printf '%s' "${out}" | grep -q "新增／刪除 skill"; then
  bad "新增 schema 檔卻被誤報為「新增／刪除 skill」（條件 1 未精準化）"; echo "${out}"
else
  ok "新增 schema 檔不被誤報為新增 skill"
fi

# T-021-8：skill 目錄下的純文件（REFERENCE.md）變更 → 不應提醒（說明不是契約）
git -C "${SANDBOX}" checkout -q -b feature/t021-skill-doc v1.0
printf '# 參考\n' > "${SANDBOX}/skills/REFERENCE.md"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "docs: skill reference doc change"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "符合「必須打 tag」條件"; then
  bad "skill 純文件變更卻觸發補 tag 提醒（誤報噪音）"; echo "${out}"
else
  ok "skill 純文件變更不觸發補 tag 提醒"
fi

# T-021-9：scripts/ 下其他流程腳本變更 → 應提醒補 tag（第六項條件）
git -C "${SANDBOX}" checkout -q -b feature/t021-flowscript v1.0
mkdir -p "${SANDBOX}/scripts/guards"
printf '#!/bin/sh\necho guard\n' > "${SANDBOX}/scripts/guards/git-clean-guard.sh"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: flow script change"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "其他流程腳本行為變更"; then
  ok "其他流程腳本行為變更被提醒"
else
  bad "其他流程腳本行為變更未被提醒"; echo "${out}"
fi

# T-021-10：新增 .agents/skills/<name>/SKILL.md（Codex 端 skill 納入版控）→ 應提醒「新增／刪除 skill」
git -C "${SANDBOX}" checkout -q -b feature/t021-agents-add v1.0
mkdir -p "${SANDBOX}/.agents/skills/agents-demo-skill"
printf -- '---\nname: agents-demo-skill\ndescription: 測試用\n---\n' > "${SANDBOX}/.agents/skills/agents-demo-skill/SKILL.md"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: add agents skill"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "新增／刪除 skill"; then
  ok "新增 .agents/ skill 被提醒"
else
  bad "新增 .agents/ skill 未被提醒"; echo "${out}"
fi

# T-021-11：修改 .agents/skills/<name>/SKILL.md → 應提醒「skill 行為契約變更」
git -C "${SANDBOX}" checkout -q -b feature/t021-agents-mod v1.0
mkdir -p "${SANDBOX}/.agents/skills/agents-demo-skill"
printf -- '---\nname: agents-demo-skill\ndescription: 測試用\n---\n' > "${SANDBOX}/.agents/skills/agents-demo-skill/SKILL.md"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: add agents skill baseline"
printf -- '---\nname: agents-demo-skill\ndescription: 測試用（已改）\n---\n' > "${SANDBOX}/.agents/skills/agents-demo-skill/SKILL.md"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: modify agents skill"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "skill 行為契約變更"; then
  ok "修改 .agents/ skill 被提醒"
else
  bad "修改 .agents/ skill 未被提醒"; echo "${out}"
fi

# T-021-12：修改 rules/modules/<name>.md → 應提醒「rules/（含 rules/modules/）內容變更」（T-072）
git -C "${SANDBOX}" checkout -q -b feature/t021-rule-module v1.0
mkdir -p "${SANDBOX}/rules/modules"
printf '# zh-tw module\n' > "${SANDBOX}/rules/modules/zh-tw.md"
git -C "${SANDBOX}" add -A
git -C "${SANDBOX}" -c user.name="T-021 probe" -c user.email="probe@example.com" commit -q -m "feat: add rule module"
out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"
if printf '%s' "${out}" | grep -q "rules/（含 rules/modules/）內容變更" \
   && printf '%s' "${out}" | grep -q "rules/modules/zh-tw.md"; then
  ok "修改 rules/modules/ 觸發補 tag 提醒"
else
  bad "修改 rules/modules/ 未觸發補 tag 提醒"; echo "${out}"
fi

echo
echo "== T-035：Herdr 部署來源、README 與版本契約 =="
for entry in templates/rd-codex.md deploy.sh README.md; do
  git checkout -q "${START_BRANCH}" || exit 1
  git checkout -q -b "test/t035-${entry//\//-}" || exit 1
  printf '\n# t035 probe\n' >> "herdr/${entry}"
  git add "herdr/${entry}" || exit 1
  git -c user.name="T-035 probe" -c user.email="probe@example.com" commit -qm "test: Herdr ${entry}" || exit 1
  git checkout -q -b "test/t035-target-${entry//\//-}" "${START_BRANCH}" || exit 1
  out="$(git merge --no-ff "test/t035-${entry//\//-}" -m "test: Herdr merge" 2>&1)"; rc=$?
  if [ "${rc}" -ne 0 ]; then bad "Herdr merge 失敗 exit=${rc}"; fi
  # 實測 pathspec：一般 * 會跨子目錄，精確排除 README 才能保留 template。
  broad="$(git diff --name-only 'HEAD@{1}' HEAD -- herdr/ ':(exclude)herdr/*.md')"
  exact="$(git diff --name-only 'HEAD@{1}' HEAD -- herdr/ ':(exclude)herdr/README.md')"
  if [ "${entry}" = templates/rd-codex.md ]; then
    if [ -z "${broad}" ] && [ "${exact}" = herdr/templates/rd-codex.md ]; then
      ok "pathspec 實測：herdr/*.md 會排除 template；精確 README 排除保留 template"
    else bad "pathspec 實測結果不符"; fi
  fi
  if [ "${entry}" = README.md ]; then
    if ! printf '%s' "${out}" | grep -qE 'Herdr 執行環境有變動|Herdr 執行環境行為變更'; then
      ok "Herdr README 不觸發部署或補 tag 提醒"
    else bad "Herdr README 誤報"; echo "${out}"; fi
  else
    if printf '%s' "${out}" | grep -q 'Herdr 執行環境有變動' && printf '%s' "${out}" | grep -q './bootstrap/install.sh'; then
      ok "${entry} merge 觸發部署提醒"
    else bad "${entry} 未觸發部署提醒"; echo "${out}"; fi
    mkdir -p "${SANDBOX}/herdr/$(dirname "${entry}")"
    printf '# t035 version probe\n' > "${SANDBOX}/herdr/${entry}"
    git -C "${SANDBOX}" add "herdr/${entry}" || exit 1
    git -C "${SANDBOX}" -c user.name="T-035 probe" -c user.email="probe@example.com" commit -qm "test: Herdr version" || exit 1
    version_out="$(AI_DEV_WORKFLOW_VERSION_REPO="${SANDBOX}" bash "${HOOK}" 2>&1)"; rc=$?
    if [ "${rc}" -eq 0 ] && printf '%s' "${version_out}" | grep -q 'Herdr 執行環境行為變更' && printf '%s' "${version_out}" | grep -q '符合「必須打 tag」條件'; then
      ok "${entry} 未打 tag 觸發版本提醒"
    else bad "${entry} 未觸發版本提醒"; echo "${version_out}"; fi
  fi
  git checkout -q "${START_BRANCH}" || exit 1
  git branch -D "test/t035-${entry//\//-}" "test/t035-target-${entry//\//-}" >/dev/null || exit 1
done

echo
echo "== T-035：本機 template 漂移與未安裝相容性 =="
herdr_home="${TMP}/herdr-home"
mkdir -p "${herdr_home}/.local/bin" "${herdr_home}/.config/herdr-core/templates"
printf '#!/bin/sh\nexit 0\n' > "${herdr_home}/.local/bin/hc"
chmod +x "${herdr_home}/.local/bin/hc"
# 用真正的部署腳本建立乾淨狀態，fixture 才會跟 deploy.sh --check 的判斷一致。
if ! deploy_out="$(HOME="${herdr_home}" bash "${REPO_ROOT}/herdr/deploy.sh" 2>&1)"; then
  bad "deploy.sh 建立 fixture 失敗"; echo "${deploy_out}"
fi
out="$(HOME="${herdr_home}" bash "${HOOK}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && ! printf '%s' "${out}" | grep -q 'Herdr 多代理執行環境與 repo 不一致'; then
  ok "正常 template 不誤報"
else bad "正常 template 誤報"; echo "${out}"; fi
chmod -x "${herdr_home}/.local/bin/agy-helper"
out="$(HOME="${herdr_home}" bash "${HOOK}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && printf '%s' "${out}" | grep -q 'Herdr 多代理執行環境與 repo 不一致' && printf '%s' "${out}" | grep -q 'agy-helper'; then
  ok "agy-helper 缺少 +x 權限被偵測，hook 維持 exit 0"
else bad "agy-helper 缺少 +x 權限漏報"; echo "${out}"; fi
chmod +x "${herdr_home}/.local/bin/agy-helper"
printf '\n# drift\n' >> "${herdr_home}/.config/herdr-core/templates/rd-codex.md"
out="$(HOME="${herdr_home}" bash "${HOOK}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && printf '%s' "${out}" | grep -q 'Herdr 多代理執行環境與 repo 不一致' && printf '%s' "${out}" | grep -q 'rd-codex.md'; then
  ok "template 漂移被偵測，hook 維持 exit 0"
else bad "template 漂移漏報"; echo "${out}"; fi
out="$(HOME="${TMP}/fakehome" bash "${HOOK}" 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && ! printf '%s' "${out}" | grep -q 'Herdr 多代理執行環境與 repo 不一致'; then
  ok "未安裝 hc 時不誤報"
else bad "未安裝 hc 時誤報"; echo "${out}"; fi

echo
echo "== T-035：雙生規則函式（真實文件只讀） =="
# 函式層級驗證避免依賴本機部署，來源與工作樹一致。
sed -n '/^check_project_rules() {/,/^}/p' "${source_repo}/scripts/verify-environment.sh" > "${TMP}/check-project-rules.sh" || exit 1
source "${TMP}/check-project-rules.sh"
declare -F check_project_rules >/dev/null || { bad "無法載入雙生規則檢查函式"; exit 1; }
rules_fixture="${TMP}/rules-fixture"
mkdir -p "${rules_fixture}"
cp "${source_repo}/CLAUDE.md" "${rules_fixture}/CLAUDE.md"
cp "${source_repo}/AGENTS.md" "${rules_fixture}/AGENTS.md"
# 本測試已啟用與 verify-environment 相同的 pipefail。
for scenario in equal outside changed missing-markers unpaired duplicate absent; do
  cp "${source_repo}/AGENTS.md" "${rules_fixture}/AGENTS.md"
  case "${scenario}" in
    outside) printf '\n# 工具專屬內容\n' >> "${rules_fixture}/AGENTS.md" ;;
    changed) sed '/^<!-- BEGIN HERDR-MULTI-AGENT-RULES -->$/a\
測試差異
' "${rules_fixture}/AGENTS.md" > "${rules_fixture}/next"; mv "${rules_fixture}/next" "${rules_fixture}/AGENTS.md" ;;
    missing-markers) sed '/^<!-- .* HERDR-MULTI-AGENT-RULES -->$/d' "${rules_fixture}/AGENTS.md" > "${rules_fixture}/next"; mv "${rules_fixture}/next" "${rules_fixture}/AGENTS.md" ;;
    unpaired) sed '/^<!-- END HERDR-MULTI-AGENT-RULES -->$/d' "${rules_fixture}/AGENTS.md" > "${rules_fixture}/next"; mv "${rules_fixture}/next" "${rules_fixture}/AGENTS.md" ;;
    duplicate) sed -n '/^<!-- BEGIN HERDR-MULTI-AGENT-RULES -->$/,/^<!-- END HERDR-MULTI-AGENT-RULES -->$/p' "${rules_fixture}/CLAUDE.md" >> "${rules_fixture}/AGENTS.md" ;;
    absent) rm "${rules_fixture}/AGENTS.md" ;;
  esac
  out="$(check_project_rules "${rules_fixture}" 2>&1)"; rc=$?
  case "${scenario}" in
    equal|outside|absent) expected=0 ;;
    *) expected=1 ;;
  esac
  if [ "${rc}" -eq "${expected}" ] && { [ "${expected}" -eq 0 ] || printf '%s' "${out}" | grep -qF '[E_RULE_DRIFT]'; }; then
    ok "雙生規則 ${scenario} exit=${rc}：${out}"
  else bad "雙生規則 ${scenario} exit=${rc}（預期 ${expected}）：${out}"; fi
done

echo
echo "== 清理確認 =="
git checkout "${START_BRANCH}" >/dev/null 2>&1
git branch -D test/t020-trigger test/t020-target >/dev/null 2>&1
echo "  當前分支：$(git branch --show-current)"
echo "  工作樹殘留：$(git status --porcelain | tr '\n' ' ')"
echo "  ~/.claude/skills/pr-merge：$(readlink "${SKILLS_DIR}/pr-merge" 2>/dev/null || echo MISSING)"
echo "  ~/.claude/skills/grilling：$(readlink "${SKILLS_DIR}/grilling" 2>/dev/null || echo MISSING)"
echo "  hook 副本與 repo 一致：$(cmp -s hooks/context-monitor.sh "${SCRIPTS_DIR}/context-monitor.sh" && echo yes || echo no)"

echo
echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
