#!/usr/bin/env bash
# hook-behavior-probe.sh — 全域 hook 的「行為級」驗證
#
# 為什麼需要這個（2026-10-25）：
#   只檢查「hook 腳本存在」或「設定能解析」不足以證明 hook 有效。
#   T-140 全區盤點就是只做了存在性檢查，結果三個 hook 實際上是靜默失效的：
#     - measurement-guard：解析器只認 tool_response.output，但 Claude Code
#       實際送 stdout → 取不到輸出 → 提前放行
#     - ja-vocab-check.sh：macOS bash 3.2 不支援含非 ASCII 鍵的 declare -A
#       → 詞表為空 → 永遠回報「乾淨」
#     - git-master-guard：專案註冊路徑指向未掛載外接碟 → exit 127、零防護
#   本腳本用「真實 payload 形狀」餵 hook，檢查退出碼是否符合預期。
#
# 用法：
#   ./tests/hook-behavior-probe.sh                    # 測 ~/.claude/scripts
#   HOOKS_DIR=./hooks ./tests/hook-behavior-probe.sh   # 測 repo 內的版本
#   HOOKS_DIR=./hooks ./tests/hook-behavior-probe.sh --guards-only  # 只測守衛
#
# 退出碼：0 = 全部通過，1 = 有失敗
#
# payload 形狀依據：2026-10-25 實測本機 transcript
#   Bash tool_response 鍵 = stdout / stderr / interrupted / isImage / noOutputExpected

set -uo pipefail

HOOKS_DIR="${HOOKS_DIR:-${HOME}/.claude/scripts}"
TMP_DIR="$(mktemp -d)"
TMP_DIR="$(cd "${TMP_DIR}" && pwd -P)"
PROBE_SESSION="hook-probe-$$"
trap 'rm -rf "${TMP_DIR}"; rm -f "${HOME}/.claude/state/context-usage-${PROBE_SESSION}.txt"' EXIT
mkdir -p "${TMP_DIR}/no-python"
printf '#!/bin/sh\nexit 127\n' > "${TMP_DIR}/no-python/python3"
chmod +x "${TMP_DIR}/no-python/python3"

pass=0
fail=0
run_count=0

verify_run_count() {
  # 不含直接呼叫 check 的斷言；新增或刪除案例時同步更新預期次數。
  local expected="${1}"
  if [ "${run_count}" -ne "${expected}" ]; then
    check case-count "${expected}" "${run_count}" '有案例未執行'
  fi
}

check() { # check <名稱> <期望 exit> <實際 exit> [stderr 摘要]
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
    printf '  ✅ %-36s exit=%s\n' "$1" "$3"
  else
    fail=$((fail + 1))
    printf '  ❌ %-36s 期望=%s 實際=%s  %s\n' "$1" "$2" "$3" "${4:-}"
  fi
}

run() { # run <名稱> <期望 exit> <hook 指令> <stdin JSON>
  run_count=$((run_count + 1))
  local name="$1" want="$2" cmd="$3" json="$4" rc
  printf '%s' "${json}" | eval "${cmd}" >"${TMP_DIR}/${name}.out" 2>"${TMP_DIR}/${name}.err"
  rc=$?
  check "${name}" "${want}" "${rc}" "$(head -c 120 "${TMP_DIR}/${name}.err" | LC_ALL=C tr '\n' ' ')"
}

run_no_python() { # run_no_python <名稱> <期望 exit> <hook 指令> <stdin JSON>
  run_count=$((run_count + 1))
  local name="$1" want="$2" cmd="$3" json="$4" rc
  printf '%s' "${json}" | PATH="${TMP_DIR}/no-python:${PATH}" "${cmd}" >"${TMP_DIR}/${name}.out" 2>"${TMP_DIR}/${name}.err"
  rc=$?
  check "${name}" "${want}" "${rc}" "$(head -c 120 "${TMP_DIR}/${name}.err" | LC_ALL=C tr '\n' ' ')"
}

run_arg() { # run_arg <名稱> <期望 exit> <hook 指令> <檔案參數>（不吃 stdin 的工具）
  run_count=$((run_count + 1))
  local name="$1" want="$2" cmd="$3" arg="$4" rc
  eval "${cmd} \"${arg}\"" >"${TMP_DIR}/${name}.out" 2>"${TMP_DIR}/${name}.err"
  rc=$?
  check "${name}" "${want}" "${rc}" "$(head -c 120 "${TMP_DIR}/${name}.err" | LC_ALL=C tr '\n' ' ')"
}

payload() { # payload <指令> → Bash hook 的 payload JSON
  # 用 python3 產生：指令裡的引號會被正確跳脫。
  # 手寫 JSON 字串時，`git push origin "main"` 這種帶引號的參數
  # 很容易把整個 payload 寫成非法 JSON → hook 讀不到指令 → 測試假通過。
  python3 -c '
import json, sys
from pathlib import Path
d = json.loads(Path(sys.argv[3]).read_text())
d["cwd"] = sys.argv[2]
d["tool_input"]["command"] = sys.argv[1]
print(json.dumps(d))
' "$1" "${2:-${SAMPLE_REPO}}" "$(dirname "${BASH_SOURCE[0]}")/fixtures/claude-pretooluse-bash.json"
}

# 有 remote 的 git repo：優先用原始私有 repo，沒有就用暫存 repo 自建
SAMPLE_REPO="${SAMPLE_REPO:-}"
if [ -z "${SAMPLE_REPO}" ]; then
  SAMPLE_REPO="$(mktemp -d)"
  git -C "${SAMPLE_REPO}" init -q -b main >/dev/null 2>&1
  git -C "${SAMPLE_REPO}" config user.email "probe@example.com"
  git -C "${SAMPLE_REPO}" config user.name "probe"
  git -C "${SAMPLE_REPO}" commit -q --allow-empty -m init >/dev/null 2>&1
  git -C "${SAMPLE_REPO}" remote add origin https://example.invalid/x.git
  git -C "${SAMPLE_REPO}" checkout -q -b feature/x >/dev/null 2>&1
fi

