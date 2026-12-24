#!/usr/bin/env bash
# T-029：所有 git clean 行為只在自建沙盒執行；本機部署只做唯讀檢查。
set -uo pipefail
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ONLY=0
case "${1:-}" in
  "") ;;
  --repo-only) REPO_ONLY=1 ;;
  *) echo "用法：$0 [--repo-only]" >&2; exit 2 ;;
esac
[ "$#" -le 1 ] || { echo "用法：$0 [--repo-only]" >&2; exit 2; }
GUARD="${HOME}/.local/bin/git"
LEGACY="${HOME}/.claude/skills"
SANDBOX="$(mktemp -d)" || exit 1
# ponytail: native: mktemp 與 EXIT trap 管理隔離目錄 | upgrade if: 測試改為平行共用 fixture
trap 'rm -rf -- "${SANDBOX}"' EXIT
SANDBOX="$(cd "${SANDBOX}" && pwd -P)"
pass=0
fail=0
ok()  { echo "  ✅ $1"; pass=$((pass+1)); }
bad() { echo "  ❌ $1"; fail=$((fail+1)); }

mkdir -p "${SANDBOX}/legacy-skills/personal-a" "${SANDBOX}/bin" "${SANDBOX}/other-repo/junk" || exit 1
cp "${REPO_ROOT}/scripts/guards/git-clean-guard.sh" "${SANDBOX}/bin/git" || exit 1
chmod +x "${SANDBOX}/bin/git" || exit 1
export PATH="${SANDBOX}/bin:${PATH}"
export AI_DEV_WORKFLOW_LEGACY_SKILLS_DIR="${SANDBOX}/legacy-skills"
git -C "${SANDBOX}/legacy-skills" init -q || exit 1
git -C "${SANDBOX}/legacy-skills" config clean.requireForce true || exit 1
printf 'personal fixture\n' > "${SANDBOX}/legacy-skills/personal-a/SKILL.md"
ln -s personal-a "${SANDBOX}/legacy-skills/shared-link" || exit 1

echo '== G-2：沙盒舊 repo 的破壞性 clean 被擋下 =='
for cmd in "clean -fdx" "clean -fd" "clean -f -d -x"; do
  out="$(cd "${SANDBOX}/legacy-skills" && git ${cmd} 2>&1)"; rc=$?
  if [ "${rc}" -eq 1 ] && printf '%s' "${out}" | grep -q '^\[guard\]' \
     && [ "$(cat "${SANDBOX}/legacy-skills/personal-a/SKILL.md" 2>/dev/null)" = 'personal fixture' ] \
     && [ -L "${SANDBOX}/legacy-skills/shared-link" ] \
     && [ "$(readlink "${SANDBOX}/legacy-skills/shared-link")" = personal-a ]; then
    ok "git ${cmd} 被攔截且個人 skill、symlink 完好"
  else
    bad "git ${cmd} 安全斷言失敗（exit=${rc}）"; echo "${out}"
  fi
done

echo '== G-3：沙盒 dry-run 與無參數放行 =='
out="$(cd "${SANDBOX}/legacy-skills" && git clean -nd 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && ! printf '%s' "${out}" | grep -q '^\[guard\]'; then
  ok 'git clean -nd 放行'
else
  bad "git clean -nd 異常（exit=${rc}）"; echo "${out}"
fi
out="$(cd "${SANDBOX}/legacy-skills" && git clean 2>&1)"; rc=$?
if [ "${rc}" -ne 0 ] && printf '%s' "${out}" | grep -Eq 'requireForce|refusing to clean' \
   && ! printf '%s' "${out}" | grep -q '^\[guard\]'; then
  ok '無參數交給 git 回報 requireForce'
else
  bad "無參數行為異常（exit=${rc}）"; echo "${out}"
fi

echo '== G-4：沙盒其他 repo 可以 clean =='
git -C "${SANDBOX}/other-repo" init -q || exit 1
printf 'junk\n' > "${SANDBOX}/other-repo/junk/f.txt"
out="$(cd "${SANDBOX}/other-repo" && git clean -fd 2>&1)"; rc=$?
if [ "${rc}" -eq 0 ] && [ ! -d "${SANDBOX}/other-repo/junk" ]; then
  ok '其他 repo 的 git clean -fd 確實刪除沙盒 junk'
else
  bad "其他 repo clean 異常（exit=${rc}）"; echo "${out}"
fi

if [ "${REPO_ONLY}" -eq 1 ] || [ ! -d "${LEGACY}" ]; then
  echo '⏭️ [SKIP] G-1／G-5：略過本機唯讀部署檢查'
else
  echo '== G-1：本機墊片唯讀比對 =='
  if [ -x "${GUARD}" ] && cmp -s "${GUARD}" "${REPO_ROOT}/scripts/guards/git-clean-guard.sh"; then
    ok '墊片已部署且與 repo 一致'
  else
    bad '墊片不存在或內容漂移，請重跑 bootstrap/install.sh'
  fi
  echo '== G-5：本機 skill 與 symlink 唯讀檢查 =='
  miss=0
  for d in apps-script-data-endpoint aspnet-core-patterns auditing-mcp-servers-for-tool-poisoning \
           backlog-operations backlog brainstorm cloudflare-api-ops codebase-memory \
           control-plane-drift-diagnose deploy detecting-indirect-prompt-injection \
           detecting-malicious-npm-packages detecting-typosquatting-packages-in-npm-pypi \
           html-report implementing-secret-scanning-with-gitleaks performing-security-headers-audit \
           securing-agentic-ai-tool-invocation securing-github-actions-workflows \
           testing-api-security-with-owasp-top-10 testing-cors-misconfiguration \
           testing-for-broken-access-control testing-for-sensitive-data-exposure; do
    [ -f "${LEGACY}/${d}/SKILL.md" ] || { echo "    ⚠️ ${d}/SKILL.md 遺失"; miss=$((miss+1)); }
  done
  if [ "${miss}" -eq 0 ]; then
    ok "22 支本機專屬 skill 完好"
  else
    bad "22 支本機專屬 skill 有 ${miss} 支遺失"
  fi

  ok_sym=0
  expected_sym=0
  for skill in "${REPO_ROOT}"/skills/*/SKILL.md; do
    [ -f "${skill}" ] || continue
    n="$(basename "$(dirname "${skill}")")"
    expected_sym=$((expected_sym+1))
    [ -L "${LEGACY}/${n}" ] && [ -f "${LEGACY}/${n}/SKILL.md" ] && ok_sym=$((ok_sym+1))
  done
  if [ "${expected_sym}" -gt 0 ] && [ "${ok_sym}" -eq "${expected_sym}" ]; then
    ok "指向本 repo 的 symlink 正常（${ok_sym}/${expected_sym} 支）"
  else
    bad "symlink 正常 ${ok_sym}/${expected_sym} 支"
  fi
fi

echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
