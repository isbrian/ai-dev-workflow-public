#!/usr/bin/env bash
# T-021 殘餘 B：repo 內 .agents/ 的部分納管（Codex 端 openspec 骨架）行為測試
#
# 測什麼：
#   1. 4 支 opsx 4 階段 skill（.agents/skills/openspec-*-change/）已被版控
#   2. 它們**沒有**被 .gitignore 忽略（否定規則正確）
#   3. 其餘 CLI 產物（source-command-opsx-*、其他 .agents/ 路徑）仍被忽略
#   4. 兩邊副本逐位元組相同（Codex 端 .agents/ vs Claude 端 .claude/）
#   5. provenance 仍可考（frontmatter 的 generatedBy）
#   6. 工作樹乾淨：CLI 產物不會弄髒工作樹，也沒有漏追蹤的殘留
#
# 設計原則：唯讀檢查（git ls-files／check-ignore／cmp／status），不改任何檔案。
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}" || exit 1
pass=0
fail=0
ok()  { echo "  ✅ $1"; pass=$((pass+1)); }
bad() { echo "  ❌ $1"; fail=$((fail+1)); }

SKILLS="openspec-apply-change openspec-archive-change openspec-explore openspec-propose"

echo "== 準備 =="
echo "  repo：${REPO_ROOT}"

echo
echo "== A-1：4 支 openspec-*-change 已被版控 =="
for s in ${SKILLS}; do
  if git ls-files --error-unmatch ".agents/skills/${s}/SKILL.md" >/dev/null 2>&1; then
    ok ".agents/skills/${s}/SKILL.md 已追蹤"
  else
    bad ".agents/skills/${s}/SKILL.md 未被追蹤"
  fi
done
count="$(git ls-files '.agents/' | wc -l | tr -d ' ')"
if [ "${count}" = "4" ]; then
  ok ".agents/ 追蹤數為 4（只有 openspec-*-change）"
else
  bad ".agents/ 追蹤數為 ${count}（應為 4）"
fi

echo
echo "== A-2：納管的 4 支不被 .gitignore 忽略 =="
for s in ${SKILLS}; do
  if git check-ignore -q ".agents/skills/${s}/SKILL.md"; then
    bad ".agents/skills/${s}/SKILL.md 被 .gitignore 忽略（否定規則失效）"
  else
    ok ".agents/skills/${s}/SKILL.md 未被忽略"
  fi
done

echo
echo "== A-3：其餘 CLI 產物仍被忽略 =="
for p in \
  ".agents/skills/source-command-opsx-apply/SKILL.md" \
  ".agents/skills/source-command-opsx-archive/SKILL.md" \
  ".agents/skills/source-command-opsx-explore/SKILL.md" \
  ".agents/skills/source-command-opsx-propose/SKILL.md" \
  ".agents/任意其他檔案.md"
do
  if git check-ignore -q "${p}"; then
    ok "${p} 已忽略"
  else
    bad "${p} 未被忽略（應忽略）"
  fi
done

echo
echo "== A-4：兩邊副本逐位元組相同 =="
for s in ${SKILLS}; do
  a=".agents/skills/${s}/SKILL.md"
  b=".claude/skills/${s}/SKILL.md"
  if [ ! -f "${a}" ] || [ ! -f "${b}" ]; then
    bad "${s}：某一側檔案不存在（Codex 端 ${a}、Claude 端 ${b}）"
  elif cmp -s "${a}" "${b}"; then
    ok "${s}：兩側完全相同"
  else
    bad "${s}：兩側內容分歧——CLI 重跑只重生了一側？"
  fi
done

echo
echo "== A-5：provenance 仍可考（generatedBy）=="
gen="$(grep -h 'generatedBy' .agents/skills/openspec-apply-change/SKILL.md 2>/dev/null | tr -d ' ')"
if [ -n "${gen}" ]; then
  ok "frontmatter 仍記有 ${gen}"
else
  bad "frontmatter 缺少 generatedBy（來源版本不可考）"
fi

echo
echo "== A-6：沒有漏追蹤的殘留（CLI 產物不弄髒工作樹）=="
# 只看「未被追蹤、且沒被 .gitignore 忽略」的檔案——這才是會弄髒工作樹的那一類。
# （已被追蹤但尚未 commit 的 staged 變更不算殘留，那是進行中的工作。）
dirty="$(git ls-files --others --exclude-standard -- .agents | tr -d ' ')"
if [ -z "${dirty}" ]; then
  ok ".agents/ 沒有未被忽略的未追蹤殘留"
else
  bad ".agents/ 有未被忽略的未追蹤殘留：${dirty}"
fi

echo
echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