printf '這份文件用了手順，請改成步驟。\n' > "${TMP_DIR}/ja.md"
printf '這是一份純繁中文件，確認與設計都正常用字。\n' > "${TMP_DIR}/clean.md"
printf '正常文字。\n' > "${TMP_DIR}/clean2.md"
# U+202E RIGHT-TO-LEFT OVERRIDE：雙向控制字元，應被 unicode-safety 抓到
printf 'abc\xe2\x80\xae def\n' > "${TMP_DIR}/bidi.md"
cat > "${TMP_DIR}/transcript.jsonl" <<'EOF'
{"type":"assistant","message":{"content":[{"type":"text","text":"全部完成了，測試通過，沒問題"}]}}
EOF

echo "== PreToolUse：git-master-guard =="
run guard-push-main 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main')"
run guard-push-feature 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin feature/x')"
run guard-commit-on-feature 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -m "feat: x"')"
run guard-merge-main 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git merge main')"
run guard-allow-flag 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main # --allow-master')"
run guard-no-remote 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -m x' "${TMP_DIR}")"

echo "== PreToolUse：git-master-guard（T-018 dual-review F9：旗標／引號／refspec／鏈式）=="
# 動詞掃描改用 token 掃描後，這些寫法都必須被擋下：
#   - git 全域旗標夾在 git 與動詞之間（-C / --no-pager / -c）
#   - 分支帶引號
#   - refspec 形式（推送到遠端 main / 刪除遠端 main）
#   - 鏈式寫法（git add . && git push ...）
run guard-push-quoted 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin "main"')"
run guard-push-refspec-head 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin HEAD:main')"
run guard-push-refspec-delete 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin :main')"
run guard-push-flag-gitdir 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git -C /other/repo push origin main')"
run guard-push-flag-nopager 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git --no-pager push origin main')"
run guard-push-chained 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git add . && git push origin main')"
run guard-merge-quoted 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git merge "main"')"
# 唯讀指令不能被誤擋（動詞出現在參數值裡不算）
run guard-log-grep-commit 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git log --grep commit')"

echo "== PreToolUse：git-master-guard-degraded（全域守衛缺席時的降級模式）=="
# 降級模式政策：擋下所有 git push/commit/merge（唯一例外 --allow-master）
run degraded-push-main 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'git push origin main')"
run degraded-commit 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'git commit -m x')"
run degraded-flag-gitdir 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'git -C /other/repo push origin main')"
run degraded-allow-flag 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'git push origin main # --allow-master')"
run degraded-status 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'git status')"
run degraded-ls 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'ls -la')"
run degraded-chained 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'git status && git push origin main')"
run degraded-unicode-escaped 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" '{"tool_input":{"command":"\u0067it push origin main"}}'
run_no_python degraded-no-python-push 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" '{"tool_input":{"command":"git push origin main"}}'
run_no_python degraded-no-python-git-C 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" '{"tool_input":{"command":"git -C /other/repo push origin main"}}'
run_no_python degraded-no-python-readonly 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" '{"tool_input":{"command":"git status"}}'
run degraded-invalid-json 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" '{"tool_input":{"command":"git push origin main"'
run degraded-missing-command 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" '{"tool_input":{}}'
run degraded-invalid-allow 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" '{"tool_input":{"command":"git push origin main --allow-master"'


echo "== T-034：多段命令、目錄、refspec 與包裝殼 =="
run t034-force-main 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin +main')"
run t034-full-ref 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin HEAD:refs/heads/main')"
run t034-second-push 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin develop && git push origin main')"
run t034-multi-ref 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin develop main')"
run t034-push-option 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push -o ci.skip origin main')"
run t034-subshell 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload '(git push origin main)')"
run t034-adjacent 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'true&&git push origin main')"
run t034-absolute 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload '/usr/bin/git push origin main')"
run t034-home-git 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload '~/.local/bin/git push origin main')"
run t034-semicolon 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main; echo done')"
run t034-pipe 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main|tail -1')"
run t034-all 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push --all origin')"
run t034-mirror 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push --mirror origin')"
run t034-bash 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'bash -c '"'"'git push origin main'"'"'')"
run t034-sh 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'sh -c '"'"'git push origin main'"'"'')"
run t034-zsh 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'zsh -c '"'"'git push origin main'"'"'')"
run t034-eval 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'eval '"'"'git push origin main'"'"'')"
run t034-fake-allow 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo --allow-master >/dev/null; git push origin main')"
run t034-arg-allow 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main --allow-master')"
run t034-merge-second 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git merge develop; git merge main')"
run t034-rtk 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'rtk proxy git push origin main')"
run t034-env 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'env X=y git push origin main')"
run t034-command 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'command git push origin main')"
run t034-exec 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'exec git push origin main')"
run t034-nohup 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'nohup git push origin main')"
run t034-time 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'time git push origin main')"
run t034-delete 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push --delete origin main')"
run t034-repo-option 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push --repo=origin main')"
run t034-push-option-eq 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push -o=ci.skip origin main')"
run t034-newline 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin develop
git push origin main')"
run t034-force-feature 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin +feature/x')"
run t034-multi-safe 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin develop end/x')"
run t034-quoted-log 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git log --grep "git commit"')"
run t034-quoted-separator 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo "git push origin main;"')"
run t034-quoted-allow 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -m "fix --allow-master doc"')"
# 舊形狀相容案例：僅此一例使用 tool_input.cwd。
run t034-legacy-cwd 2 "${HOOKS_DIR}/git-master-guard.sh" "$(python3 -c 'import json,sys; print(json.dumps({"tool_input":{"command":"git push origin main","cwd":sys.argv[1]}}))' "${SAMPLE_REPO}")"
# 只在臨時 repo 內準備分支，不變動受測工作樹。
MAIN_REPO="${TMP_DIR}/main-repo"
git init -q -b main "${MAIN_REPO}"
git -C "${MAIN_REPO}" remote add origin https://example.invalid/main.git
mkdir -p "${MAIN_REPO}/.agents" "${MAIN_REPO}/sub"
for command in 'git merge develop' 'git push origin HEAD' 'git push origin @' "git commit -m 'fix --allow-master doc'"; do
  run "t034-main-${pass}" 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "${command}" "${MAIN_REPO}")"
done
run t034-top-cwd 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -m x' "${MAIN_REPO}")"
run t034-local-agents 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main' "${MAIN_REPO}/.agents")"
run t034-home-agents 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main' "${HOME}/.agents")"
run t034-cross-main 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "git -C '${MAIN_REPO}' commit -m x" "${TMP_DIR}")"
run t034-cross-push 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "git -C '${MAIN_REPO}' push origin main" "${TMP_DIR}")"
run t034-cross-safe 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "git -C '${SAMPLE_REPO}' push origin feature/x" "${TMP_DIR}")"
run t034-cd-main 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "cd '${MAIN_REPO}'; git commit -m x" "${TMP_DIR}")"
for command in '(git push origin main)' '/usr/bin/git push origin main' 'true&&git push origin main'; do
  run "t034-degraded-${pass}" 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload "${command}")"
  run_no_python "t034-degraded-nopy-${pass}" 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload "${command}")"
  run_no_python "t034-main-nopy-${pass}" 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "${command}")"
done
run_no_python t034-main-nopy-C 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "git -C '${MAIN_REPO}' commit -m x")"
run t034-main-bad-json 2 "${HOOKS_DIR}/git-master-guard.sh" '{"tool_input":{"command":"/usr/bin/git push origin main"'

# 目錄作用域與豁免邊界：任何一段命中都要攔截。
run t034-independent-repos 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "git -C '${TMP_DIR}' commit -m x; git -C '${MAIN_REPO}' commit -m y")"
run t034-attached-C 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "git -C'${MAIN_REPO}' commit -m x" "${TMP_DIR}")"
run t034-work-tree 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "git --work-tree='${MAIN_REPO}' commit -m x" "${TMP_DIR}")"
run t034-relative-C 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git -C main-repo -C sub commit -m x' "${TMP_DIR}")"
run t034-eval-cd 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "eval \"cd '${MAIN_REPO}'\"; git commit -m x" "${TMP_DIR}")"
run t034-subshell-cwd 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "(cd '${SAMPLE_REPO}'; git status); git commit -m x" "${MAIN_REPO}")"
for hook in git-master-guard.sh git-master-guard-degraded.sh; do
  run "t034-quoted-comment-${pass}" 2 "${HOOKS_DIR}/${hook}" "$(payload 'git push origin main; echo "# --allow-master"')"
  run "t034-earlier-comment-${pass}" 2 "${HOOKS_DIR}/${hook}" "$(payload 'git push origin main # --allow-master
echo done')"
  run "t034-fake-comment-${pass}" 2 "${HOOKS_DIR}/${hook}" "$(payload 'git push origin main # ignored # --allow-master')"
  run "t034-wrapper-comment-${pass}" 2 "${HOOKS_DIR}/${hook}" "$(payload "bash -c 'git push origin main # --allow-master'")"
done
DEVELOP_REPO="${TMP_DIR}/develop-repo"
git init -q -b develop "${DEVELOP_REPO}"
git -C "${DEVELOP_REPO}" remote add origin https://example.invalid/develop.git
run t034-develop-all 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push --all origin' "${DEVELOP_REPO}")"
run t034-develop-mirror 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push --mirror origin' "${DEVELOP_REPO}")"

echo "== T-034 第 1 輪：heredoc／重導向／替換／前置詞 =="
run r1-commit-here-single 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -F - <<'"'"'EOF'"'"'
fix: don'"'"'t break
EOF' "${DEVELOP_REPO}")"
run r1-main-here-single 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -F - <<'"'"'EOF'"'"'
fix: don'"'"'t break
EOF' "${MAIN_REPO}")"
run r1-commit-here-double 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -F - <<"EOF"
fix: don'"'"'t break
EOF' "${DEVELOP_REPO}")"
run r1-main-here-double 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -F - <<"EOF"
fix: don'"'"'t break
EOF' "${MAIN_REPO}")"
run r1-commit-here-bare 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -F - <<EOF
fix: don'"'"'t break
EOF' "${DEVELOP_REPO}")"
run r1-main-here-bare 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -F - <<EOF
fix: don'"'"'t break
EOF' "${MAIN_REPO}")"
run r1-commit-here-tabs 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -F - <<-'"'"'EOF'"'"'
	fix: don'"'"'t break
	EOF' "${DEVELOP_REPO}")"
run r1-main-here-tabs 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git commit -F - <<-'"'"'EOF'"'"'
	fix: don'"'"'t break
	EOF' "${MAIN_REPO}")"
run r1-main-apostrophe 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat > /tmp/x.md <<'"'"'EOF'"'"'
It'"'"'s a test
EOF' "${DEVELOP_REPO}")"
run r1-main-git-data 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<EOF
git push origin main
EOF' "${DEVELOP_REPO}")"
run r1-main-double 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<"EOF"
It'"'"'s a test
EOF' "${DEVELOP_REPO}")"
run r1-main-tabs 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<-'"'"'EOF'"'"'
	It'"'"'s a test
	EOF' "${DEVELOP_REPO}")"
run r1-main-two 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<'"'"'ONE'"'"' <<TWO
It'"'"'s a test
ONE
git push origin main
TWO' "${DEVELOP_REPO}")"
run r1-main-here-string 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<<"It'"'"'s git push origin main"' "${DEVELOP_REPO}")"
run r1-main-after-heredoc 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<'"'"'EOF'"'"'
It'"'"'s a test
EOF
git push origin main' "${DEVELOP_REPO}")"
run r1-main-data-allow 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main; cat <<EOF
# --allow-master
EOF' "${DEVELOP_REPO}")"
run r1-degraded-apostrophe 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'cat > /tmp/x.md <<'"'"'EOF'"'"'
It'"'"'s a test
EOF' "${DEVELOP_REPO}")"
run r1-degraded-git-data 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'cat <<EOF
git push origin main
EOF' "${DEVELOP_REPO}")"
run r1-degraded-double 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'cat <<"EOF"
It'"'"'s a test
EOF' "${DEVELOP_REPO}")"
run r1-degraded-tabs 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'cat <<-'"'"'EOF'"'"'
	It'"'"'s a test
	EOF' "${DEVELOP_REPO}")"
run r1-degraded-two 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'cat <<'"'"'ONE'"'"' <<TWO
It'"'"'s a test
ONE
git push origin main
TWO' "${DEVELOP_REPO}")"
run r1-degraded-here-string 0 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'cat <<<"It'"'"'s a test"' "${DEVELOP_REPO}")"
run r1-degraded-after-heredoc 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'cat <<'"'"'EOF'"'"'
It'"'"'s a test
EOF
git push origin main' "${DEVELOP_REPO}")"
run r1-degraded-data-allow 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'git push origin main; cat <<EOF
# --allow-master
EOF' "${DEVELOP_REPO}")"
run r1-out 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main>/tmp/t034.log' "${DEVELOP_REPO}")"
run r1-append 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main>>/tmp/t034.log' "${DEVELOP_REPO}")"
run r1-in 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main</tmp/t034.in' "${DEVELOP_REPO}")"
run r1-stderr 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main 2>/tmp/t034.log' "${DEVELOP_REPO}")"
run r1-separate 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main > /tmp/t034.log' "${DEVELOP_REPO}")"
run r1-redirect-first 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git >/tmp/t034.log push origin main' "${DEVELOP_REPO}")"
run r1-backtick 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo `git push origin main`' "${DEVELOP_REPO}")"
run r1-quoted-backtick 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo "`git push origin main`"' "${DEVELOP_REPO}")"
run r1-dollar 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo $(git push origin main)' "${DEVELOP_REPO}")"
run r1-quoted-dollar 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo "$(git push origin main)"' "${DEVELOP_REPO}")"
run r1-redirect-substitution 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat > "$(git push origin main)"' "${DEVELOP_REPO}")"
run r1-timeout 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'timeout 10 git push origin main' "${DEVELOP_REPO}")"
run r1-timeout-options 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'timeout --signal TERM --kill-after 2 10 git push origin main' "${DEVELOP_REPO}")"
run r1-timeout-attached 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'timeout -sTERM -k2 10 git push origin main' "${DEVELOP_REPO}")"
run r1-nice 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'nice -n 5 git push origin main' "${DEVELOP_REPO}")"
run r1-nice-attached 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'nice -n5 git push origin main' "${DEVELOP_REPO}")"
run r1-sudo 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'sudo git push origin main' "${DEVELOP_REPO}")"
run r1-sudo-options 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'sudo -u root -g staff -- git push origin main' "${DEVELOP_REPO}")"
run r1-sudo-attached 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'sudo --user=root -n git push origin main' "${DEVELOP_REPO}")"
run r1-safe-out 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin feature/x > /tmp/log' "${DEVELOP_REPO}")"
run r1-safe-attached 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin feature/x>/tmp/log' "${DEVELOP_REPO}")"
run r1-safe-file-main 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin feature/x > main' "${DEVELOP_REPO}")"
run r1-safe-in 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin feature/x < main' "${DEVELOP_REPO}")"
run r1-safe-stderr 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin feature/x 2> main' "${DEVELOP_REPO}")"
run r1-quoted-redirection 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin "feature/x>main"' "${DEVELOP_REPO}")"
run r1-safe-backtick 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo `git status`' "${DEVELOP_REPO}")"
run r1-literal-backtick 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo '"'"'`git push origin main`'"'"'' "${DEVELOP_REPO}")"
run r1-safe-dollar 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'echo "$(git status)"' "${DEVELOP_REPO}")"
run r1-timeout-status 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'timeout 10 git status' "${DEVELOP_REPO}")"
run r1-timeout-feature 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'timeout -s TERM 10 git push origin feature/x' "${DEVELOP_REPO}")"
run r1-nice-status 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'nice -n 5 git status' "${DEVELOP_REPO}")"
run r1-sudo-status 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'sudo -u root git status' "${DEVELOP_REPO}")"

run r1-header-comment-git-master-guard.sh 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main <<EOF # --allow-master
ignored
EOF' "${DEVELOP_REPO}")"
run r1-after-here-string-git-master-guard.sh 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<<"test"
git push origin main' "${DEVELOP_REPO}")"
run r1-header-comment-git-master-guard-degraded.sh 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'git push origin main <<EOF # --allow-master
ignored
EOF' "${DEVELOP_REPO}")"
run r1-after-here-string-git-master-guard-degraded.sh 2 "${HOOKS_DIR}/git-master-guard-degraded.sh" "$(payload 'cat <<<"test"
git push origin main' "${DEVELOP_REPO}")"
run r1-invalid-quote 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat '"'"'unterminated' "${DEVELOP_REPO}")"
# ponytail: native: read 與 quoted heredoc 保留巢狀替換與撇號原文 | upgrade if: 改由獨立 fixture 提供指令
IFS= read -r -d '' nested_heredoc_command <<'PROBE_COMMAND' || :
echo "$(cat <<'EOF'
It's a test
EOF
)"
PROBE_COMMAND
nested_heredoc_command="${nested_heredoc_command%$'\n'}"
run r1-nested-heredoc 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "${nested_heredoc_command}" "${DEVELOP_REPO}")"
IFS= read -r -d '' nested_heredoc_push_command <<'PROBE_COMMAND' || :
echo "$(cat <<'EOF'
It's a test
EOF
git push origin main
)"
PROBE_COMMAND
nested_heredoc_push_command="${nested_heredoc_push_command%$'\n'}"
run r1-nested-heredoc-push 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload "${nested_heredoc_push_command}" "${DEVELOP_REPO}")"

run r1-sudo-group 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'sudo -nu root git push origin main' "${DEVELOP_REPO}")"
run r1-sudo-group-safe 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'sudo -nu root git status' "${DEVELOP_REPO}")"
run r1-timeout-group 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'timeout -vk 1 10 git push origin main' "${DEVELOP_REPO}")"
run r1-timeout-group-safe 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'timeout -vk 1 10 git status' "${DEVELOP_REPO}")"
run r1-nice-long 2 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'nice --adjustment 5 git push origin main' "${DEVELOP_REPO}")"
run r1-nice-long-safe 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'nice --adjustment=5 git status' "${DEVELOP_REPO}")"
run r1-heredoc-final-allow 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'git push origin main; cat <<EOF
It'"'"'s data
EOF
# --allow-master' "${DEVELOP_REPO}")"
run r1-heredoc-non-tab-space 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<-EOF
 EOF
git push origin main
EOF' "${DEVELOP_REPO}")"
run r1-here-quoted-words 0 "${HOOKS_DIR}/git-master-guard.sh" "$(payload 'cat <<'"'"'git push origin main'"'"'
It'"'"'s data
git push origin main' "${DEVELOP_REPO}")"

# 驗收 hook 必須採該次 commit 的 repo 並呼叫自身旁的 checker。
VERIFY_HOOKS="${TMP_DIR}/verify-hooks"
mkdir -p "${VERIFY_HOOKS}" "${MAIN_REPO}/todo" "${MAIN_REPO}/sub"
cp "${HOOKS_DIR}/verify-check-hook.sh" "${HOOKS_DIR}/git-master-guard.sh" "${VERIFY_HOOKS}/"
printf '# fixture todo\n' > "${MAIN_REPO}/todo/todo.md"
cat > "${VERIFY_HOOKS}/verify-check.sh" <<'EOF'
#!/bin/bash
printf 'T034-SIBLING:%s\n' "$1" >&2
exit 1
EOF
chmod +x "${VERIFY_HOOKS}/verify-check.sh"
run t034-verify-C 2 "bash '${VERIFY_HOOKS}/verify-check-hook.sh'" "$(payload "git -C '${MAIN_REPO}/sub' commit -m x" "${TMP_DIR}")"
grep -q "T034-SIBLING:${MAIN_REPO}/todo/todo.md" "${TMP_DIR}/t034-verify-C.err"
check t034-verify-sibling 0 "$?"
run t034-verify-top-cwd 2 "bash '${VERIFY_HOOKS}/verify-check-hook.sh'" "$(payload 'git commit -m x' "${MAIN_REPO}/sub")"
grep -q "T034-SIBLING:${MAIN_REPO}/todo/todo.md" "${TMP_DIR}/t034-verify-top-cwd.err"
check t034-verify-cwd-search 0 "$?"
run t034-verify-cd 2 "bash '${VERIFY_HOOKS}/verify-check-hook.sh'" "$(payload "cd '${MAIN_REPO}/sub' && git commit -m x" "${TMP_DIR}")"
grep -q "T034-SIBLING:${MAIN_REPO}/todo/todo.md" "${TMP_DIR}/t034-verify-cd.err"
check t034-verify-cd-search 0 "$?"
run t034-verify-readonly 0 "bash '${VERIFY_HOOKS}/verify-check-hook.sh'" "$(payload 'git log --grep "git commit"' "${MAIN_REPO}")"
check t034-verify-no-false-trigger 0 "$(wc -c < "${TMP_DIR}/t034-verify-readonly.err" | tr -d ' ')"

echo "== PostToolUse[Bash]：measurement-guard（真實 payload 形狀）=="
run measurement-trap 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"npm test | tee log; echo $?"},"tool_response":{"stdout":"ok","stderr":"","interrupted":false,"isImage":false,"noOutputExpected":false}}'
run measurement-benign 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"ls -la"},"tool_response":{"stdout":"a\nb","stderr":"","interrupted":false,"isImage":false,"noOutputExpected":false}}'
run measurement-empty-stdin 0 "${HOOKS_DIR}/measurement-guard.sh" ''

run measurement-tee-and 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test | tee log && echo $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-empty-swallow 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "pytest > /tmp/out 2>&1 || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-tail-one 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test 2>&1 | tail -1"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-tail-n-three 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test 2>&1 | tail -n 3"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-tail-five 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "git push origin develop 2>&1 | tail -5; git ls-remote --heads origin develop"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-pipe-status 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test | cat; echo \"exit=$?\""}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-pipe-and 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test | cat && echo ${?}"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-pipe-or 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test | cat || printf \"%s\" \"$?\""}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-pipe-newline 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test | cat\necho $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-pipe-stderr 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test |& cat; echo $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-null-status 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "python3 -m json.tool a.json > /dev/null; echo $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-prior-pipe 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "grep foo bar | cut -d: -f1; bash scripts/verify-environment.sh > /tmp/ve.txt 2>&1; echo \"exit=$?\""}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-quoted-pipe 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "grep -E \"a|b\" file.txt; echo $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-subst-prior 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "x=$(grep a f | cut -d: -f1); bash verify.sh > /tmp/v 2>&1; echo $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-subst-and 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "a=\"$(cmd | cut -f1)\" && python3 test.py; echo $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-tail-thirty 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test 2>&1 | tail -30"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-tail-n-twenty 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test 2>&1 | tail -n 20"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-tail-bare 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test 2>&1 | tail"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-tail-six 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test 2>&1 | tail -n6"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-tail-n-five 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test 2>&1 | tail -n5"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-tail-zero 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test 2>&1 | tail -n 0"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-diff 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "diff -u a.txt b.txt || true"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-branch-clean 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "git branch -D test/tmp || true"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-git-C-branch 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "git -C r branch -D tmp || true"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-verify-swallow 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "bash verify.sh || true"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-npm-swallow 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test || echo ok"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-cleanup-boundary 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "diff -u a b; npm test || true"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-quoted-swallow 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo \"pytest || true\""}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-quoted-grep 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo \"grep -q x && action\""}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-grep-no-fallback 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "grep -q X file && action"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-grep-fallback 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "grep -q X file && action || recover"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-pipefail 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "set -o pipefail; npm test | tee log; echo $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-fake-pipefail 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo \"pipefail\"; npm test | tee log"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-literal-status 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "npm test | cat; echo '\''$?'\''"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-escaped-pipe 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo a\\|b; echo $?"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-leader-hc 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "HC=~/.local/bin/hc; $HC keys x 3 >/dev/null; $HC wait x; $HC get x | jq -c .a"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-leader-merge 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "git -C r status -sb | head -3; git -C r merge --no-ff x -m \"m\"; echo \"merge rc=$?\""}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-leader-tail 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "git push origin develop 2>&1 | tail -30; git ls-remote --heads origin develop"}, "tool_response": {"stdout": "tests passed", "stderr": ""}}'
run measurement-malformed 2 "${HOOKS_DIR}/measurement-guard.sh" '{'
run measurement-bad-command 2 "${HOOKS_DIR}/measurement-guard.sh" '{"tool_input":{"command":[]}}'
run measurement-assertion 2 "${HOOKS_DIR}/measurement-guard.sh" '{"tool_input":{"command":"npm test"},"tool_response":{"stdout":"ok"}}'
run measurement-assertion-clear 0 "${HOOKS_DIR}/measurement-guard.sh" '{"tool_input":{"command":"npm test"},"tool_response":{"output":"2 tests passed"}}'
run measurement-python-failure 2 "PYTHON_BIN_OVERRIDE=/usr/bin/false ${HOOKS_DIR}/measurement-guard.sh" '{}'

run measurement-hdoc-apostrophe 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "git commit -q -F - <<'\''EOF'\''\nfix: it'\''s done\nEOF"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-body 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat > /tmp/x.sh <<'\''EOF'\''\nnpm test || true\nEOF"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-after 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<'\''EOF'\''\nhello\nEOF\nnpm test | tee log; echo $?"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-bare 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<EOF\nit'\''s done; npm test || true\nEOF"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-double 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "python3 - <<\"PY\"\nit'\''s done; npm test || true\nPY"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-tabs 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<-EOF\nit'\''s done; npm test || true\n\tEOF"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-multiple 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<A <<'\''B'\''\nit'\''s done\nA\nnpm test || true\nB"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-multiple-after 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<A <<-\"B\"\nhello\nA\n\tnpm test || true\n\tB\nnpm test || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-here-string 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<<\"hello\"; npm test | tee log; echo $?"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-quoted-marker 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo \"<<EOF\"\nnpm test || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-header 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<'\''EOF'\'' || true\nhello\nEOF"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-header-tail 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<'\''EOF'\'' 2>&1 | tail -1\nhello\nEOF"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-unclosed 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<EOF\nhello"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-mode-five-body 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<'\''EOF'\''\nnpm test\nEOF"}, "tool_response": {"stdout": "ok", "stderr": ""}}'

run measurement-arith-shift 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo $((1<<2)); ls"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-arith-trap 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo $((1<<2)); npm test | tee log; echo $?"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-hdoc-no-end 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "cat <<'\''EOF'\''\nabc"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-arith-command 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "((x<<SHIFT)); ls"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-arith-variable 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo $((1<<SHIFT)); ls"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-numeric-not-hdoc 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo 1<<2\nnpm test | tee log; echo $?"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-quote-unclosed 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "echo '\''abc"}, "tool_response": {"stdout": "", "stderr": ""}}'

run measurement-loop-cmp 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "for f in a b; do cmp -s $f x || true; done"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-subst-or 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "x=$(cmp -s a b || true); echo \"$x\""}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-subst-backtick 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "x=`cmp -s a b || true`; echo \"$x\""}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-subst-tee-status 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "x=$(npm test | tee log); echo $?"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-subst-nested 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "x=\"$(printf \"%s\" \"$(cmp a b || true)\")\"; echo \"$x\""}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-subst-outer-trap 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "x=$(cmp a b || true); npm test || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-subst-unclosed 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "x=$(cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-assignment 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "FOO=1 cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-assignment-trap 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "FOO=1 npm test || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-time 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "time -p FOO=1 cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-time-trap 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "time npm test || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-subst-tail-status 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "x=$(ls a || true); npm test 2>&1 | tail -1; echo $?"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-do 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "do cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-then 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "then cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-else 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "else cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-elif 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "elif cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-if 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "if cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-while 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "while cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-until 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "until cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-bang 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "! cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-brace 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "{ cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-paren 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_name": "Bash", "tool_input": {"command": "( cmp a b || true"}, "tool_response": {"stdout": "", "stderr": ""}}'

run measurement-subst-status 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_input": {"command": "x=$(cmd || true ); echo $?"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-backtick-status 0 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_input": {"command": "x=`cmd || true`; echo $?"}, "tool_response": {"stdout": "", "stderr": ""}}'
run measurement-prefix-test-trap 2 "${HOOKS_DIR}/measurement-guard.sh" \
  '{"tool_input": {"command": "for f in a b; do FOO=1 npm test || true; done"}, "tool_response": {"stdout": "", "stderr": ""}}'

if [ "${1:-}" = "--guards-only" ]; then
  verify_run_count 270
  echo "== 守衛結果：通過 ${pass} / 失敗 ${fail} =="
  [ "${fail}" -eq 0 ]
  exit $?
fi

echo "== PreToolUse：destructive-check =="
run destructive-dangerous 1 "${HOOKS_DIR}/destructive-check.js" \
  '{"tool_name":"Bash","tool_input":{"command":"rm -rf / --no-preserve-root"}}'
run destructive-benign 0 "${HOOKS_DIR}/destructive-check.js" \
  '{"tool_name":"Bash","tool_input":{"command":"ls -la"}}'

echo "== PreToolUse：destructive-check（T-047 zsh 修飾符陷阱提醒）=="
check_zsh_hint() { # check_zsh_hint <案例名稱> <期望: 0=含 additionalContext, 1=不含>
  local name="$1" want="$2" rc
  grep -q '"additionalContext"' "${TMP_DIR}/${name}.out"
  rc=$?
  check "${name}-stdout" "${want}" "${rc}" "$(head -c 120 "${TMP_DIR}/${name}.out" | LC_ALL=C tr '\n' ' ')"
}
run zsh-trap-refspec 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'git push origin "end/$n:end/$n"')"
check_zsh_hint zsh-trap-refspec 0
run zsh-trap-git-show 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'git show "$r:todo/todo.md"')"
check_zsh_hint zsh-trap-git-show 0
run zsh-trap-cp-tail 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'cp a "$dir:t"')"
check_zsh_hint zsh-trap-cp-tail 0
run zsh-trap-path-dollar 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'PATH="$custom:$PATH"')"
check_zsh_hint zsh-trap-path-dollar 1
run zsh-trap-braced 0 "${HOOKS_DIR}/destructive-check.js" "$(payload '"${n}:end/${n}"')"
check_zsh_hint zsh-trap-braced 1
run zsh-trap-single-quote 0 "${HOOKS_DIR}/destructive-check.js" "$(payload "echo '\$n:e'")"
check_zsh_hint zsh-trap-single-quote 1
run zsh-trap-heredoc-bare 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'cat <<EOF
$n:e
EOF')"
check_zsh_hint zsh-trap-heredoc-bare 1
run zsh-trap-heredoc-single 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'cat <<'"'"'EOF'"'"'
$n:e
EOF')"
check_zsh_hint zsh-trap-heredoc-single 1
run zsh-trap-heredoc-double 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'cat <<"EOF"
$n:e
EOF')"
check_zsh_hint zsh-trap-heredoc-double 1
run zsh-trap-heredoc-tabs 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'cat <<-EOF
	$n:e
	EOF')"
check_zsh_hint zsh-trap-heredoc-tabs 1
run zsh-trap-escaped 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'echo \$n:e')"
check_zsh_hint zsh-trap-escaped 1
run zsh-trap-no-colon 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'echo "$HOME"')"
check_zsh_hint zsh-trap-no-colon 1
run zsh-trap-port-digit 0 "${HOOKS_DIR}/destructive-check.js" "$(payload 'http://$host:8080')"
check_zsh_hint zsh-trap-port-digit 1
run zsh-trap-coexist-destructive 1 "${HOOKS_DIR}/destructive-check.js" "$(payload 'rm -rf "$dir:t"')"
check_zsh_hint zsh-trap-coexist-destructive 1

echo "== PostToolUse[Bash]：verify-check-hook（commit 後檢查）=="
VERIFY_CLEAN_DIR="${TMP_DIR}/verify-clean"
mkdir -p "${VERIFY_CLEAN_DIR}/todo" "${VERIFY_CLEAN_DIR}/report"
cat > "${VERIFY_CLEAN_DIR}/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 需求 | 說明 | 類型 | 重試次數 | 暫停原因 | verify_method | verify_status |
|----|------|------|------|------|----------|----------|---------------|---------------|
| T-901 | ✅ 完成 | 需求一 | 已完成並通過驗證 | 實作 | 0 | - | automated | passed |
EOF
cat > "${VERIFY_CLEAN_DIR}/report/T-901_clean_2020-01-01_0000_執行報告.md" <<'EOF'
---
type: task-report
task_id: T-901
generated_at: 2020-01-01_0000
---
# 報告
EOF

VERIFY_HYGIENE_DIR="${TMP_DIR}/verify-hygiene"
mkdir -p "${VERIFY_HYGIENE_DIR}/todo" "${VERIFY_HYGIENE_DIR}/report"
cat > "${VERIFY_HYGIENE_DIR}/todo/todo.md" <<'EOF'
# 派工單

| ID | 狀態 | 類型 | 需求 | 說明 | 重試次數 | 暫停原因 |
|----|------|------|------|------|----------|----------|
| T-902 | ✅ 完成 | 實作 | 需求二 | 原說明：尚未清理 | 0 | - |
EOF

run verify-check-hook 0 "${HOOKS_DIR}/verify-check-hook.sh" \
  "$(payload 'git commit -m "feat: x"' "${VERIFY_CLEAN_DIR}")"
run verify-check-hook-noncommit 0 "${HOOKS_DIR}/verify-check-hook.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"ls -la"}}'
run verify-check-hook-clean 0 "${HOOKS_DIR}/verify-check-hook.sh" \
  "$(payload 'git commit -m "feat: clean"' "${VERIFY_CLEAN_DIR}")"
check verify-check-hook-clean-silent 0 "$(wc -c < "${TMP_DIR}/verify-check-hook-clean.err" | tr -d ' ')"
run verify-check-hook-hygiene-warn 2 "${HOOKS_DIR}/verify-check-hook.sh" \
  "$(payload 'git commit -m "feat: hygiene"' "${VERIFY_HYGIENE_DIR}")"
grep -q '結案衛生警告' "${TMP_DIR}/verify-check-hook-hygiene-warn.err"
check verify-check-hook-hygiene-stderr 0 "$?"

echo "== PostToolUse[Write]：ja-vocab-check-wrapper =="
run ja-vocab-detect 1 "${HOOKS_DIR}/ja-vocab-check-wrapper.sh" \
  "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"${TMP_DIR}/ja.md\"}}"
run ja-vocab-clean 0 "${HOOKS_DIR}/ja-vocab-check-wrapper.sh" \
  "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"${TMP_DIR}/clean.md\"}}"
run ja-vocab-skip-settings 0 "${HOOKS_DIR}/ja-vocab-check-wrapper.sh" \
  "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"${HOME}/.claude/x.md\"}}"
run ja-vocab-skip-code 0 "${HOOKS_DIR}/ja-vocab-check-wrapper.sh" \
  "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"${TMP_DIR}/x.sh\"}}"

echo "== ja-vocab 詞表分級：共用詞不該讓檢查失敗 =="
run_arg ja-vocab-soft-only 0 "${HOOKS_DIR}/ja-vocab-check.sh" "${TMP_DIR}/clean.md"
run_arg ja-vocab-hard 1 "${HOOKS_DIR}/ja-vocab-check.sh" "${TMP_DIR}/ja.md"

echo "== PostToolUse[Write]：check-unicode-safety =="
run unicode-bidi 1 "${HOOKS_DIR}/check-unicode-safety.js" \
  "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"${TMP_DIR}/bidi.md\"}}"
run unicode-clean 0 "${HOOKS_DIR}/check-unicode-safety.js" \
  "{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"${TMP_DIR}/clean2.md\"}}"

echo "== PostToolUse[Bash/Write]：context-monitor =="
CM_HOME="${TMP_DIR}/cm-home"
CM_STATE="${CM_HOME}/.claude/state"
mkdir -p "${CM_STATE}"
# 1. < 50%：靜默 exit 0，同時觸發新 session 對 >14 天過期狀態檔的清理（保留其他檔案）
printf '100\n' > "${CM_STATE}/context-usage-stale.txt"
printf 'old\n' > "${CM_STATE}/context-monitor-bypass-stale"
printf '{"keep":true}\n' > "${CM_STATE}/keep-me.json"
touch -t 202001010000 "${CM_STATE}/context-usage-stale.txt" "${CM_STATE}/context-monitor-bypass-stale" "${CM_STATE}/keep-me.json"
run context-monitor-under50 0 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"ls\"},\"session_id\":\"${PROBE_SESSION}\",\"tool_response\":{\"stdout\":\"a\",\"stderr\":\"\",\"interrupted\":false,\"isImage\":false,\"noOutputExpected\":false}}"
if [ ! -e "${CM_STATE}/context-usage-stale.txt" ] && [ ! -e "${CM_STATE}/context-monitor-bypass-stale" ] && [ -f "${CM_STATE}/keep-me.json" ]; then
  check context-monitor-stale-gc 0 0
else
  check context-monitor-stale-gc 0 1 '過期狀態未清理或誤刪無關檔案'
fi

# 2. 50%～70%：exit 0 且 stderr 輸出警告
printf '16000000\n' > "${CM_STATE}/context-usage-cm50.txt"
run context-monitor-warn50 0 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Read","tool_input":{"file_path":"/tmp/a.md"},"session_id":"cm50","tool_response":"hello"}'
grep -q '警告' "${TMP_DIR}/context-monitor-warn50.err" && check context-monitor-warn50-stderr 0 0 || check context-monitor-warn50-stderr 0 1 '缺少 50% 警告訊息'

# 3. 70%～90%：無 bypass 時 exit 2；舊全域無後綴 bypass 不生效；session 專屬 bypass 僅放行同 session
printf '22500000\n' > "${CM_STATE}/context-usage-cm70a.txt"
printf '22500000\n' > "${CM_STATE}/context-usage-cm70b.txt"
run context-monitor-block70 2 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"ls"},"session_id":"cm70a","tool_response":"hello"}'
touch "${CM_STATE}/context-monitor-bypass"
run context-monitor-no-global-bypass 2 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"ls"},"session_id":"cm70a","tool_response":"hello"}'
touch "${CM_STATE}/context-monitor-bypass-cm70a"
run context-monitor-session-bypass-own 0 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"ls"},"session_id":"cm70a","tool_response":"hello"}'
run context-monitor-session-bypass-other 2 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"ls"},"session_id":"cm70b","tool_response":"hello"}'

# 4. >= 90%：session bypass 不可繞過 Bash/一般檔案 Write（exit 2）；但交接檔與派工單 Write/Edit 豁免放行（exit 0）
printf '29000000\n' > "${CM_STATE}/context-usage-cm90.txt"
touch "${CM_STATE}/context-monitor-bypass-cm90"
run context-monitor-force90-bash 2 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"cat /tmp/proj/todo/todo.md"},"session_id":"cm90","tool_response":"hello"}'
run context-monitor-force90-code-write 2 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Write","tool_input":{"file_path":"/tmp/proj/src/app.py"},"session_id":"cm90","tool_response":"ok"}'
run context-monitor-force90-traversal-write 2 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Write","tool_input":{"file_path":"/tmp/proj/plans/../src/app.py"},"session_id":"cm90","tool_response":"ok"}'
run context-monitor-force90-rel-escape 2 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Write","tool_input":{"file_path":"../../todo/todo.md"},"session_id":"cm90","tool_response":"ok"}'
run context-monitor-force90-handoff-write 0 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Write","tool_input":{"file_path":"/tmp/proj/plans/session-handoff-2026-11-30_2100.md"},"session_id":"cm90","tool_response":"ok"}'
run context-monitor-force90-todo-edit 0 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/proj/todo/todo.md"},"session_id":"cm90","tool_response":"ok"}'

# 5. 惡意 session_id 含路徑穿越時清洗為 default，不在 STATE_DIR 外建檔
run context-monitor-bad-sid 0 "HOME=\"${CM_HOME}\" ${HOOKS_DIR}/context-monitor.sh" \
  '{"tool_name":"Bash","tool_input":{"command":"ls"},"session_id":"../../outside-pwn","tool_response":"ok"}'
if [ -f "${CM_STATE}/context-usage-default.txt" ] && [ ! -e "${CM_HOME}/context-usage-outside-pwn.txt" ]; then
  check context-monitor-sid-sanitized 0 0
else
  check context-monitor-sid-sanitized 0 1 'session_id 未清洗為 default'
fi

echo "== Stop / SubagentStart / SessionStart =="
run claims-gate 0 "${HOOKS_DIR}/claims-gate.sh" \
  "{\"hook_event_name\":\"Stop\",\"transcript_path\":\"${TMP_DIR}/transcript.jsonl\",\"cwd\":\"/tmp\"}"
run claims-gate-no-transcript 0 "${HOOKS_DIR}/claims-gate.sh" \
  "{\"hook_event_name\":\"Stop\",\"transcript_path\":\"${TMP_DIR}/nonexistent.jsonl\",\"cwd\":\"/tmp\"}"
run agent-model-note 0 "${HOOKS_DIR}/agent-model-note.sh" \
  '{"hook_event_name":"SubagentStart","agent_type":"general-purpose"}'
run onboarding-sessionstart 0 "${HOOKS_DIR}/onboarding-auto-detect.sh" \
  '{"hook_event_name":"SessionStart","source":"startup","cwd":"/tmp"}'

echo
verify_run_count 315
echo "== 結果：通過 ${pass} / 失敗 ${fail} =="
[ "${fail}" -eq 0 ]
